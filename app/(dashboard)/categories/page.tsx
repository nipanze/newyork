import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { CategoryMarketControl } from "@/components/category-market-control";

export const dynamic = "force-dynamic";

export default async function CategoriesPage() {
  const supabase = await createClient();
  const [
    { data: categories, error: categoriesError },
    { data: countries, error: countriesError },
    { data: countryOverrides, error: overridesError },
  ] = await Promise.all([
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

  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);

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
        description="Overview of marketplace categories. Click any category to configure its tier, plans, per-country availability, and sub-catalogs."
      />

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
            />
          )}
        </CardContent>
      </Card>
    </div>
  );
}
