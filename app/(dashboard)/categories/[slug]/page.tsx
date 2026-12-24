import Link from "next/link";
import { notFound } from "next/navigation";
import { ArrowLeft } from "lucide-react";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent } from "@/components/ui/card";
import { CategoryDetailControl } from "@/components/category-detail-control";
import { CategoryCatalogControl } from "@/components/category-catalog-control";

export const dynamic = "force-dynamic";

export default async function CategoryDetailPage({
  params,
}: {
  params: Promise<{ slug: string }>;
}) {
  const { slug } = await params;
  const supabase = await createClient();

  const isLoansCategory = slug === "financial_services";
  const isForexCategory = slug === "forex_money_services";

  const [
    { data: category, error: categoryError },
    { data: countries, error: countriesError },
    { data: countryOverrides, error: overridesError },
    { data: activationPrices, error: activationPricesError },
    { data: capabilities, error: capabilitiesError },
    loanCategoriesRes,
    loanPurposesRes,
    currenciesRes,
  ] = await Promise.all([
    supabase
      .from("need_categories")
      .select("slug, name, icon, description, verification_tier, is_active, allowed_plans")
      .eq("slug", slug)
      .maybeSingle(),
    supabase.from("countries").select("code, name, currency_code, is_active").order("name"),
    (supabase as any)
      .from("need_category_country_settings")
      .select("country_code, is_enabled")
      .eq("category_slug", slug),
    (supabase as any)
      .from("category_activation_prices_by_category")
      .select("country_code, currency_code, activation_price_minor_units, enabled, updated_at")
      .eq("category_slug", slug),
    supabase
      .from("need_capabilities")
      .select("slug, name, verification_policy, is_active")
      .eq("category_slug", slug)
      .order("name"),
    isLoansCategory
      ? (supabase as any)
          .from("loan_product_categories")
          .select("slug, name, sort_order, is_active")
          .in("slug", ["personal", "business", "asset_financing", "property"])
          .order("sort_order")
      : Promise.resolve({ data: [], error: null }),
    isLoansCategory
      ? (supabase as any)
          .from("loan_product_purposes")
          .select("category_slug, slug, name, sort_order, is_active")
          .in("category_slug", ["personal", "business", "asset_financing", "property"])
          .order("sort_order")
      : Promise.resolve({ data: [], error: null }),
    isForexCategory
      ? (supabase as any)
          .from("currencies")
          .select("code, name, is_market_currency, market_country, forex_trading_enabled")
          .order("code")
      : Promise.resolve({ data: [], error: null }),
  ]);

  if (categoryError) throw new Error(`Could not load category: ${categoryError.message}`);
  if (!category) notFound();
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);
  if (overridesError) throw new Error(`Could not load market settings: ${overridesError.message}`);
  if (capabilitiesError) throw new Error(`Could not load capabilities: ${capabilitiesError.message}`);

  return (
    <div className="flex-1 space-y-6 p-6">
      <div>
        <Link
          href="/categories"
          className="inline-flex items-center gap-1 text-xs text-ink-500 hover:text-ink-900"
        >
          <ArrowLeft className="h-3 w-3" /> Back to Categories
        </Link>
      </div>

      <Header
        title={`${category.icon ? `${category.icon} ` : ""}${category.name}`}
        description={
          category.description ||
          `Control global status, verification tier, plan access, per-country availability and activation pricing, and capabilities for ${category.slug}.`
        }
      />

      <CategoryDetailControl
        category={category as any}
        countries={countries ?? []}
        countryOverrides={countryOverrides ?? []}
        activationPrices={activationPrices ?? []}
        activationPricingError={activationPricesError?.message ?? null}
        capabilities={(capabilities ?? []) as any}
      />

      {(isLoansCategory || isForexCategory) && (
        <Card>
          <CardContent className="p-5">
            <CategoryCatalogControl
              section={isLoansCategory ? "loans" : "forex"}
              loanCategories={loanCategoriesRes.data ?? []}
              loanPurposes={loanPurposesRes.data ?? []}
              currencies={currenciesRes.data ?? []}
              loanError={loanCategoriesRes.error ?? loanPurposesRes.error}
              forexError={currenciesRes.error}
            />
          </CardContent>
        </Card>
      )}
    </div>
  );
}
