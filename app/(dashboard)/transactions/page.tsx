import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Badge } from "@/components/ui/badge";
import { AdminFilterForm } from "@/components/admin-filter-form";
import { Pagination } from "@/components/pagination";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { formatDateTime, formatTransactionAmount } from "@/lib/utils";
import type { TransactionStatus } from "@/lib/types";
import Link from "next/link";
import {
  getPage,
  getPageSize,
  getParam,
  type DashboardSearchParams,
} from "@/lib/dashboard-filters";
import { createAdminClient } from "@/lib/supabase/admin";
import { searchAdminUserIdsByEmail } from "@/lib/admin/account-search";

export const dynamic = "force-dynamic";

const STATUS_VARIANT: Record<TransactionStatus | "cancelled", "confirm" | "signal" | "alert" | "neutral"> = {
  successful: "confirm",
  pending: "signal",
  failed: "alert",
  reversed: "alert",
  cancelled: "alert",
};

export default async function TransactionsPage({
  searchParams,
}: {
  searchParams: Promise<DashboardSearchParams>;
}) {
  const params = await searchParams;
  const supabase = await createClient();
  const page = getPage(params);
  const pageSize = getPageSize(params);

  const countryQ = getParam(params, "country");
  const statusQ = getParam(params, "status");
  const typeQ = getParam(params, "type");
  const userQ = getParam(params, "user"); // pre-filter by user id from user detail page
  const userNameQ = getParam(params, "userName");
  const fromQ = getParam(params, "from");
  const toQ = getParam(params, "to");

  let allowedUserIds: string[] | null = null;
  if (userQ) {
    allowedUserIds = [userQ];
  } else if (userNameQ) {
    const supabaseAdmin = createAdminClient();
    const nameSearch = supabaseAdmin
      .from("profiles")
      .select("id")
      .ilike("full_name", `%${userNameQ}%`);
    const [nameResult, emailUserIds] = await Promise.all([
      nameSearch,
      userNameQ.includes("@")
        ? searchAdminUserIdsByEmail(userNameQ)
        : Promise.resolve([]),
    ]);
    const { data: matchedProfiles, error: profileError } = nameResult;
    if (profileError) throw new Error(`Could not search users: ${profileError.message}`);
    allowedUserIds = [
      ...new Set([
        ...(matchedProfiles ?? []).map((profile) => profile.id),
        ...emailUserIds,
      ]),
    ];
  }

  const { data: countries, error: countriesError } = await supabase.from("countries").select("code, name").order("code");
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);
  const countryOptions = [
    { label: "All countries", value: "" },
    ...((countries ?? []).map((c) => ({ label: `${c.name} (${c.code})`, value: c.code }))),
  ];

  if (allowedUserIds && allowedUserIds.length === 0) {
    return (
      <>
        <Header
          title="Transactions"
          description="Nipanze's own revenue only — category activation and subscription payments, never P2P funds"
        />
        <main className="flex-1 space-y-4 overflow-y-auto p-6">
          <AdminFilterForm resetHref="/transactions" searchParams={params} fields={buildFields(countryOptions)} />
          <p className="py-10 text-center text-sm text-ink-500">No users match this filter.</p>
        </main>
      </>
    );
  }

  const from = (page - 1) * pageSize;
  const through = from + pageSize - 1;
  const includeCategoryPayments = !typeQ || typeQ === "category_activation";
  const includeOtherTransactions = typeQ !== "category_activation";

  // Category activation payments carry their category and payment status in a
  // dedicated table. Use those rows instead of their mirrored transaction rows.
  let transactionQuery = supabase
    .from("transactions")
    .select("id, user_id, type, amount, currency_code, currency_symbol, country, provider, status, created_at", {
      count: "exact",
    })
    .neq("type", "category_activation")
    .order("created_at", { ascending: false });
  if (countryQ) transactionQuery = transactionQuery.eq("country", countryQ);
  if (statusQ) transactionQuery = transactionQuery.eq("status", statusQ);
  if (typeQ) transactionQuery = transactionQuery.eq("type", typeQ);
  if (fromQ) transactionQuery = transactionQuery.gte("created_at", `${fromQ}T00:00:00.000Z`);
  if (toQ) transactionQuery = transactionQuery.lte("created_at", `${toQ}T23:59:59.999Z`);
  if (allowedUserIds) transactionQuery = transactionQuery.in("user_id", allowedUserIds);

  let categoryPaymentQuery = supabase
    .from("category_activation_payments")
    .select("id, user_id, category_slug, amount_minor_units, currency_code, currency_symbol, country_code, status, created_at", {
      count: "exact",
    })
    .order("created_at", { ascending: false });
  if (countryQ) categoryPaymentQuery = categoryPaymentQuery.eq("country_code", countryQ);
  if (statusQ) categoryPaymentQuery = categoryPaymentQuery.eq("status", statusQ);
  if (fromQ) categoryPaymentQuery = categoryPaymentQuery.gte("created_at", `${fromQ}T00:00:00.000Z`);
  if (toQ) categoryPaymentQuery = categoryPaymentQuery.lte("created_at", `${toQ}T23:59:59.999Z`);
  if (allowedUserIds) categoryPaymentQuery = categoryPaymentQuery.in("user_id", allowedUserIds);

  const [transactionResult, categoryPaymentResult] = await Promise.all([
    includeOtherTransactions
      ? transactionQuery.range(0, through)
      : Promise.resolve({ data: [], count: 0, error: null }),
    includeCategoryPayments
      ? categoryPaymentQuery.range(0, through)
      : Promise.resolve({ data: [], count: 0, error: null }),
  ]);

  const error = transactionResult.error ?? categoryPaymentResult.error;
  const transactions = [
    ...(transactionResult.data ?? []).map((tx) => ({
      ...tx,
      displayType: tx.type.replaceAll("_", " "),
    })),
    ...(categoryPaymentResult.data ?? []).map((payment) => ({
      id: payment.id,
      user_id: payment.user_id,
      type: "category_activation",
      displayType: `category activation · ${payment.category_slug.replaceAll("_", " ")}`,
      amount: payment.amount_minor_units,
      currency_code: payment.currency_code,
      currency_symbol: payment.currency_symbol,
      country: payment.country_code ?? "—",
      provider: "flutterwave",
      status: payment.status,
      created_at: payment.created_at,
    })),
  ].sort((first, second) => second.created_at.localeCompare(first.created_at)).slice(from, through + 1);
  const count = (includeOtherTransactions ? transactionResult.count ?? 0 : 0) +
    (includeCategoryPayments ? categoryPaymentResult.count ?? 0 : 0);

  // Resolve user profile names
  const userIds = [...new Set((transactions ?? []).map((t) => t.user_id).filter(Boolean))];
  const { data: userProfiles, error: userProfilesError } = userIds.length
    ? await supabase.from("profiles").select("id, full_name").in("id", userIds)
    : { data: [], error: null };
  if (userProfilesError) throw new Error(`Could not load transaction account names: ${userProfilesError.message}`);
  const userById = new Map((userProfiles ?? []).map((p) => [p.id, p]));

  return (
    <>
      <Header
        title="Transactions"
        description="Nipanze's own revenue only — category activation and subscription payments, never P2P funds"
      />
      <main className="flex-1 space-y-4 overflow-y-auto p-6">
        <AdminFilterForm resetHref="/transactions" searchParams={params} fields={buildFields(countryOptions)} />

        {error ? (
          <p role="alert" className="rounded-md border border-clay-alert/30 bg-white p-4 text-sm text-clay-alert">
            {isMissingTransactionsTable(error)
              ? "Transactions are not available because the transactions table has not been installed."
              : `Could not load transactions: ${error.message}`}
          </p>
        ) : (
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>User</TableHead>
                <TableHead>Type</TableHead>
                <TableHead>Amount</TableHead>
                <TableHead>Market</TableHead>
                <TableHead>Provider</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Date</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {transactions?.map((tx) => {
                const user = userById.get(tx.user_id);
                return (
                  <TableRow key={tx.id}>
                    <TableCell>
                      {user ? (
                        <Link href={`/users/${tx.user_id}`} className="text-xs font-medium text-ink-700 hover:underline">
                          {user.full_name ?? `${tx.user_id.slice(0, 8)}…`}
                        </Link>
                      ) : (
                        <span className="text-xs text-ink-500">{tx.user_id.slice(0, 8)}…</span>
                      )}
                    </TableCell>
                    <TableCell className="capitalize">{tx.displayType}</TableCell>
                    <TableCell className="font-tabular">
                      {formatTransactionAmount(tx.amount, tx.currency_code, tx.currency_symbol)}
                    </TableCell>
                    <TableCell>{tx.country}</TableCell>
                    <TableCell className="capitalize">{tx.provider}</TableCell>
                    <TableCell>
                      <Badge variant={STATUS_VARIANT[tx.status as TransactionStatus]}>{tx.status}</Badge>
                    </TableCell>
                    <TableCell className="text-ink-500">{formatDateTime(tx.created_at)}</TableCell>
                  </TableRow>
                );
              })}
              {!transactions?.length && (
                <TableRow>
                  <TableCell colSpan={7} className="py-10 text-center text-sm text-ink-500">
                    No transactions match this filter.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        )}

        {!error ? (
          <Pagination
            page={page}
            pageSize={pageSize}
            total={count ?? 0}
            searchParams={params}
            basePath="/transactions"
          />
        ) : null}
      </main>
    </>
  );
}

function isMissingTransactionsTable(error: { code?: string; message: string }) {
  return error.code === "42P01" || error.code === "PGRST205" || /relation .*transactions.* does not exist/i.test(error.message);
}

function buildFields(countryOptions: { label: string; value: string }[]) {
  return [
    { name: "userName", label: "User name or email", placeholder: "Full name or email" },
    { name: "country", label: "Country", type: "select" as const, options: countryOptions },
    {
      name: "type",
      label: "Type",
      type: "select" as const,
      options: [
        { label: "All types", value: "" },
        { label: "Category activation", value: "category_activation" },
        { label: "Provider Plan", value: "provider_plan" },
        { label: "Pro membership", value: "pro_membership" },
        { label: "Subscription", value: "subscription" },
        { label: "Contact unlock", value: "contact_unlock" },
      ],
    },
    {
      name: "status",
      label: "Status",
      type: "select" as const,
      options: [
        { label: "All statuses", value: "" },
        { label: "Successful", value: "successful" },
        { label: "Pending", value: "pending" },
        { label: "Failed", value: "failed" },
        { label: "Reversed", value: "reversed" },
      ],
    },
    { name: "from", label: "Date from", type: "date" as const },
    { name: "to", label: "Date to", type: "date" as const },
  ];
}
