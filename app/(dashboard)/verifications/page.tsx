import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { AdminFilterForm } from "@/components/admin-filter-form";
import { Pagination } from "@/components/pagination";
import { ProviderDocumentViewer } from "@/components/provider-document-viewer";
import { ProviderReviewActions } from "@/components/provider-review-actions";
import { formatDateTime } from "@/lib/utils";
import { fetchAllPages } from "@/lib/admin/fetch-all-pages";
import {
  loanFinancingCapabilityLabel,
  loansAndFinancingCategoryName,
} from "@/lib/loan-financing-service-groups";
import {
  getPage,
  getPageSize,
  getParam,
  type DashboardSearchParams,
} from "@/lib/dashboard-filters";

export const dynamic = "force-dynamic";

const STATUS_VARIANT: Record<string, "confirm" | "signal" | "alert" | "neutral"> = {
  approved: "confirm",
  pending: "signal",
  pending_review: "signal",
  rejected: "alert",
  expired: "neutral",
  verified: "confirm",
};

const STATUS_LABEL: Record<string, string> = {
  pending_review: "Pending review",
  verified: "Verified",
};

function providerIdentityLabel(
  identityType: string | null | undefined,
  entitySubtype?: string | null
) {
  if (identityType === "company") {
    return `Business / Organization · ${entitySubtype === "organization" ? "Organization" : "Company"}`;
  }
  if (identityType === "individual") return "Individual";
  if (identityType === "both") return "Individual & Business / Organization";
  return "Provider";
}

function providerVerifiedLabel(
  identityType: string | null | undefined,
  entitySubtype?: string | null
) {
  const identityLabel =
    identityType === "company"
      ? entitySubtype === "organization"
        ? "Organization"
        : "Company"
      : identityType === "individual"
        ? "Individual"
        : "Provider";
  return `${identityLabel} verified`;
}

type CompanyVerificationRow = {
  id: string;
  user_id: string;
  category_slug: string;
  document_type: string;
  file_path: string | null;
  status: string;
  reject_reason: string | null;
  created_at: string;
  need_categories:
    | { name: string; icon: string | null }
    | { name: string; icon: string | null }[]
    | null;
};

type CompanyEntityRow = {
  user_id: string;
  category_slug: string;
  entity_subtype: string | null;
  organization_type: string | null;
};

export default async function VerificationsPage({
  searchParams,
}: {
  searchParams: Promise<DashboardSearchParams>;
}) {
  const params = await searchParams;
  const supabase = await createClient();
  const page = getPage(params);
  const pageSize = getPageSize(params);

  const requestedTab = getParam(params, "tab");
  const activeTab = ["evidence", "company", "roles"].includes(requestedTab)
    ? requestedTab
    : "evidence";
  const statusQ = getParam(params, "status") || "all";
  const nameQ = getParam(params, "name");
  const countryQ = getParam(params, "country");
  const categoryQ = getParam(params, "category");
  const fromQ = getParam(params, "from");
  const toQ = getParam(params, "to");
  const statusForTab = (tab: string) => {
    if (tab === "company" && statusQ === "expired") return "all";
    if (tab === "roles") {
      return statusQ === "pending" ? "pending_review" : statusQ === "approved" ? "verified" : statusQ;
    }
    return statusQ === "pending_review" ? "pending" : statusQ === "verified" ? "approved" : statusQ;
  };
  const from = (page - 1) * pageSize;

  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { data: adminProfile } = await supabase
    .from("profiles")
    .select("full_name")
    .eq("id", user?.id ?? "")
    .single();

  // Metrics: counts of pending submissions
  const [
    { count: pendingEvidenceCount, error: pendingEvidenceError },
    { count: pendingCompanyCount, error: pendingCompanyError },
    { count: pendingRolesCount, error: pendingRolesError },
  ] = await Promise.all([
      supabase.from("provider_capability_evidence").select("*", { count: "exact", head: true }).eq("status", "pending"),
      supabase.from("provider_company_verification_submissions").select("*", { count: "exact", head: true }).eq("status", "pending"),
      supabase.from("provider_role_qualification_claims").select("*", { count: "exact", head: true }).eq("status", "pending_review"),
    ]);
  if (pendingEvidenceError) throw pendingEvidenceError;
  if (pendingCompanyError) throw pendingCompanyError;
  if (pendingRolesError) throw pendingRolesError;

  const [{ data: countries, error: countriesError }, { data: categories, error: categoriesError }] =
    await Promise.all([
      supabase.from("countries").select("code, name").order("code"),
      supabase.from("need_categories").select("slug, name").order("name"),
    ]);
  if (countriesError) throw countriesError;
  if (categoriesError) throw categoriesError;

  let providerIds: string[] | null = null;
  if (nameQ || countryQ) {
    let profileQuery = supabase.from("profiles").select("id");
    if (nameQ) profileQuery = profileQuery.ilike("full_name", `%${nameQ}%`);
    if (countryQ) profileQuery = profileQuery.eq("country", countryQ);
    const matchingProfiles = await fetchAllPages((start, end) => profileQuery.range(start, end));
    providerIds = (matchingProfiles ?? []).map((profile) => profile.id);
  }
  const providerIdFilter =
    providerIds === null
      ? null
      : providerIds.length
        ? providerIds
        : ["00000000-0000-0000-0000-000000000000"];
  const submittedFrom = fromQ ? `${fromQ}T00:00:00.000Z` : null;
  const submittedTo = toQ ? `${toQ}T23:59:59.999Z` : null;

  let evidenceRows: any[] = [];
  let companyRows: CompanyVerificationRow[] = [];
  let roleRows: any[] = [];
  let totalCount = 0;

  let profileIdsToFetch: string[] = [];

  if (activeTab === "evidence") {
    let query = supabase
      .from("provider_capability_evidence")
      .select(
        `
        id, provider_capability_id, requirement_key, file_url, status,
        provider_type, reject_reason, expires_at, reviewed_at, created_at,
        provider_capabilities!inner (
          id, user_id, capability_slug, verification_level, identity_type,
          need_capabilities ( name, category_slug )
        )
      `,
        { count: "exact" }
      )
      .order("created_at", { ascending: false });

    if (statusQ && statusQ !== "all") {
      query = query.eq("status", statusQ);
    }
    if (providerIdFilter) query = query.in("provider_capabilities.user_id", providerIdFilter);
    if (categoryQ) query = query.eq("provider_capabilities.need_capabilities.category_slug", categoryQ);
    if (submittedFrom) query = query.gte("created_at", submittedFrom);
    if (submittedTo) query = query.lte("created_at", submittedTo);

    const { data, count, error } = await query.range(from, from + pageSize - 1);
    if (error) throw error;
    evidenceRows = data || [];
    totalCount = count || 0;

    profileIdsToFetch = [
      ...new Set(
        evidenceRows.map((r) => r.provider_capabilities?.user_id).filter(Boolean)
      ),
    ];
  } else if (activeTab === "company") {
    let query = supabase
      .from("provider_company_verification_submissions")
      .select(
        `
        id, user_id, category_slug, document_type, file_path, status,
        reject_reason, reviewed_at, created_at,
        need_categories ( name, icon )
      `,
        { count: "exact" }
      )
      .order("created_at", { ascending: false });

    if (statusQ && statusQ !== "all") {
      query = query.eq("status", statusQ);
    }
    if (providerIdFilter) query = query.in("user_id", providerIdFilter);
    if (categoryQ) query = query.eq("category_slug", categoryQ);
    if (submittedFrom) query = query.gte("created_at", submittedFrom);
    if (submittedTo) query = query.lte("created_at", submittedTo);

    const { data, count, error } = await query.range(from, from + pageSize - 1);
    if (error) throw error;
    companyRows = data || [];
    totalCount = count || 0;

    profileIdsToFetch = [
      ...new Set(companyRows.map((r) => r.user_id).filter(Boolean)),
    ];
  } else if (activeTab === "roles") {
    let query = supabase
      .from("provider_role_qualification_claims")
      .select(
        `
        id, provider_capability_id, role_slug, qualification_slug, evidence_object_path, status,
        reject_reason, expires_at, reviewed_at, created_at,
        provider_capabilities!inner (
          id, user_id, capability_slug, verification_level, identity_type,
          need_capabilities ( name, category_slug )
        )
      `,
        { count: "exact" }
      )
      .order("created_at", { ascending: false });

    if (statusQ && statusQ !== "all") {
      query = query.eq("status", statusQ);
    }
    if (providerIdFilter) query = query.in("provider_capabilities.user_id", providerIdFilter);
    if (categoryQ) query = query.eq("provider_capabilities.need_capabilities.category_slug", categoryQ);
    if (submittedFrom) query = query.gte("created_at", submittedFrom);
    if (submittedTo) query = query.lte("created_at", submittedTo);

    const { data, count, error } = await query.range(from, from + pageSize - 1);
    if (error) throw error;
    roleRows = data || [];
    totalCount = count || 0;

    profileIdsToFetch = [
      ...new Set(
        roleRows.map((r) => r.provider_capabilities?.user_id).filter(Boolean)
      ),
    ];
  }

  // Resolve user profiles safely via IDs map
  const { data: fetchedProfiles, error: fetchedProfilesError } = profileIdsToFetch.length
    ? await supabase
        .from("profiles")
        .select("id, full_name, phone, country")
        .in("id", profileIdsToFetch)
    : { data: [] };
  if (fetchedProfilesError) throw fetchedProfilesError;

  const profileById = new Map(
    (fetchedProfiles ?? []).map((p) => [p.id, p])
  );
  const companyEntityByCategory = new Map<string, CompanyEntityRow>();
  const entityPairs =
    activeTab === "company"
      ? companyRows.map((row) => ({
          userId: row.user_id,
          categorySlug: row.category_slug,
        }))
      : [...evidenceRows, ...roleRows].flatMap((row) => {
          const providerCapability = row.provider_capabilities;
          const relation = providerCapability?.need_capabilities;
          const capability = Array.isArray(relation) ? relation[0] : relation;
          return providerCapability?.user_id && capability?.category_slug
            ? [{
                userId: providerCapability.user_id,
                categorySlug: capability.category_slug,
              }]
            : [];
        });
  const companyEntityUserIds = [...new Set(entityPairs.map((pair) => pair.userId))];
  const companyEntityCategorySlugs = [...new Set(entityPairs.map((pair) => pair.categorySlug))];
  if (companyEntityUserIds.length > 0 && companyEntityCategorySlugs.length > 0) {
    const { data: companyEntities, error: companyEntitiesError } = await supabase
      .from("provider_company_profiles")
      .select("user_id, category_slug, entity_subtype, organization_type")
      .in("user_id", companyEntityUserIds)
      .in("category_slug", companyEntityCategorySlugs);
    if (companyEntitiesError) throw companyEntitiesError;
    for (const entity of companyEntities ?? []) {
      companyEntityByCategory.set(`${entity.user_id}:${entity.category_slug}`, entity);
    }
  }
  const companyGroups = [...companyRows.reduce((groups, row) => {
    const key = row.user_id || row.id;
    const group = groups.get(key) ?? [];
    group.push(row);
    groups.set(key, group);
    return groups;
  }, new Map<string, typeof companyRows>())].map(([userId, documents]) => ({
    userId,
    documents,
  }));

  return (
    <div className="flex-1 space-y-6 p-6">
      <Header
        title="Provider verification review"
        description="Review individual identity, business registration, organization legitimacy, capability proof, and role qualifications per policy."
        adminName={adminProfile?.full_name}
      />

      {/* Metric Cards */}
      <div className="grid gap-4 md:grid-cols-3">
        <Link href="/verifications?tab=evidence&status=pending">
          <Card className={`transition-colors hover:border-ink-400 ${activeTab === "evidence" ? "border-ink-800" : ""}`}>
            <CardContent className="pt-6">
              <div className="flex items-center justify-between">
                <span className="text-sm font-medium text-ink-600">Capability Evidence</span>
                {(pendingEvidenceCount ?? 0) > 0 && (
                  <Badge variant="signal">{pendingEvidenceCount} Pending</Badge>
                )}
              </div>
              <p className="mt-2 text-2xl font-bold text-ink-950">{pendingEvidenceCount ?? 0}</p>
              <p className="text-xs text-ink-500">Individual provider capability proof</p>
            </CardContent>
          </Card>
        </Link>

        <Link href="/verifications?tab=company&status=pending">
          <Card className={`transition-colors hover:border-ink-400 ${activeTab === "company" ? "border-ink-800" : ""}`}>
            <CardContent className="pt-6">
              <div className="flex items-center justify-between">
                <span className="text-sm font-medium text-ink-600">Business / Organization Documents</span>
                {(pendingCompanyCount ?? 0) > 0 && (
                  <Badge variant="signal">{pendingCompanyCount} Pending</Badge>
                )}
              </div>
              <p className="mt-2 text-2xl font-bold text-ink-950">{pendingCompanyCount ?? 0}</p>
              <p className="text-xs text-ink-500">Business registration & institutional authorization</p>
            </CardContent>
          </Card>
        </Link>

        <Link href="/verifications?tab=roles&status=pending_review">
          <Card className={`transition-colors hover:border-ink-400 ${activeTab === "roles" ? "border-ink-800" : ""}`}>
            <CardContent className="pt-6">
              <div className="flex items-center justify-between">
                <span className="text-sm font-medium text-ink-600">Role Qualifications</span>
                {(pendingRolesCount ?? 0) > 0 && (
                  <Badge variant="signal">{pendingRolesCount} Pending</Badge>
                )}
              </div>
              <p className="mt-2 text-2xl font-bold text-ink-950">{pendingRolesCount ?? 0}</p>
              <p className="text-xs text-ink-500">Specialized role claims & certificates</p>
            </CardContent>
          </Card>
        </Link>
      </div>

      {/* Tabs & Filters */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between border-b border-paper-300 pb-3">
        <div className="flex gap-2">
          <Link
            href={`/verifications?tab=evidence&status=${statusForTab("evidence")}`}
            className={`rounded-md px-3 py-1.5 text-sm font-medium transition-colors ${
              activeTab === "evidence"
                ? "bg-ink-900 text-white"
                : "text-ink-600 hover:bg-paper-200"
            }`}
          >
            Capability Evidence ({pendingEvidenceCount ?? 0})
          </Link>
          <Link
            href={`/verifications?tab=company&status=${statusForTab("company")}`}
            className={`rounded-md px-3 py-1.5 text-sm font-medium transition-colors ${
              activeTab === "company"
                ? "bg-ink-900 text-white"
                : "text-ink-600 hover:bg-paper-200"
            }`}
          >
            Business / Organization Docs ({pendingCompanyCount ?? 0})
          </Link>
          <Link
            href={`/verifications?tab=roles&status=${statusForTab("roles")}`}
            className={`rounded-md px-3 py-1.5 text-sm font-medium transition-colors ${
              activeTab === "roles"
                ? "bg-ink-900 text-white"
                : "text-ink-600 hover:bg-paper-200"
            }`}
          >
            Role Claims ({pendingRolesCount ?? 0})
          </Link>
        </div>

        <AdminFilterForm
          searchParams={params}
          resetHref={`/verifications?tab=${activeTab}`}
          fields={[
            {
              name: "status",
              label: "Status",
              type: "select",
              options: [
                ...(activeTab === "roles"
                  ? [
                      { label: "All Statuses", value: "all" },
                      { label: "Pending review", value: "pending_review" },
                      { label: "Verified", value: "verified" },
                      { label: "Rejected", value: "rejected" },
                      { label: "Expired", value: "expired" },
                    ]
                  : [
                      { label: "All Statuses", value: "all" },
                      { label: "Pending", value: "pending" },
                      { label: "Approved", value: "approved" },
                      { label: "Rejected", value: "rejected" },
                      ...(activeTab === "company" ? [] : [{ label: "Expired", value: "expired" }]),
                    ]),
              ],
            },
            { name: "name", label: "Provider name", placeholder: "Full name" },
            {
              name: "country",
              label: "Country",
              type: "select",
              options: [
                { label: "All countries", value: "" },
                ...(countries ?? []).map((country) => ({
                  label: `${country.name} (${country.code})`,
                  value: country.code,
                })),
              ],
            },
            {
              name: "category",
              label: "Category",
              type: "select",
              options: [
                { label: "All categories", value: "" },
                ...(categories ?? []).map((category) => ({
                  label: category.name,
                  value: category.slug,
                })),
              ],
            },
            { name: "from", label: "Submitted from", type: "date" },
            { name: "to", label: "Submitted to", type: "date" },
          ]}
        />
      </div>

      {/* Evidence Table */}
      {activeTab === "evidence" && (
        <Card>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Provider</TableHead>
                  <TableHead>Capability</TableHead>
                  <TableHead>Type</TableHead>
                  <TableHead>Requirement</TableHead>
                  <TableHead>Document</TableHead>
                  <TableHead>Badge issued</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead>Submitted</TableHead>
                  <TableHead className="w-[280px]">Review</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {evidenceRows.length === 0 ? (
                  <TableRow>
                    <TableCell colSpan={9} className="py-8 text-center text-sm text-ink-500">
                      No capability evidence found for this filter.
                    </TableCell>
                  </TableRow>
                ) : (
                  evidenceRows.map((row) => {
                    const userId = row.provider_capabilities?.user_id;
                    const profile = userId ? profileById.get(userId) : null;
                    const capability = row.provider_capabilities?.need_capabilities;
                    const entity = companyEntityByCategory.get(
                      `${userId}:${capability?.category_slug}`
                    );
                    const identityType =
                      row.provider_capabilities?.identity_type || row.provider_type;
                    return (
                      <TableRow key={row.id}>
                        <TableCell className="!py-2">
                          {profile ? (
                            <>
                              <Link
                                href={`/users/${profile.id}`}
                                className="font-medium text-ink-900 hover:underline"
                              >
                                {profile.full_name || "Unnamed Provider"}
                              </Link>
                              <p className="text-xs text-ink-500">
                                {profile.phone || "No phone"} · {profile.country}
                              </p>
                            </>
                          ) : (
                            <span className="text-xs text-ink-500 font-mono">
                              User: {userId ? userId.slice(0, 8) : "Unknown"}
                            </span>
                          )}
                        </TableCell>
                        <TableCell>
                          <span className="font-medium text-ink-900">
                            {loanFinancingCapabilityLabel(
                              capability?.category_slug,
                              row.provider_capabilities?.capability_slug,
                              capability?.name ||
                                row.provider_capabilities?.capability_slug,
                            )}
                          </span>
                          <p className="text-xs text-ink-500 capitalize">
                            {capability?.category_slug === "financial_services"
                              ? loansAndFinancingCategoryName
                              : capability?.category_slug?.replace(/_/g, " ")}
                          </p>
                        </TableCell>
                        <TableCell className="text-xs text-ink-700">
                          {providerIdentityLabel(identityType, entity?.entity_subtype)}
                        </TableCell>
                        <TableCell className="text-xs text-ink-700 font-mono">
                          {row.requirement_key}
                        </TableCell>
                        <TableCell>
                          <ProviderDocumentViewer
                            bucket="provider-evidence"
                            filePath={row.file_url}
                            label="Evidence"
                          />
                        </TableCell>
                        <TableCell>
                          {row.provider_capabilities?.verification_level === "provider_verified" ? (
                            <Badge variant="confirm" className="capitalize">
                              {providerVerifiedLabel(identityType, entity?.entity_subtype)}
                            </Badge>
                          ) : (
                            <span className="text-xs text-ink-400">No badge</span>
                          )}
                        </TableCell>
                        <TableCell>
                          <Badge variant={STATUS_VARIANT[row.status] || "neutral"} className="capitalize">
                            {STATUS_LABEL[row.status] || row.status}
                          </Badge>
                          {row.status === "rejected" && row.reject_reason && (
                            <p className="mt-1 text-[11px] text-clay-alert line-clamp-2" title={row.reject_reason}>
                              {row.reject_reason}
                            </p>
                          )}
                          {row.status === "approved" && row.expires_at && (
                            <p className="mt-1 text-[11px] text-ink-500">
                              Exp: {new Date(row.expires_at).toLocaleDateString()}
                            </p>
                          )}
                        </TableCell>
                        <TableCell className="text-xs text-ink-500">
                          {formatDateTime(row.created_at)}
                        </TableCell>
                        <TableCell>
                          <ProviderReviewActions
                            target={{ type: "capability", id: row.id }}
                            currentStatus={row.status}
                          />
                        </TableCell>
                      </TableRow>
                    );
                  })
                )}
              </TableBody>
            </Table>
          </CardContent>
        </Card>
      )}

      {/* Company Table */}
      {activeTab === "company" && (
        <Card>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Entity / User</TableHead>
                  <TableHead>Documents</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {companyGroups.length === 0 ? (
                  <TableRow>
                    <TableCell colSpan={2} className="py-8 text-center text-sm text-ink-500">
                      No business or organization verification submissions found for this filter.
                    </TableCell>
                  </TableRow>
                ) : (
                  companyGroups.map(({ userId, documents }) => {
                    const profile = userId ? profileById.get(userId) : null;
                    return (
                      <TableRow key={userId}>
                        <TableCell className="!py-2">
                          {profile ? (
                            <div className="flex flex-wrap items-baseline gap-x-2">
                              <Link
                                href={`/users/${profile.id}`}
                                className="font-medium text-ink-900 hover:underline"
                              >
                                {profile.full_name || "Company Provider"}
                              </Link>
                              <span className="text-[11px] text-ink-500">
                                {profile.phone || "No phone"} · {profile.country}
                              </span>
                            </div>
                          ) : (
                            <span className="text-xs text-ink-500 font-mono">
                              User: {userId ? userId.slice(0, 8) : "Unknown"}
                            </span>
                          )}
                        </TableCell>
                        <TableCell className="!py-2">
                          <details>
                            <summary className="w-fit cursor-pointer list-none text-xs font-medium text-ink-700 hover:text-ink-950">
                              {documents.length} {documents.length === 1 ? "document" : "documents"}
                              <span className="ml-1 text-ink-400">▾</span>
                            </summary>
                            <div className="mt-2 divide-y divide-paper-200 border-t border-paper-200">
                              {documents.map((row) => {
                                const category = Array.isArray(row.need_categories)
                                  ? row.need_categories[0]
                                  : row.need_categories;
                                const entity = companyEntityByCategory.get(
                                  `${row.user_id}:${row.category_slug}`
                                );
                                const isOrganization =
                                  entity?.entity_subtype === "organization";
                                const entityLabel = isOrganization ? "Organization" : "Company";
                                const documentLabel =
                                  row.document_type === "business_registration"
                                    ? isOrganization
                                      ? "Organization registration / institutional legitimacy"
                                      : "Business registration certificate"
                                    : row.document_type === "business_licence"
                                      ? isOrganization
                                        ? "Institutional authorization (where applicable)"
                                        : "Licences or authorization documents"
                                      : `${entityLabel} verification document`;
                                return (
                                  <div key={row.id} className="flex flex-wrap items-center gap-x-4 gap-y-1 py-2">
                                    <span className="min-w-40 text-xs font-medium text-ink-800">
                                      {category?.icon} {category?.name || row.category_slug}
                                      <span className="ml-1 text-[10px] font-normal text-ink-500">
                                        · {entityLabel}
                                      </span>
                                      {entity?.organization_type && (
                                        <span className="ml-1 text-[10px] font-normal text-ink-500">
                                          ({entity.organization_type})
                                        </span>
                                      )}
                                    </span>
                                    <span className="w-72 text-xs text-ink-600">
                                      {documentLabel}
                                    </span>
                                    <Badge
                                      variant={STATUS_VARIANT[row.status] || "neutral"}
                                      className="px-2 py-0 text-[11px] capitalize"
                                    >
                                      {row.status}
                                    </Badge>
                                    {row.status === "rejected" && row.reject_reason && (
                                      <span className="max-w-48 truncate text-[11px] text-clay-alert" title={row.reject_reason}>
                                        {row.reject_reason}
                                      </span>
                                    )}
                                    <div className="flex items-center gap-3">
                                      <ProviderDocumentViewer
                                        bucket="provider-evidence"
                                        filePath={row.file_path}
                                        label={row.document_type === "business_registration"
                                          ? "Reg Cert"
                                          : row.document_type === "business_licence"
                                            ? "Licence"
                                            : "View Document"}
                                      />
                                      <span className="whitespace-nowrap text-[11px] text-ink-500">
                                        {formatDateTime(row.created_at)}
                                      </span>
                                    </div>
                                    <ProviderReviewActions
                                      target={{ type: "company", submissionId: row.id }}
                                      currentStatus={row.status}
                                    />
                                  </div>
                                );
                              })}
                            </div>
                          </details>
                        </TableCell>
                      </TableRow>
                    );
                  })
                )}
              </TableBody>
            </Table>
          </CardContent>
        </Card>
      )}

      {/* Role Claims Table */}
      {activeTab === "roles" && (
        <Card>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Provider</TableHead>
                  <TableHead>Role</TableHead>
                  <TableHead>Qualification</TableHead>
                  <TableHead>Document</TableHead>
                  <TableHead>Badge issued</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead>Submitted</TableHead>
                  <TableHead className="w-[280px]">Review</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {roleRows.length === 0 ? (
                  <TableRow>
                    <TableCell colSpan={8} className="py-8 text-center text-sm text-ink-500">
                      No role qualification claims found for this filter.
                    </TableCell>
                  </TableRow>
                ) : (
                  roleRows.map((row) => {
                    const userId = row.provider_capabilities?.user_id;
                    const profile = userId ? profileById.get(userId) : null;
                    const capability = row.provider_capabilities?.need_capabilities;
                    const entity = companyEntityByCategory.get(
                      `${userId}:${capability?.category_slug}`
                    );
                    return (
                      <TableRow key={row.id}>
                        <TableCell>
                          {profile ? (
                            <>
                              <Link
                                href={`/users/${profile.id}`}
                                className="font-medium text-ink-900 hover:underline"
                              >
                                {profile.full_name || "Provider"}
                              </Link>
                              <p className="text-xs text-ink-500">
                                {profile.phone || "No phone"} · {profile.country}
                              </p>
                            </>
                          ) : (
                            <span className="text-xs text-ink-500 font-mono">
                              User: {userId ? userId.slice(0, 8) : "Unknown"}
                            </span>
                          )}
                        </TableCell>
                        <TableCell>
                          <span className="font-medium text-ink-900">
                            {loanFinancingCapabilityLabel(
                              capability?.category_slug,
                              row.provider_capabilities?.capability_slug,
                              capability?.name ||
                                row.provider_capabilities?.capability_slug,
                            )}
                          </span>
                        </TableCell>
                        <TableCell className="text-xs text-ink-700 font-mono">
                          <span className="font-medium">{row.role_slug?.replace(/_/g, " ")}</span>
                          <p className="text-[11px] text-ink-500">
                            {row.qualification_slug?.replace(/_/g, " ")}
                          </p>
                        </TableCell>
                        <TableCell>
                          <ProviderDocumentViewer
                            bucket="provider-evidence"
                            filePath={row.evidence_object_path}
                            label="Claim Evidence"
                          />
                        </TableCell>
                        <TableCell>
                          {row.provider_capabilities?.verification_level === "provider_verified" ? (
                            <Badge variant="confirm" className="capitalize">
                              {providerVerifiedLabel(
                                row.provider_capabilities.identity_type,
                                entity?.entity_subtype
                              )}
                            </Badge>
                          ) : (
                            <span className="text-xs text-ink-400">No badge</span>
                          )}
                        </TableCell>
                        <TableCell>
                          <Badge variant={STATUS_VARIANT[row.status] || "neutral"} className="capitalize">
                            {STATUS_LABEL[row.status] || row.status}
                          </Badge>
                          {row.status === "rejected" && row.reject_reason && (
                            <p className="mt-1 text-[11px] text-clay-alert line-clamp-2" title={row.reject_reason}>
                              {row.reject_reason}
                            </p>
                          )}
                          {(row.status === "approved" || row.status === "verified") && row.expires_at && (
                            <p className="mt-1 text-[11px] text-ink-500">
                              Exp: {new Date(row.expires_at).toLocaleDateString()}
                            </p>
                          )}
                        </TableCell>
                        <TableCell className="text-xs text-ink-500">
                          {formatDateTime(row.created_at)}
                        </TableCell>
                        <TableCell>
                          {row.status === "pending_review" && row.evidence_object_path ? (
                            <ProviderReviewActions
                              target={{ type: "role", id: row.id }}
                              currentStatus={row.status}
                            />
                          ) : (
                            <span className="text-xs text-ink-500">
                              Awaiting provider evidence
                            </span>
                          )}
                        </TableCell>
                      </TableRow>
                    );
                  })
                )}
              </TableBody>
            </Table>
          </CardContent>
        </Card>
      )}

      <Pagination
        page={page}
        pageSize={pageSize}
        total={totalCount}
        searchParams={params}
        basePath="/verifications"
      />
    </div>
  );
}
