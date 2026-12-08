import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { CapabilityPolicyEditor } from "@/components/capability-policy-editor";
import { CategoryMarketControl } from "@/components/category-market-control";
import { SlidersHorizontal, ArrowLeft, ShieldCheck } from "lucide-react";

export const dynamic = "force-dynamic";

export default async function CapabilitiesSettingsPage() {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { data: adminProfile, error: adminProfileError } = await supabase
    .from("profiles")
    .select("full_name")
    .eq("id", user?.id ?? "")
    .single();
  if (adminProfileError && user) throw new Error(`Could not load admin profile: ${adminProfileError.message}`);

  const [
    { data: capabilities, error: capabilitiesError },
    { data: requirements, error: requirementsError },
    { data: categories, error: categoriesError },
    { data: countries, error: countriesError },
    { data: countryOverrides, error: overridesError },
  ] = await Promise.all([
    supabase
      .from("need_capabilities")
      .select("*, need_categories ( name, icon, sort_order )")
      .order("category_slug", { ascending: true })
      .order("name", { ascending: true }),
    supabase
      .from("verification_requirements")
      .select("*")
      .order("scope_type")
      .order("scope_id"),
    supabase
      .from("need_categories")
      .select("slug, name, icon, sort_order, verification_tier, is_active, allowed_plans")
      .order("sort_order")
      .order("name"),
    supabase.from("countries").select("code, name, is_active").order("name"),
    (supabase as any)
      .from("need_category_country_settings")
      .select("category_slug, country_code, is_enabled"),
  ]);
  if (capabilitiesError) throw new Error(`Could not load capability policies: ${capabilitiesError.message}`);
  if (requirementsError) throw new Error(`Could not load verification requirements: ${requirementsError.message}`);
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);

  const missingCategoryControls = /verification_tier|allowed_plans/i.test(categoriesError?.message ?? "");
  const missingCountrySettings =
    overridesError?.code === "42P01" ||
    overridesError?.code === "PGRST205" ||
    /need_category_country_settings/i.test(overridesError?.message ?? "");
  if (categoriesError && !missingCategoryControls) {
    throw new Error(`Could not load categories: ${categoriesError.message}`);
  }
  if (overridesError && !missingCountrySettings) {
    throw new Error(`Could not load category market settings: ${overridesError.message}`);
  }
  const categoryControlsReady = !missingCategoryControls && !missingCountrySettings;

  return (
    <div className="flex-1 space-y-6 p-6">
      <div className="flex items-center gap-3">
        <Link
          href="/settings"
          className="inline-flex items-center gap-1 text-xs text-ink-500 hover:text-ink-800"
        >
          <ArrowLeft className="h-3 w-3" /> Back to Settings
        </Link>
      </div>

      <Header
        title="Category & Capability Policies"
        description="Manage category tiers and market availability for postings and provider services, alongside verification rules."
        adminName={adminProfile?.full_name}
      />

      {categoryControlsReady ? (
        <Card>
          <CardContent className="p-5">
            <CategoryMarketControl
              categories={categories ?? []}
              countries={countries ?? []}
              countryOverrides={countryOverrides ?? []}
            />
          </CardContent>
        </Card>
      ) : (
        <Card>
          <CardHeader>
            <CardTitle className="text-sm text-clay-alert">Category controls need a database update</CardTitle>
          </CardHeader>
          <CardContent className="pt-0 text-sm text-ink-600">
            Apply <code>sql/patch_category_market_control.sql</code> to enable category tiers,
            plan access, and per-country visibility.
          </CardContent>
        </Card>
      )}

      {/* Explanation Banner */}
      <Card className="bg-paper-100 border-paper-300">
        <CardContent className="pt-5 pb-5 text-xs text-ink-700 space-y-1">
          <p className="font-semibold text-ink-900">Verification Policies (VERIFICATION_SPEC.md):</p>
          <ul className="list-disc pl-5 space-y-0.5">
            <li><strong>Open (No proof required):</strong> Capability is immediately active. No document uploads asked.</li>
            <li><strong>Optional Proof:</strong> Active upon selection. Proof can be uploaded later to earn the verified provider badge.</li>
            <li><strong>Required Proof:</strong> Inactive until admin reviews and approves valid evidence. Server blocks offers while inactive.</li>
          </ul>
        </CardContent>
      </Card>

      {/* Capability Catalog Table */}
      <Card>
        <CardHeader>
          <CardTitle className="text-sm font-semibold text-ink-900 flex items-center gap-2">
            <SlidersHorizontal className="h-4 w-4" /> Capability Policy Catalog
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Category</TableHead>
                <TableHead>Capability</TableHead>
                <TableHead>Slug</TableHead>
                <TableHead>Current Policy</TableHead>
                <TableHead>Status</TableHead>
                <TableHead className="w-[280px]">Adjust Policy</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {!capabilities?.length ? (
                <TableRow>
                  <TableCell colSpan={6} className="py-6 text-center text-xs text-ink-500">
                    No capabilities catalog found.
                  </TableCell>
                </TableRow>
              ) : (
                capabilities.map((cap) => (
                  <TableRow key={cap.slug}>
                    <TableCell className="font-medium text-ink-900">
                      {cap.need_categories?.icon} {cap.need_categories?.name || cap.category_slug}
                    </TableCell>
                    <TableCell className="font-medium text-ink-900">
                      {cap.name}
                    </TableCell>
                    <TableCell className="font-mono text-xs text-ink-500">
                      {cap.slug}
                    </TableCell>
                    <TableCell>
                      <Badge
                        variant={
                          cap.verification_policy === "required_proof"
                            ? "alert"
                            : cap.verification_policy === "optional_proof"
                            ? "signal"
                            : "neutral"
                        }
                        className="capitalize"
                      >
                        {cap.verification_policy.replace(/_/g, " ")}
                      </Badge>
                    </TableCell>
                    <TableCell>
                      <Badge variant={cap.is_active ? "confirm" : "neutral"}>
                        {cap.is_active ? "Enabled" : "Disabled"}
                      </Badge>
                    </TableCell>
                    <TableCell>
                      <CapabilityPolicyEditor
                        slug={cap.slug}
                        currentPolicy={cap.verification_policy}
                        isActive={cap.is_active}
                      />
                    </TableCell>
                  </TableRow>
                ))
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      {/* Verification Matrix Rules */}
      {requirements && requirements.length > 0 && (
        <Card>
          <CardHeader>
            <CardTitle className="text-sm font-semibold text-ink-900 flex items-center gap-2">
              <ShieldCheck className="h-4 w-4" /> Active Verification Requirements Matrix
            </CardTitle>
          </CardHeader>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Scope</TableHead>
                  <TableHead>Target Slug</TableHead>
                  <TableHead>Provider Type</TableHead>
                  <TableHead>Required Evidence Keys</TableHead>
                  <TableHead>Expiry (Days)</TableHead>
                  <TableHead>Active</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {requirements.map((req) => (
                  <TableRow key={`${req.scope_type}-${req.scope_id}-${req.provider_type}`}>
                    <TableCell className="text-xs capitalize font-medium text-ink-900">
                      {req.scope_type}
                    </TableCell>
                    <TableCell className="font-mono text-xs text-ink-700">
                      {req.scope_id}
                    </TableCell>
                    <TableCell className="text-xs capitalize text-ink-700">
                      {req.provider_type}
                    </TableCell>
                    <TableCell className="text-xs font-mono text-ink-600">
                      {req.required_evidence?.length ? req.required_evidence.join(", ") : "supporting_document"}
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      {req.expires_after_days ? `${req.expires_after_days} days` : "No expiry"}
                    </TableCell>
                    <TableCell>
                      <Badge variant={req.is_active ? "confirm" : "neutral"}>
                        {req.is_active ? "Active" : "Inactive"}
                      </Badge>
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </CardContent>
        </Card>
      )}
    </div>
  );
}

