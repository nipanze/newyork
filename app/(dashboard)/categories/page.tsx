import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { CategoryMarketControl } from "@/components/category-market-control";
import { CategoryCatalogControl } from "@/components/category-catalog-control";

export const dynamic = "force-dynamic";

export default async function CategoriesPage() {
  const supabase = await createClient();
  const [
    { data: categories, error: categoriesError },
    { data: countries, error: countriesError },
    { data: countryOverrides, error: overridesError },
    { data: loanCategories, error: loanCategoriesError },
    { data: loanPurposes, error: loanPurposesError },
    { data: currencies, error: currenciesError },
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
    (supabase as any)
      .from("loan_product_categories")
      .select("slug, name, sort_order, is_active")
      .order("sort_order"),
    (supabase as any)
      .from("loan_product_purposes")
      .select("category_slug, slug, name, sort_order, is_active")
      .order("sort_order"),
    (supabase as any)
      .from("currencies")
      .select("code, name, is_market_currency, market_country, forex_trading_enabled")
      .order("code"),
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
        description="Manage marketplace categories, loan categories and purposes, and currencies available for Forex."
      />

      <Card>
        <CardHeader>
          <CardTitle className="text-sm">Requests and provider categories</CardTitle>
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

      <CategoryCatalogControl
        loanCategories={loanCategories ?? []}
        loanPurposes={loanPurposes ?? []}
        currencies={currencies ?? []}
        loanError={loanCategoriesError ?? loanPurposesError}
        forexError={currenciesError}
      />
    </div>
  );
}
