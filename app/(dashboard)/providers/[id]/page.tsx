import Link from "next/link";
import { notFound } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { ProviderDocumentViewer } from "@/components/provider-document-viewer";
import { ProviderReviewActions } from "@/components/provider-review-actions";
import { ProviderActivationActions } from "@/components/provider-activation-actions";
import {
  loanFinancingCapabilityLabel,
  loansAndFinancingCategoryName,
} from "@/lib/loan-financing-service-groups";
import { formatDateTime } from "@/lib/utils";
import { getSubscriptionPlanLabel } from "@/lib/types";
import { ArrowLeft, Building2, User, ShieldCheck } from "lucide-react";

export const dynamic = "force-dynamic";

export default async function ProviderDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const supabase = await createClient();

  const {
    data: { user: currentUser },
  } = await supabase.auth.getUser();

  const { data: adminProfile } = await supabase
    .from("profiles")
    .select("full_name")
    .eq("id", currentUser?.id ?? "")
    .single();

  // Fetch provider profile
  const { data: profile } = await supabase
    .from("profiles")
    .select("*")
    .eq("id", id)
    .single();

  if (!profile) {
    notFound();
  }

  // Fetch all related provider data
  const [
    { data: categoryProfiles },
    { data: companyProfiles },
    { data: presentations },
    { data: capabilities },
    { data: companySubmissions },
    { data: subscriptions },
    { data: activationHistory },
    { data: kyc },
    { data: activationPolicy },
  ] = await Promise.all([
    supabase
      .from("provider_category_profiles")
      .select("*, need_categories ( name, icon )")
      .eq("user_id", id),
    supabase
      .from("provider_company_profiles")
      .select("*, need_categories ( name, icon )")
      .eq("user_id", id),
    supabase
      .from("provider_identity_presentations")
      .select("*")
      .eq("user_id", id),
    supabase
      .from("provider_capabilities")
      .select(`
        *,
        need_capabilities ( name, category_slug, verification_policy, need_categories ( verification_tier ) ),
        provider_capability_evidence ( id, requirement_key, file_url, status, reject_reason, expires_at, created_at ),
        provider_role_qualification_claims ( id, role_slug, qualification_slug, evidence_object_path, status, reject_reason, expires_at, created_at )
      `)
      .eq("user_id", id),
    supabase
      .from("provider_company_verification_submissions")
      .select("*, need_categories ( name, icon )")
      .eq("user_id", id),
    supabase
      .from("subscriptions")
      .select("*")
      .eq("user_id", id)
      .order("created_at", { ascending: false })
      .limit(1),
    supabase
      .from("provider_activation_history")
      .select("*")
      .eq("user_id", id)
      .order("created_at", { ascending: false })
      .limit(20),
    supabase
      .from("kyc_verifications")
      .select("status, submitted_at, reviewed_at, expires_at")
      .eq("user_id", id)
      .maybeSingle(),
    supabase
      .from("provider_activation_policy")
      .select("individual_allowance, company_allowance, tier_costs")
      .eq("singleton", true)
      .maybeSingle(),
  ]);

  const subscription = subscriptions?.[0] ?? null;
  const subscriptionActive =
    subscription?.status === "active" &&
    (!subscription.expires_at || new Date(subscription.expires_at).getTime() > Date.now());

  return (
    <div className="flex-1 space-y-6 p-6">
      <div className="flex items-center gap-3">
        <Link
          href="/providers"
          className="inline-flex items-center gap-1 text-xs text-ink-500 hover:text-ink-800"
        >
          <ArrowLeft className="h-3 w-3" /> Back to Providers
        </Link>
        <span className="text-ink-300">|</span>
        <Link
          href={`/users/${profile.id}`}
          className="text-xs text-ink-500 hover:text-ink-800"
        >
          View Account Profile
        </Link>
      </div>

      <Header
        title={profile.full_name || "Provider Detail"}
        description={`Provider ID: ${profile.id} · ${profile.country} · ${profile.phone || "No phone"}`}
        adminName={adminProfile?.full_name}
      />

      {/* Overview Cards */}
      <div className="grid gap-4 md:grid-cols-5">
        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Account Status</span>
            <div className="mt-2 flex items-center gap-2">
              <Badge variant={profile.account_status === "active" ? "confirm" : "alert"}>
                {profile.account_status}
              </Badge>
              {profile.phone_verified_at && (
                <Badge variant="neutral" className="text-[10px]">Phone Verified</Badge>
              )}
            </div>
          </CardContent>
        </Card>

        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Active Categories</span>
            <p className="mt-2 text-xl font-bold text-ink-950">
              {categoryProfiles?.length ?? 0}
            </p>
          </CardContent>
        </Card>

        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Declared Capabilities</span>
            <p className="mt-2 text-xl font-bold text-ink-950">
              {capabilities?.filter((c) => c.is_active).length ?? 0}
              <span className="text-xs font-normal text-ink-500"> / {capabilities?.length ?? 0} total</span>
            </p>
          </CardContent>
        </Card>

        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Verified Capabilities</span>
            <p className="mt-2 text-xl font-bold text-teal-confirm">
              {capabilities?.filter((c) => c.verification_level === "provider_verified").length ?? 0}
            </p>
          </CardContent>
        </Card>

        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Subscription Eligibility</span>
            <div className="mt-2 flex flex-wrap items-center gap-2">
              <Badge variant={subscriptionActive ? "confirm" : "neutral"}>
                {subscriptionActive
                  ? getSubscriptionPlanLabel(subscription?.plan)
                  : subscription?.status || "Free"}
              </Badge>
              {kyc?.status === "approved" && (
                <Badge variant="confirm" className="text-[10px]">KYC Approved</Badge>
              )}
            </div>
            {subscription?.expires_at && (
              <p className="mt-1 text-[11px] text-ink-500">
                Until {formatDateTime(subscription.expires_at)}
              </p>
            )}
          </CardContent>
        </Card>
      </div>

      {/* Category Identities & Presentations */}
      <Card>
        <CardHeader>
          <CardTitle className="text-sm font-semibold text-ink-900 flex items-center gap-2">
            <User className="h-4 w-4" /> Category Identities & Presentations
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Category</TableHead>
                <TableHead>Active Identity</TableHead>
                <TableHead>Display Presentation</TableHead>
                <TableHead>Representative</TableHead>
                <TableHead>Identity Switched At</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {!categoryProfiles?.length ? (
                <TableRow>
                  <TableCell colSpan={5} className="py-6 text-center text-xs text-ink-500">
                    No active category profiles registered.
                  </TableCell>
                </TableRow>
              ) : (
                categoryProfiles.map((cp) => {
                  const companyProfile = companyProfiles?.find(
                    (company) => company.category_slug === cp.category_slug
                  );
                  const entitySubtype =
                    companyProfile?.entity_subtype === "organization" ? "Organization" : "Company";
                  const pres = presentations?.find(
                    (p) => p.category_slug === cp.category_slug && p.identity_type === cp.provider_type
                  );
                  return (
                    <TableRow key={cp.category_slug}>
                      <TableCell className="font-medium text-ink-900">
                        {cp.need_categories?.icon} {cp.need_categories?.name || cp.category_slug}
                      </TableCell>
                      <TableCell>
                        <Badge
                          variant={cp.provider_type === "company" ? "confirm" : "neutral"}
                          className="capitalize"
                        >
                          {cp.provider_type === "company" ? <Building2 className="mr-1 h-3 w-3 inline" /> : null}
                          {cp.provider_type === "company" ? "Business / Organization" : "Individual"}
                        </Badge>
                        {cp.provider_type === "company" && (
                          <p className="mt-1 text-[11px] text-ink-500">{entitySubtype}</p>
                        )}
                      </TableCell>
                      <TableCell className="text-xs text-ink-700">
                        {pres?.display_name || profile.full_name || "Personal name"}
                        <span className="ml-1 text-ink-400">({pres?.display_mode || "personal"})</span>
                      </TableCell>
                      <TableCell className="text-xs text-ink-600">
                        {pres?.representative_name || "—"}
                      </TableCell>
                      <TableCell className="text-xs text-ink-500">
                        {cp.identity_changed_at ? formatDateTime(cp.identity_changed_at) : "Initial"}
                      </TableCell>
                    </TableRow>
                  );
                })
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      {/* Company Profiles */}
      {companyProfiles && companyProfiles.length > 0 && (
        <Card>
          <CardHeader>
            <CardTitle className="text-sm font-semibold text-ink-900 flex items-center gap-2">
              <Building2 className="h-4 w-4" /> Business / Organization Information (Private to Admins)
            </CardTitle>
          </CardHeader>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Category</TableHead>
                  <TableHead>Entity</TableHead>
                  <TableHead>Entity Name</TableHead>
                  <TableHead>Registration Information</TableHead>
                  <TableHead>Organization Type</TableHead>
                  <TableHead>Description & Contacts</TableHead>
                  <TableHead>Representative</TableHead>
                  <TableHead>Team Size</TableHead>
                  <TableHead>Years in Business</TableHead>
                  <TableHead>Service Areas</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {companyProfiles.map((comp) => (
                  <TableRow key={comp.category_slug}>
                    <TableCell className="font-medium text-ink-900">
                      {comp.need_categories?.icon} {comp.need_categories?.name || comp.category_slug}
                    </TableCell>
                    <TableCell className="text-xs font-medium text-ink-700">
                      {comp.entity_subtype === "organization" ? "Organization" : "Company"}
                    </TableCell>
                    <TableCell className="font-medium text-ink-900">
                      {comp.company_name || "—"}
                    </TableCell>
                    <TableCell className="font-mono text-xs text-ink-700">
                      {comp.registration_number || "—"}
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      {comp.organization_type || "—"}
                    </TableCell>
                    <TableCell className="max-w-64 text-xs text-ink-700">
                      <div className="space-y-1">
                        <p>{comp.description || "—"}</p>
                        {comp.contact_email && <p>{comp.contact_email}</p>}
                        {comp.contact_phone && <p>{comp.contact_phone}</p>}
                      </div>
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      {(() => {
                        const representative = presentations?.find(
                          (presentation) =>
                            presentation.category_slug === comp.category_slug &&
                            presentation.identity_type === "company"
                        )?.representative_name;
                        const position = comp.representative_position;
                        return (
                          <div>
                            <p>{representative || "—"}</p>
                            {position && <p className="text-ink-500">{position}</p>}
                          </div>
                        );
                      })()}
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      {comp.team_size || "—"}
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      {comp.years_in_business || "—"}
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      {comp.service_areas?.length ? comp.service_areas.join(", ") : "—"}
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </CardContent>
        </Card>
      )}

      {/* Company Verification Submissions */}
      {companySubmissions && companySubmissions.length > 0 && (
        <Card>
          <CardHeader>
            <CardTitle className="text-sm font-semibold text-ink-900 flex items-center gap-2">
              <ShieldCheck className="h-4 w-4" /> Business / Organization Verification Submissions
            </CardTitle>
          </CardHeader>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Category</TableHead>
                  <TableHead>Document Type</TableHead>
                  <TableHead>Document</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead>Submitted</TableHead>
                  <TableHead className="w-[280px]">Review</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {companySubmissions.map((sub) => {
                  const entitySubtype = companyProfiles?.find(
                    (company) => company.category_slug === sub.category_slug
                  )?.entity_subtype;
                  const entityLabel = entitySubtype === "organization" ? "Organization" : "Company";
                  const documentLabel =
                    sub.document_type === "business_registration"
                      ? entitySubtype === "organization"
                        ? "Organization registration / institutional legitimacy"
                        : "Business registration certificate"
                      : sub.document_type === "business_licence"
                        ? entitySubtype === "organization"
                          ? "Institutional authorization (where applicable)"
                          : "Licences or authorization documents"
                        : `${entityLabel} verification document`;
                  return (
                  <TableRow key={sub.id}>
                    <TableCell className="font-medium text-ink-900">
                      {sub.need_categories?.icon} {sub.need_categories?.name || sub.category_slug}
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      {documentLabel}
                    </TableCell>
                    <TableCell>
                      <ProviderDocumentViewer
                        bucket="provider-evidence"
                        filePath={sub.file_path}
                        label="View Document"
                      />
                    </TableCell>
                    <TableCell>
                      <Badge
                        variant={sub.status === "approved" ? "confirm" : sub.status === "rejected" ? "alert" : "signal"}
                        className="capitalize"
                      >
                        {sub.status}
                      </Badge>
                      {sub.status === "rejected" && sub.reject_reason && (
                        <p className="mt-1 text-[11px] text-clay-alert line-clamp-2">
                          {sub.reject_reason}
                        </p>
                      )}
                    </TableCell>
                    <TableCell className="text-xs text-ink-500">
                      {formatDateTime(sub.created_at)}
                    </TableCell>
                    <TableCell>
                      <ProviderReviewActions
                        target={{
                          type: "company",
                          submissionId: sub.id,
                        }}
                        currentStatus={sub.status}
                      />
                    </TableCell>
                  </TableRow>
                  );
                })}
              </TableBody>
            </Table>
          </CardContent>
        </Card>
      )}

      {/* Provider Capabilities List */}
      <Card>
        <CardHeader>
          <CardTitle className="text-sm font-semibold text-ink-900">
            Declared Capabilities & Proof
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Capability</TableHead>
                <TableHead>Policy</TableHead>
                <TableHead>Provider Identity</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Activation Status</TableHead>
                <TableHead>Verification Level</TableHead>
                <TableHead>Submitted Evidence</TableHead>
                <TableHead className="w-[280px]">Review Evidence</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {!capabilities?.length ? (
                <TableRow>
                  <TableCell colSpan={8} className="py-6 text-center text-xs text-ink-500">
                    No capabilities declared by this provider.
                  </TableCell>
                </TableRow>
              ) : (
                capabilities.map((cap) => {
                  const tier = String(
                    cap.need_capabilities?.need_categories?.verification_tier || "B"
                  ).toUpperCase();
                  const companyProfile = companyProfiles?.find(
                    (company) =>
                      company.category_slug === cap.need_capabilities?.category_slug
                  );
                  const entityLabel =
                    companyProfile?.entity_subtype === "organization"
                      ? "Organization"
                      : "Company";
                  const providerIdentityLabel =
                    cap.identity_type === "company"
                      ? `Business / Organization · ${entityLabel}`
                      : "Individual";
                  const tierCosts = activationPolicy?.tier_costs ?? { A: 1, B: 2, C: 3 };
                  const activationCost = Number(tierCosts[tier] ?? 0);
                  const allowance =
                    (cap.identity_type || "individual") === "company"
                      ? activationPolicy?.company_allowance ?? 12
                      : activationPolicy?.individual_allowance ?? 5;
                  return (
                    <TableRow key={cap.id}>
                      <TableCell>
                        <span className="font-medium text-ink-900">
                          {loanFinancingCapabilityLabel(
                            cap.need_capabilities?.category_slug,
                            cap.capability_slug,
                            cap.need_capabilities?.name || cap.capability_slug,
                          )}
                        </span>
                        <p className="text-[11px] text-ink-500 capitalize">
                          {cap.need_capabilities?.category_slug === "financial_services"
                            ? loansAndFinancingCategoryName
                            : cap.need_capabilities?.category_slug?.replace(/_/g, " ")}
                        </p>
                        <p className="mt-1 text-[11px] text-ink-600">
                          Tier {tier} · {activationCost} activation point{activationCost === 1 ? "" : "s"} · {allowance} point identity allowance
                        </p>
                      </TableCell>
                      <TableCell className="text-xs capitalize font-mono text-ink-600">
                        {cap.need_capabilities?.verification_policy || "open"}
                      </TableCell>
                      <TableCell className="text-xs text-ink-700">
                        {providerIdentityLabel}
                      </TableCell>
                      <TableCell>
                        <Badge variant={cap.is_active ? "confirm" : "neutral"}>
                          {cap.is_active ? "Active" : "Inactive"}
                        </Badge>
                      </TableCell>
                      <TableCell>
                        <Badge
                          variant={
                            cap.activation_status === "active"
                              ? "confirm"
                              : cap.activation_status === "suspended"
                                ? "alert"
                                : cap.activation_status === "expired"
                                  ? "neutral"
                                  : "signal"
                          }
                          className="capitalize"
                        >
                          {(cap.activation_status || "inactive").replace(/_/g, " ")}
                        </Badge>
                      </TableCell>
                      <TableCell>
                        <Badge
                          variant={cap.verification_level === "provider_verified" ? "confirm" : "neutral"}
                        >
                          {cap.verification_level === "provider_verified"
                            ? `${cap.identity_type === "company" ? entityLabel : "Individual"} verified`
                            : "Self-declared"}
                        </Badge>
                      </TableCell>
                      <TableCell>
                        {cap.provider_capability_evidence?.length || cap.provider_role_qualification_claims?.length ? (
                          <div className="space-y-3">
                            {cap.provider_capability_evidence?.map((evidence: {
                              id: string;
                              requirement_key: string;
                              file_url: string;
                              status: string;
                            }) => (
                              <div key={evidence.id}>
                                <ProviderDocumentViewer
                                  bucket="provider-evidence"
                                  filePath={evidence.file_url}
                                  label={evidence.requirement_key}
                                />
                                <div className="mt-1">
                                  <Badge
                                    variant={evidence.status === "approved" ? "confirm" : evidence.status === "rejected" ? "alert" : "signal"}
                                    className="text-[10px] capitalize"
                                  >
                                    {evidence.status}
                                  </Badge>
                                </div>
                              </div>
                            ))}
                            {cap.provider_role_qualification_claims?.map((claim: {
                              id: string;
                              qualification_slug: string;
                              evidence_object_path: string | null;
                              status: string;
                            }) => (
                              <div key={claim.id}>
                                <ProviderDocumentViewer
                                  bucket="provider-evidence"
                                  filePath={claim.evidence_object_path}
                                  label={claim.qualification_slug.replace(/_/g, " ")}
                                />
                                <div className="mt-1">
                                  <Badge
                                    variant={claim.status === "verified" ? "confirm" : claim.status === "rejected" ? "alert" : "signal"}
                                    className="text-[10px] capitalize"
                                  >
                                    {claim.status.replace(/_/g, " ")}
                                  </Badge>
                                </div>
                              </div>
                            ))}
                          </div>
                        ) : (
                          <span className="text-xs text-ink-400">No proof submitted</span>
                        )}
                      </TableCell>
                      <TableCell>
                        <div className="space-y-3">
                          <ProviderActivationActions
                            capabilityId={cap.id}
                            activationStatus={cap.activation_status}
                          />
                          {cap.provider_capability_evidence?.map((evidence: {
                            id: string;
                            status: string;
                          }) => (
                            <ProviderReviewActions
                              key={evidence.id}
                              target={{ type: "capability", id: evidence.id }}
                              currentStatus={evidence.status}
                            />
                          ))}
                          {cap.provider_role_qualification_claims?.map((claim: {
                            id: string;
                            status: string;
                          }) => (
                            <ProviderReviewActions
                              key={claim.id}
                              target={{ type: "role", id: claim.id }}
                              currentStatus={claim.status}
                            />
                          ))}
                          {!cap.provider_capability_evidence?.length && !cap.provider_role_qualification_claims?.length && (
                            <span className="text-xs text-ink-400">—</span>
                          )}
                        </div>
                      </TableCell>
                    </TableRow>
                  );
                })
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-sm font-semibold text-ink-900">
            Activation & Subscription History
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Action</TableHead>
                <TableHead>Reason</TableHead>
                <TableHead>Capability</TableHead>
                <TableHead>Recorded</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {!activationHistory?.length ? (
                <TableRow>
                  <TableCell colSpan={4} className="py-6 text-center text-xs text-ink-500">
                    No activation history recorded.
                  </TableCell>
                </TableRow>
              ) : (
                activationHistory.map((entry) => (
                  <TableRow key={entry.id}>
                    <TableCell>
                      <Badge
                        variant={
                          entry.action === "suspended"
                            ? "alert"
                            : entry.action === "activated" || entry.action === "restored" || entry.action === "renewed"
                              ? "confirm"
                              : "neutral"
                        }
                        className="capitalize"
                      >
                        {entry.action.replace(/_/g, " ")}
                      </Badge>
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      {entry.reason || "—"}
                    </TableCell>
                    <TableCell className="text-xs font-mono text-ink-600">
                      {entry.provider_capability_id}
                    </TableCell>
                    <TableCell className="text-xs text-ink-500">
                      {formatDateTime(entry.created_at)}
                    </TableCell>
                  </TableRow>
                ))
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>
    </div>
  );
}
