import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { AdminFilterForm } from "@/components/admin-filter-form";
import { Pagination } from "@/components/pagination";
import { formatDateTime } from "@/lib/utils";
import { getSubscriptionPlanLabel } from "@/lib/types";
import { fetchAllPages } from "@/lib/admin/fetch-all-pages";
import {
  getPage,
  getPageSize,
  getParam,
  type DashboardSearchParams,
} from "@/lib/dashboard-filters";

export const dynamic = "force-dynamic";

export default async function ProvidersPage({
  searchParams,
}: {
  searchParams: Promise<DashboardSearchParams>;
}) {
  const params = await searchParams;
  const supabase = await createClient();
  const page = getPage(params);
  const pageSize = getPageSize(params);
  const from = (page - 1) * pageSize;

  const typeQ = getParam(params, "type");
  const nameQ = getParam(params, "name");
  const countryQ = getParam(params, "country");

  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { data: adminProfile } = await supabase
    .from("profiles")
    .select("full_name")
    .eq("id", user?.id ?? "")
    .single();

  // Fetch all declared capabilities and category profiles to identify distinct provider users
  const [allCapabilities, allCatProfiles, allCompanyProfiles, allSubscriptions] = await Promise.all([
    fetchAllPages((start, end) =>
      supabase
        .from("provider_capabilities")
        .select("id, user_id, capability_slug, verification_level, is_active, identity_type, activation_status")
        .range(start, end)
    ),
    fetchAllPages((start, end) =>
      supabase
        .from("provider_category_profiles")
        .select("user_id, category_slug, provider_type, updated_at")
        .range(start, end)
    ),
    fetchAllPages((start, end) =>
      supabase
        .from("provider_company_profiles")
        .select("user_id, category_slug, entity_subtype, organization_type, company_name, registration_number")
        .range(start, end)
    ),
    fetchAllPages((start, end) =>
      supabase
        .from("subscriptions")
        .select("user_id, plan, status, expires_at")
        .range(start, end)
    ),
  ]);

  // Group capabilities by user_id
  const capsByUser = new Map<string, any[]>();
  (allCapabilities ?? []).forEach((c) => {
    const list = capsByUser.get(c.user_id) ?? [];
    list.push(c);
    capsByUser.set(c.user_id, list);
  });

  // Group category profiles by user_id
  const catProfilesByUser = new Map<string, any[]>();
  (allCatProfiles ?? []).forEach((cp) => {
    const list = catProfilesByUser.get(cp.user_id) ?? [];
    list.push(cp);
    catProfilesByUser.set(cp.user_id, list);
  });

  // Group company profiles by user_id
  const compProfilesByUser = new Map<string, any[]>();
  (allCompanyProfiles ?? []).forEach((comp) => {
    const list = compProfilesByUser.get(comp.user_id) ?? [];
    list.push(comp);
    compProfilesByUser.set(comp.user_id, list);
  });

  const subscriptionByUser = new Map<string, any>();
  (allSubscriptions ?? []).forEach((subscription) => {
    const existing = subscriptionByUser.get(subscription.user_id);
    if (!existing) subscriptionByUser.set(subscription.user_id, subscription);
  });

  // Collect all provider user IDs
  const providerUserIds = [
    ...new Set([
      ...(allCapabilities ?? []).map((c) => c.user_id),
      ...(allCatProfiles ?? []).map((cp) => cp.user_id),
      ...(allCompanyProfiles ?? []).map((cp) => cp.user_id),
    ]),
  ];

  const filteredProviderUserIds = typeQ
    ? [
        ...new Set(
          (allCatProfiles ?? [])
            .filter((categoryProfile) => categoryProfile.provider_type === typeQ)
            .map((categoryProfile) => categoryProfile.user_id)
        ),
      ]
    : providerUserIds;

  let providersQuery = supabase
    .from("profiles")
    .select("id, full_name, phone, country, district, account_status, created_at", { count: "exact" })
    .in(
      "id",
      filteredProviderUserIds.length
        ? filteredProviderUserIds
        : ["00000000-0000-0000-0000-000000000000"]
    );

  if (nameQ) {
    providersQuery = providersQuery.ilike("full_name", `%${nameQ}%`);
  }
  if (countryQ) {
    providersQuery = providersQuery.eq("country", countryQ.toUpperCase());
  }

  const { data: rawProfiles, count, error: profilesError } = await providersQuery
    .order("created_at", { ascending: false })
    .range(from, from + pageSize - 1);
  if (profilesError) throw profilesError;
  const providers = rawProfiles ?? [];

  return (
    <div className="flex-1 space-y-6 p-6">
      <Header
        title="Service Providers"
        description="Inspect Individual and Business / Organization providers, capabilities, and registration details."
        adminName={adminProfile?.full_name}
      />

      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between border-b border-paper-300 pb-3">
        <div className="flex items-center gap-2">
          <Badge variant="neutral" className="text-sm px-3 py-1">
            Total Providers: {providerUserIds.length}
          </Badge>
        </div>

        <AdminFilterForm
          searchParams={params}
          resetHref="/providers"
          fields={[
            {
              name: "name",
              label: "Search Name",
              type: "text",
              placeholder: "Provider name...",
            },
            {
              name: "type",
              label: "Provider Type",
              type: "select",
              options: [
                { label: "All Types", value: "" },
                { label: "Individual", value: "individual" },
                { label: "Business / Organization", value: "company" },
              ],
            },
            {
              name: "country",
              label: "Country",
              type: "text",
              placeholder: "e.g. UG, KE",
            },
          ]}
        />
      </div>

      <Card>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Provider Name</TableHead>
                <TableHead>Country / Location</TableHead>
                <TableHead>Active Identities</TableHead>
                <TableHead>Entity Details</TableHead>
                <TableHead>Capabilities</TableHead>
                <TableHead>Subscription</TableHead>
                <TableHead>Activation</TableHead>
                <TableHead>Joined</TableHead>
                <TableHead className="text-right">Action</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {providers.length === 0 ? (
                <TableRow>
                  <TableCell colSpan={9} className="py-8 text-center text-sm text-ink-500">
                    No providers found matching your criteria.
                  </TableCell>
                </TableRow>
              ) : (
                providers.map((p) => {
                  const caps = capsByUser.get(p.id) ?? [];
                  const verifiedCaps = caps.filter((c: any) => c.verification_level === "provider_verified");
                  const activeCaps = caps.filter((c: any) => c.is_active);
                  const suspendedCaps = caps.filter((c: any) => c.activation_status === "suspended");
                  const userCats = catProfilesByUser.get(p.id) ?? [];
                  const userComps = compProfilesByUser.get(p.id) ?? [];
                  const subscription = subscriptionByUser.get(p.id);

                  return (
                    <TableRow key={p.id}>
                      <TableCell>
                        <Link
                          href={`/providers/${p.id}`}
                          className="font-medium text-ink-900 hover:underline"
                        >
                          {p.full_name || "Unnamed Provider"}
                        </Link>
                        <p className="text-xs text-ink-500">{p.phone || "No phone"}</p>
                      </TableCell>
                      <TableCell className="text-xs text-ink-700">
                        {p.district ? `${p.district}, ` : ""}
                        {p.country}
                      </TableCell>
                      <TableCell>
                        <div className="flex flex-wrap gap-1">
                          {userCats.length ? (
                            userCats.map((pcp: any) => {
                              const entitySubtype = userComps.find(
                                (company: any) => company.category_slug === pcp.category_slug
                              )?.entity_subtype;
                              return (
                                <Badge
                                  key={pcp.category_slug}
                                  variant={pcp.provider_type === "company" ? "confirm" : "neutral"}
                                  className="text-[11px]"
                                >
                                  {pcp.category_slug.replace(/_/g, " ")}:{" "}
                                  {pcp.provider_type === "company"
                                    ? `Business / Organization · ${entitySubtype === "organization" ? "Organization" : "Company"}`
                                    : "Individual"}
                                </Badge>
                              );
                            })
                          ) : (
                            <span className="text-xs text-ink-400">None set</span>
                          )}
                        </div>
                      </TableCell>
                      <TableCell className="text-xs text-ink-700">
                        {userComps.length > 0 ? (
                          <div className="space-y-2">
                            {userComps.map((company: any) => (
                              <div key={company.category_slug}>
                                <p className="font-medium">
                                  {company.entity_subtype === "organization" ? "Organization" : "Company"}:{" "}
                                  {company.company_name || "—"}
                                </p>
                                {company.organization_type && (
                                  <p className="text-[11px] text-ink-500">{company.organization_type}</p>
                                )}
                                {company.registration_number && (
                                  <p className="font-mono text-[11px] text-ink-500">
                                    Reg: {company.registration_number}
                                  </p>
                                )}
                              </div>
                            ))}
                          </div>
                        ) : (
                          <span className="text-xs text-ink-400">—</span>
                        )}
                      </TableCell>
                      <TableCell>
                        <div className="text-xs">
                          <span className="font-medium text-ink-900">{activeCaps.length}</span> active
                          <span className="text-ink-400"> / {caps.length} total</span>
                          {verifiedCaps.length > 0 && (
                            <Badge variant="confirm" className="ml-1.5 text-[10px] py-0 px-1.5">
                              {verifiedCaps.length} verified
                            </Badge>
                          )}
                        </div>
                      </TableCell>
                      <TableCell>
                        {subscription &&
                        subscription.status === "active" &&
                        (!subscription.expires_at || new Date(subscription.expires_at).getTime() > Date.now()) ? (
                          <Badge variant="confirm" className="text-[10px]">
                            {getSubscriptionPlanLabel(subscription.plan)}
                          </Badge>
                        ) : (
                          <Badge variant="neutral" className="text-[10px]">
                            {subscription ? subscription.status : "Free"}
                          </Badge>
                        )}
                        {subscription?.expires_at && (
                          <p className="mt-1 text-[10px] text-ink-500">
                            Until {formatDateTime(subscription.expires_at)}
                          </p>
                        )}
                      </TableCell>
                      <TableCell>
                        <div className="flex flex-wrap gap-1">
                          <Badge
                            variant={suspendedCaps.length ? "alert" : activeCaps.length ? "confirm" : "neutral"}
                            className="text-[10px]"
                          >
                            {suspendedCaps.length
                              ? `${suspendedCaps.length} suspended`
                              : `${activeCaps.length} active`}
                          </Badge>
                        </div>
                      </TableCell>
                      <TableCell className="text-xs text-ink-500">
                        {formatDateTime(p.created_at)}
                      </TableCell>
                      <TableCell className="text-right">
                        <Link
                          href={`/providers/${p.id}`}
                          className="text-xs font-medium text-ink-700 hover:text-ink-950 underline"
                        >
                          View Details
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
        basePath="/providers"
      />
    </div>
  );
}
