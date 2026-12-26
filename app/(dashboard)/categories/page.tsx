import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { CategoryMarketControl } from "@/components/category-market-control";
import { ProviderMonetisationManager } from "@/components/provider-monetisation-manager";
import { ProviderCategoryRegistrationManager } from "@/components/provider-category-registration-manager";
import { CategoryActivationPricingManager } from "@/components/category-activation-pricing-manager";
import { getParam, type DashboardSearchParams } from "@/lib/dashboard-filters";
import { cn } from "@/lib/utils";

export const dynamic = "force-dynamic";

export default async function CategoriesPage({
  searchParams,
}: {
  searchParams: Promise<DashboardSearchParams>;
}) {
  const params = await searchParams;
  const requestedTab = getParam(params, "tab");
  const activeTab =
    requestedTab === "monetisation" ||
    requestedTab === "registrations" ||
    requestedTab === "activation-pricing"
      ? requestedTab
      : "categories";
  const supabase = await createClient();
  const [
    { data: categories, error: categoriesError },
    { data: countries, error: countriesError },
    { data: countryOverrides, error: overridesError },
  ] = await Promise.all([
    supabase
      .from("need_categories")
      .select("slug, name, icon, sort_order, verification_tier, is_active, allowed_plans")
      .order("verification_tier")
      .order("sort_order")
      .order("name"),
    supabase.from("countries").select("code, name, currency_code, phone_prefix, is_active").order("name"),
    (supabase as any)
      .from("need_category_country_settings")
      .select("category_slug, country_code, is_enabled"),
  ]);

  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);

  const requestedPostsBySlug: Record<string, number> = {};
  const categorySlugByLegacyValue = new Map(
    (categories ?? []).flatMap((category) => [
      [category.slug.trim().toLowerCase(), category.slug] as [string, string],
      [category.name.trim().toLowerCase(), category.slug] as [string, string],
    ])
  );
  const pageSize = 1000;
  for (let offset = 0; ; offset += pageSize) {
    const { data: requestedPosts, error: requestedPostsError } = await supabase
      .from("needs_requests")
      .select("category_slug, category")
      .eq("status", "active")
      .range(offset, offset + pageSize - 1);

    if (requestedPostsError) {
      throw new Error(`Could not load requested posts: ${requestedPostsError.message}`);
    }

    for (const post of requestedPosts ?? []) {
      const slugMatch =
        typeof post.category_slug === "string"
          ? categorySlugByLegacyValue.get(post.category_slug.trim().toLowerCase())
          : undefined;
      const nameMatch =
        typeof post.category === "string"
          ? categorySlugByLegacyValue.get(post.category.trim().toLowerCase())
          : undefined;
      const legacySlug = slugMatch ?? nameMatch;
      if (!legacySlug) continue;
      requestedPostsBySlug[legacySlug] =
        (requestedPostsBySlug[legacySlug] ?? 0) + 1;
    }

    if (!requestedPosts || requestedPosts.length < pageSize) break;
  }

  const missingCategoryControls =
    /verification_tier|allowed_plans|need_category_country_settings/i.test(
      `${categoriesError?.message ?? ""} ${overridesError?.message ?? ""}`
    ) ||
    overridesError?.code === "42P01" ||
    overridesError?.code === "PGRST205";

  return (
    <div className="flex-1 space-y-6 p-6">
      <Header
        title="Categories"
        description="Manage marketplace categories, their country-specific activation prices, and Provider Plan and Pro pricing."
      />

      <div className="flex flex-wrap items-center gap-2 border-b border-paper-300 pb-3">
        {[
          { key: "categories", label: "Marketplace categories" },
          { key: "activation-pricing", label: "Category activation pricing" },
          { key: "monetisation", label: "Provider & Pro pricing" },
          { key: "registrations", label: "Provider activations" },
        ].map((tab) => (
          <Link
            key={tab.key}
            href={
              tab.key === "categories"
                ? "/categories"
                : `/categories?tab=${tab.key}`
            }
            className={cn(
              "rounded-md border px-3 py-1.5 text-xs font-medium transition-colors",
              activeTab === tab.key
                ? "border-ink-900 bg-ink-900 text-paper-50"
                : "border-paper-300 bg-paper-100 text-ink-700 hover:bg-paper-200 hover:text-ink-900"
            )}
          >
            {tab.label}
          </Link>
        ))}
      </div>

      {activeTab === "activation-pricing" ? (
        <CategoryActivationPricingManager />
      ) : activeTab === "monetisation" ? (
        <ProviderMonetisationManager countries={countries ?? []} />
      ) : activeTab === "registrations" ? (
        <ProviderCategoryRegistrationManager />
      ) : (
        <Card>
          <CardHeader>
            <CardTitle className="text-sm">Marketplace categories</CardTitle>
          </CardHeader>
          <CardContent className="p-5">
            {categoriesError && !missingCategoryControls ? (
              <p role="alert" className="text-sm text-clay-alert">
                Could not load request categories: {categoriesError.message}
              </p>
            ) : missingCategoryControls ? (
              <p role="alert" className="text-sm text-clay-alert">
                Apply <code>sql/patch_category_market_control.sql</code> to enable category controls.
              </p>
            ) : overridesError ? (
              <p role="alert" className="text-sm text-clay-alert">
                Could not load market-specific category availability: {overridesError.message}
              </p>
            ) : (
              <CategoryMarketControl
                categories={categories ?? []}
                countries={countries ?? []}
                countryOverrides={countryOverrides ?? []}
                requestedPostsBySlug={requestedPostsBySlug}
              />
            )}
          </CardContent>
        </Card>
      )}
    </div>
  );
}
