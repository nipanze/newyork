import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { AdminFilterForm } from "@/components/admin-filter-form";
import { Pagination } from "@/components/pagination";
import { formatDateTime, formatAmount } from "@/lib/utils";
import {
  getPage,
  getPageSize,
  getParam,
  type DashboardSearchParams,
} from "@/lib/dashboard-filters";

export const dynamic = "force-dynamic";

const STATUS_VARIANT: Record<string, "confirm" | "signal" | "alert" | "neutral"> = {
  active: "confirm",
  matched: "signal",
  contracted: "signal",
  completed: "confirm",
  expired: "neutral",
  cancelled: "alert",
};

const TYPE_LABEL: Record<string, { label: string; variant: "confirm" | "signal" | "alert" | "neutral" }> = {
  loan: { label: "Loan", variant: "signal" },
  forex: { label: "Forex", variant: "confirm" },
  general: { label: "General", variant: "neutral" },
};

export default async function NeedsPage({
  searchParams,
}: {
  searchParams: Promise<DashboardSearchParams>;
}) {
  const params = await searchParams;
  const supabase = await createClient();
  const page = getPage(params);
  const pageSize = getPageSize(params);
  const from = (page - 1) * pageSize;

  const queryQ = getParam(params, "query");
  const categoryQ = getParam(params, "category");
  const statusQ = getParam(params, "status");
  const countryQ = getParam(params, "country");
  const sortQ = getParam(params, "sort");

  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { data: adminProfile } = await supabase
    .from("profiles")
    .select("full_name")
    .eq("id", user?.id ?? "")
    .single();

  // Metrics: Total and Active needs requests
  const [
    { count: totalNeeds, error: totalNeedsError },
    { count: activeNeeds, error: activeNeedsError },
  ] = await Promise.all([
    supabase.from("needs_requests").select("*", { count: "exact", head: true }),
    supabase.from("needs_requests").select("*", { count: "exact", head: true }).eq("status", "active"),
  ]);
  if (totalNeedsError) throw new Error(`Could not load needs totals: ${totalNeedsError.message}`);
  if (activeNeedsError) throw new Error(`Could not load active needs: ${activeNeedsError.message}`);

  // Fetch all categories dynamically from need_categories, distinct category names, and countries
  const [
    { data: dbCategories, error: categoriesError },
    { data: distinctNeedsCats, error: needsCategoriesError },
    { data: countries, error: countriesError },
  ] = await Promise.all([
    supabase.from("need_categories").select("slug, name, icon").order("name"),
    supabase.from("needs_requests").select("category, category_slug").limit(1000),
    supabase.from("countries").select("code, name, is_active").order("name"),
  ]);
  if (categoriesError) throw new Error(`Could not load need categories: ${categoriesError.message}`);
  if (needsCategoriesError) throw new Error(`Could not load need category values: ${needsCategoriesError.message}`);
  if (countriesError) throw new Error(`Could not load countries: ${countriesError.message}`);

  const countryNameByCode = new Map(
    (countries ?? []).map((c) => [c.code.toUpperCase(), c.name])
  );
  const countryOptions = [
    { label: "All Countries", value: "" },
    ...(countries ?? []).map((c) => ({
      label: `${c.name} (${c.code})`,
      value: c.code,
    })),
  ];

  // Build a comprehensive, deduplicated category options list
  const categoryMap = new Map<string, { label: string; value: string }>();

  // Add all from need_categories table
  (dbCategories ?? []).forEach((cat) => {
    categoryMap.set(cat.slug, {
      label: `${cat.icon ? `${cat.icon} ` : ""}${cat.name}`,
      value: cat.slug,
    });
  });

  // Also add any distinct category names from needs_requests (e.g. seeded categories like "Home & Energy", "Education", etc.)
  (distinctNeedsCats ?? []).forEach((item) => {
    if (item.category && item.category !== "Other") {
      const val = item.category;
      if (!categoryMap.has(val) && !categoryMap.has(item.category_slug || "")) {
        categoryMap.set(val, {
          label: val,
          value: val,
        });
      }
    }
  });

  const categoryOptions = [
    { label: "All Categories", value: "" },
    ...Array.from(categoryMap.values()).sort((a, b) => a.label.localeCompare(b.label)),
  ];

  const buildNeedsQuery = (includeRequestType: boolean) => {
    const selectCols = includeRequestType
      ? `
      request_id, request_type, title, specification, category, category_slug, budget, currency,
      location, country, urgency, status, number_of_offers, listed_at, requester_id
    `
      : `
      request_id, title, specification, category, category_slug, budget, currency,
      location, country, urgency, status, number_of_offers, listed_at, requester_id
    `;

    let q = (supabase as any)
      .from("needs_requests")
      .select(selectCols, { count: "exact" });

    if (sortQ === "country_asc") {
      q = q.order("country", { ascending: true }).order("listed_at", { ascending: false });
    } else if (sortQ === "country_desc") {
      q = q.order("country", { ascending: false }).order("listed_at", { ascending: false });
    } else if (sortQ === "oldest") {
      q = q.order("listed_at", { ascending: true });
    } else {
      q = q.order("listed_at", { ascending: false });
    }

    if (queryQ) {
      q = q.or(`title.ilike.%${queryQ}%,specification.ilike.%${queryQ}%`);
    }

    if (categoryQ) {
      q = q.or(
        `category_slug.eq.${categoryQ},category.eq.${categoryQ},category.ilike.%${categoryQ}%`
      );
    }

    if (statusQ) {
      q = q.eq("status", statusQ);
    }

    if (countryQ) {
      q = q.eq("country", countryQ.toUpperCase());
    }

    return q;
  };

  let missingUnificationPatch = false;
  let { data: needs, count, error: needsError } = await buildNeedsQuery(true).range(
    from,
    from + pageSize - 1
  );

  if (
    needsError &&
    (needsError.code === "42703" || /request_type/i.test(needsError.message ?? ""))
  ) {
    missingUnificationPatch = true;
    const fallback = await buildNeedsQuery(false).range(from, from + pageSize - 1);
    needs = fallback.data;
    count = fallback.count;
    needsError = fallback.error;
  }

  if (needsError) throw new Error(`Could not load needs requests: ${needsError.message}`);

  // Resolve requester profiles safely
  const typedNeeds = (needs ?? []) as Array<{
    request_id: string;
    request_type?: string | null;
    title: string;
    specification: string;
    category: string;
    category_slug: string | null;
    budget: number;
    currency: string;
    location: string;
    country: string;
    urgency: string;
    status: string;
    number_of_offers: number | null;
    listed_at: string;
    requester_id: string | null;
  }>;

  const requesterIds = [
    ...new Set(typedNeeds.map((n) => n.requester_id).filter(Boolean)),
  ] as string[];

  const { data: requesterProfiles, error: requesterProfilesError } = requesterIds.length
    ? await supabase
        .from("profiles")
        .select("id, full_name, phone, country")
        .in("id", requesterIds)
    : { data: [], error: null };
  if (requesterProfilesError) throw new Error(`Could not load requesters: ${requesterProfilesError.message}`);

  const requesterById = new Map(
    (requesterProfiles ?? []).map((p) => [p.id, p])
  );

  return (
    <div className="flex-1 space-y-6 p-6">
      <Header
        title="Requests"
        description="Monitor user requests across all categories — including Loans and Financing and Forex and Money Services."
        adminName={adminProfile?.full_name}
      />

      {missingUnificationPatch && (
        <div
          role="alert"
          className="rounded-md border border-amber-signal/40 bg-amber-signal/10 px-4 py-2.5 text-xs text-ink-900"
        >
          Apply <code>sql/patch_unify_loans_forex_under_needs.sql</code> to include{" "}
          <strong>Loans</strong> and <strong>Forex</strong> inside unified Requests.
        </div>
      )}

      {/* Metrics */}
      <div className="grid gap-4 md:grid-cols-3">
        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Total Requests</span>
            <p className="mt-2 text-2xl font-bold text-ink-950">{totalNeeds ?? 0}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Active Requests</span>
            <p className="mt-2 text-2xl font-bold text-teal-confirm">{activeNeeds ?? 0}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Current Filtered Results</span>
            <p className="mt-2 text-2xl font-bold text-ink-900">{count ?? 0}</p>
          </CardContent>
        </Card>
      </div>

      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between border-b border-paper-300 pb-3">
        <AdminFilterForm
          searchParams={params}
          resetHref="/needs"
          fields={[
            {
              name: "query",
              label: "Search requests",
              type: "text",
              placeholder: "Title or specs...",
            },
            {
              name: "category",
              label: "Category",
              type: "select",
              options: categoryOptions,
            },
            {
              name: "status",
              label: "Status",
              type: "select",
              options: [
                { label: "All Statuses", value: "" },
                { label: "Active", value: "active" },
                { label: "Matched", value: "matched" },
                { label: "Expired", value: "expired" },
                { label: "Cancelled", value: "cancelled" },
              ],
            },
            {
              name: "country",
              label: "Country",
              type: "select",
              options: countryOptions,
            },
            {
              name: "sort",
              label: "Sort by",
              type: "select",
              options: [
                { label: "Newest first", value: "" },
                { label: "Oldest first", value: "oldest" },
                { label: "Country (A → Z)", value: "country_asc" },
                { label: "Country (Z → A)", value: "country_desc" },
              ],
            },
          ]}
        />
      </div>

      <Card>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Need Title</TableHead>
                <TableHead>Requester</TableHead>
                <TableHead>Category</TableHead>
                <TableHead>Budget</TableHead>
                <TableHead>Country</TableHead>
                <TableHead>Location</TableHead>
                <TableHead>Urgency</TableHead>
                <TableHead>Offers</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Listed</TableHead>
                <TableHead className="text-right">Action</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {!typedNeeds.length ? (
                <TableRow>
                  <TableCell colSpan={11} className="py-8 text-center text-sm text-ink-500">
                    No needs requests found matching your filters.
                  </TableCell>
                </TableRow>
              ) : (
                typedNeeds.map((item) => {
                  const requester = item.requester_id
                    ? requesterById.get(item.requester_id)
                    : null;
                  const typeMeta = TYPE_LABEL[item.request_type ?? "general"] ?? TYPE_LABEL.general;
                  return (
                    <TableRow key={item.request_id}>
                      <TableCell className="max-w-[220px]">
                        <div className="flex items-center gap-1.5">
                          {item.request_type && item.request_type !== "general" && (
                            <Badge variant={typeMeta.variant} className="shrink-0 text-[10px] px-1.5 py-0">
                              {typeMeta.label}
                            </Badge>
                          )}
                          <Link
                            href={`/needs/${item.request_id}`}
                            className="font-medium text-ink-900 hover:underline line-clamp-1"
                          >
                            {item.title}
                          </Link>
                        </div>
                        <p className="text-xs text-ink-500 line-clamp-1">{item.specification}</p>
                      </TableCell>
                      <TableCell>
                        {requester ? (
                          <>
                            <Link
                              href={`/users/${requester.id}`}
                              className="text-xs font-medium text-ink-900 hover:underline"
                            >
                              {requester.full_name || "User"}
                            </Link>
                            <p className="text-[11px] text-ink-500">{requester.phone || ""}</p>
                          </>
                        ) : (
                          <span className="text-xs text-ink-400">Public / Seeded</span>
                        )}
                      </TableCell>
                      <TableCell className="text-xs font-medium capitalize">
                        {item.category || item.category_slug?.replace(/_/g, " ")}
                      </TableCell>
                      <TableCell className="text-xs font-semibold text-ink-900">
                        {formatAmount(item.budget, item.currency || "UGX")}
                      </TableCell>
                      <TableCell className="text-xs">
                        <Badge variant="neutral" className="font-medium">
                          {countryNameByCode.get((item.country || "").toUpperCase())
                            ? `${countryNameByCode.get((item.country || "").toUpperCase())} (${item.country})`
                            : item.country || "—"}
                        </Badge>
                      </TableCell>
                      <TableCell className="text-xs text-ink-700">
                        {item.location || "—"}
                      </TableCell>
                      <TableCell className="text-xs capitalize text-ink-600">
                        {item.urgency || "Flexible"}
                      </TableCell>
                      <TableCell>
                        <Badge variant="neutral" className="text-xs font-medium">
                          {item.number_of_offers ?? 0} offers
                        </Badge>
                      </TableCell>
                      <TableCell>
                        <Badge variant={STATUS_VARIANT[item.status] || "neutral"} className="capitalize">
                          {item.status}
                        </Badge>
                      </TableCell>
                      <TableCell className="text-xs text-ink-500">
                        {formatDateTime(item.listed_at)}
                      </TableCell>
                      <TableCell className="text-right">
                        <Link
                          href={`/needs/${item.request_id}`}
                          className="text-xs font-medium text-ink-700 hover:text-ink-950 underline"
                        >
                          Inspect
                        </Link>
                      </TableCell>
                    </TableRow>
                  );
                })
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      <Pagination
        page={page}
        pageSize={pageSize}
        total={count ?? 0}
        searchParams={params}
        basePath="/needs"
      />
    </div>
  );
}
