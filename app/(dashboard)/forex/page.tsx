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
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from "@/components/ui/card";
import { formatAmount, formatDate } from "@/lib/utils";
import { ArrowLeftRight } from "lucide-react";
import Link from "next/link";
import {
  getPage,
  getPageSize,
  getParam,
  type DashboardSearchParams,
} from "@/lib/dashboard-filters";
import { createAdminClient } from "@/lib/supabase/admin";

export const dynamic = "force-dynamic";

type ForexStatus = "active" | "contracted" | "expired" | "cancelled";

const STATUS_VARIANT: Record<ForexStatus, "confirm" | "neutral" | "signal" | "alert"> = {
  active: "confirm",
  contracted: "signal",
  expired: "neutral",
  cancelled: "alert",
};

export default async function ForexPage({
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
  const reviewQ = getParam(params, "reviewStatus");
  const currencyHeldQ = getParam(params, "currencyHeld");
  const currencyNeededQ = getParam(params, "currencyNeeded");
  const fromQ = getParam(params, "from");
  const toQ = getParam(params, "to");
  const requesterQ = getParam(params, "requester"); // pre-filter by user id from user detail page

  const requesterNameQ = getParam(params, "requesterName");
  const requesterPhoneQ = getParam(params, "requesterPhone");

  let allowedRequesterIds: string[] | null = null;

  if (requesterQ) {
    allowedRequesterIds = [requesterQ];
  } else if (requesterNameQ || requesterPhoneQ) {
    const supabaseAdmin = createAdminClient();
    let profileQuery = supabaseAdmin.from("profiles").select("id");
    if (requesterNameQ) profileQuery = profileQuery.ilike("full_name", `%${requesterNameQ}%`);
    if (requesterPhoneQ) profileQuery = profileQuery.ilike("phone", `%${requesterPhoneQ}%`);
    const { data: matchedProfiles, error: profileError } = await profileQuery;
    if (profileError) {
      throw new Error(
        `Could not search requesters: ${profileError?.message ?? "Unknown error"}`
      );
    }
    allowedRequesterIds = (matchedProfiles ?? []).map((p) => p.id);
  }

  const { data: countries, error: countriesError } = await supabase.from("countries").select("code, name").order("code");
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);
  const countryOptions = [
    { label: "All countries", value: "" },
    ...((countries ?? []).map((c) => ({ label: `${c.name} (${c.code})`, value: c.code }))),
  ];

  if (allowedRequesterIds && allowedRequesterIds.length === 0) {
    return (
      <>
        <Header title="Forex" description="Peer-to-peer currency exchange requests" />
        <main className="flex-1 space-y-4 overflow-y-auto p-6">
          <AdminFilterForm resetHref="/forex" searchParams={params} fields={buildFields(countryOptions)} />
          <p className="py-10 text-center text-sm text-ink-500">No requesters match the name/phone filter.</p>
        </main>
      </>
    );
  }

  let query = (supabase as any)
    .from("forex_requests")
    .select(
      "id, country, requester_id, currency_held, currency_needed, amount, preferred_rate, status, admin_review_status, listed_at, expires_at, number_of_offers",
      { count: "exact" }
    )
    .order("listed_at", { ascending: false });

  if (countryQ) query = query.eq("country", countryQ);
  if (statusQ) query = query.eq("status", statusQ);
  if (reviewQ) query = query.eq("admin_review_status", reviewQ);
  if (currencyHeldQ) query = query.ilike("currency_held", `%${currencyHeldQ}%`);
  if (currencyNeededQ) query = query.ilike("currency_needed", `%${currencyNeededQ}%`);
  if (fromQ) query = query.gte("listed_at", `${fromQ}T00:00:00.000Z`);
  if (toQ) query = query.lte("listed_at", `${toQ}T23:59:59.999Z`);
  if (allowedRequesterIds) {
    query = query.in("requester_id", allowedRequesterIds);
  }

  const from = (page - 1) * pageSize;
  const [{ data: requests, count, error }] = await Promise.all([
    query.range(from, from + pageSize - 1),
  ]);

  if (error) {
    const missingTable =
      error.code === "42P01" ||
      error.code === "PGRST205" ||
      /relation .*forex_requests.* does not exist/i.test(error.message);
    const missingReviewColumns = /admin_review_status/i.test(error.message);
    return (
      <>
        <Header title="Forex" description="Peer-to-peer currency exchange requests" />
        <main className="flex-1 space-y-4 overflow-y-auto p-6">
          <Card>
            <CardHeader>
              <CardTitle className="flex items-center gap-2">
                <ArrowLeftRight className="h-4 w-4" /> {missingTable
                  ? "Forex module not installed"
                  : missingReviewColumns
                    ? "Admin moderation patch required"
                    : "Could not load forex requests"}
              </CardTitle>
              <CardDescription>
                {missingTable
                  ? "Apply the forex SQL patch to enable this module."
                  : missingReviewColumns
                    ? "Apply sql/patch_admin_moderation.sql to enable review flags."
                    : error.message}
              </CardDescription>
            </CardHeader>
            <CardContent className="pt-0 text-sm text-ink-500">
              {missingTable || missingReviewColumns ? null : `Error: ${error.message}`}
            </CardContent>
          </Card>
        </main>
      </>
    );
  }

  // Resolve requester profiles
  const requesterIds = [
    ...new Set(
      (requests ?? []).map((r: any) => r.requester_id).filter(Boolean)
    ),
  ] as string[];
  const { data: requesterProfiles, error: requesterProfilesError } = requesterIds.length
    ? await supabase.from("profiles").select("id, full_name, phone").in("id", requesterIds)
    : { data: [], error: null };
  if (requesterProfilesError) throw new Error(`Could not load requester names: ${requesterProfilesError.message}`);
  const requesterById = new Map((requesterProfiles ?? []).map((p) => [p.id, p]));

  return (
    <>
      <Header title="Forex" description="Peer-to-peer currency exchange requests" />
      <main className="flex-1 space-y-4 overflow-y-auto p-6">
        <AdminFilterForm resetHref="/forex" searchParams={params} fields={buildFields(countryOptions)} />

        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>Pair</TableHead>
              <TableHead>Requester</TableHead>
              <TableHead>Market</TableHead>
              <TableHead>Amount</TableHead>
              <TableHead>Rate</TableHead>
              <TableHead>Offers</TableHead>
              <TableHead>Status</TableHead>
              <TableHead>Review</TableHead>
              <TableHead>Listed</TableHead>
              <TableHead />
            </TableRow>
          </TableHeader>
          <TableBody>
            {requests?.map((req: any) => {
              const fromCurr = req.currency_held ?? "—";
              const toCurr = req.currency_needed ?? "—";
              const rate = req.preferred_rate;
              const reqId = req.requester_id;
              const requester = reqId ? requesterById.get(reqId) : null;

              return (
                <TableRow key={req.id}>
                  <TableCell>
                    <p className="font-medium text-ink-900">
                      {fromCurr} → {toCurr}
                    </p>
                  </TableCell>
                  <TableCell>
                    {requester ? (
                      <Link href={`/users/${reqId}`} className="text-xs font-medium text-ink-700 hover:underline">
                        {requester.full_name ?? requester.phone ?? reqId.slice(0, 8) + "…"}
                      </Link>
                    ) : reqId ? (
                      <span className="text-xs text-ink-500">{reqId.slice(0, 8)}…</span>
                    ) : (
                      "—"
                    )}
                  </TableCell>
                  <TableCell>{req.country}</TableCell>
                  <TableCell className="font-tabular">
                    {formatAmount(req.amount, fromCurr)}
                  </TableCell>
                  <TableCell className="font-tabular">
                    {rate != null ? Number(rate).toFixed(4) : "—"}
                  </TableCell>
                  <TableCell>{req.number_of_offers ?? 0}</TableCell>
                  <TableCell>
                    <Badge variant={STATUS_VARIANT[req.status as ForexStatus] ?? "neutral"}>
                      {req.status}
                    </Badge>
                  </TableCell>
                  <TableCell>
                    <Badge variant={req.admin_review_status === "review" ? "signal" : "neutral"}>
                      {req.admin_review_status ?? "clear"}
                    </Badge>
                  </TableCell>
                  <TableCell className="text-ink-500">{formatDate(req.listed_at)}</TableCell>
                  <TableCell className="text-right">
                    <Link
                      href={`/forex/${req.id}`}
                      className="text-xs font-medium text-ink-700 hover:underline"
                    >
                      Manage
                    </Link>
                  </TableCell>
                </TableRow>
              );
            })}
            {!requests?.length && (
              <TableRow>
                <TableCell colSpan={10} className="py-10 text-center text-sm text-ink-500">
                  No forex requests match this filter.
                </TableCell>
              </TableRow>
            )}
          </TableBody>
        </Table>

        <Pagination
          page={page}
          pageSize={pageSize}
          total={count ?? 0}
          searchParams={params}
          basePath="/forex"
        />
      </main>
    </>
  );
}

function buildFields(countryOptions: { label: string; value: string }[]) {
  return [
    { name: "requesterName", label: "Requester name", placeholder: "Full name" },
    { name: "requesterPhone", label: "Requester phone", placeholder: "+256…" },
    { name: "currencyHeld", label: "Currency held", placeholder: "UGX, USD..." },
    { name: "currencyNeeded", label: "Currency needed", placeholder: "KES, KES..." },
    { name: "country", label: "Country", type: "select" as const, options: countryOptions },
    {
      name: "status",
      label: "Status",
      type: "select" as const,
      options: [
        { label: "All statuses", value: "" },
        { label: "Active", value: "active" },
        { label: "Contracted", value: "contracted" },
        { label: "Expired", value: "expired" },
        { label: "Cancelled", value: "cancelled" },
      ],
    },
    {
      name: "reviewStatus",
      label: "Admin review",
      type: "select" as const,
      options: [
        { label: "All review states", value: "" },
        { label: "Flagged for review", value: "review" },
        { label: "Clear", value: "clear" },
      ],
    },
    { name: "from", label: "Listed from", type: "date" as const },
    { name: "to", label: "Listed to", type: "date" as const },
  ];
}
