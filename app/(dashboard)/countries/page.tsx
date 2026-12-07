import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent } from "@/components/ui/card";
import { CountryToggles } from "@/components/country-toggles";
import { SubscriptionPricingManager } from "@/components/subscription-pricing-manager";

export const dynamic = "force-dynamic";

export default async function CountriesPage() {
  const supabase = await createClient();

  const [
    { data: countries, error: countriesError },
    { data: prices, error: pricesError },
  ] = await Promise.all([
    supabase
      .from("countries")
      .select("code, name, currency_code, phone_prefix, is_active, forex_enabled")
      .order("is_active", { ascending: false })
      .order("code"),
    supabase
      .from("subscription_prices")
      .select("id, country_code, currency_code, plan, price_amount, price_minor_units, updated_at"),
  ]);
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);
  if (pricesError) throw new Error(`Could not load subscription pricing: ${pricesError.message}`);

  const marketMetrics = await Promise.all(
    (countries ?? []).map(async (country) => {
      const [users, loans, forex] = await Promise.all([
        supabase
          .from("profiles")
          .select("id", { count: "exact", head: true })
          .eq("country", country.code),
        supabase
          .from("loan_requests")
          .select("id", { count: "exact", head: true })
          .eq("country", country.code)
          .eq("status", "active"),
        (supabase as any)
          .from("forex_requests")
          .select("id", { count: "exact", head: true })
          .eq("country", country.code)
          .eq("status", "active"),
      ]);
      const error = users.error ?? loans.error ?? forex.error;
      if (error) {
        throw new Error(`Could not load activity for ${country.code}: ${error.message}`);
      }
      return {
        code: country.code,
        users: users.count ?? 0,
        activeLoans: loans.count ?? 0,
        activeForex: forex.count ?? 0,
      };
    })
  );
  const metricsByCountry = new Map(marketMetrics.map((metrics) => [metrics.code, metrics]));

  return (
    <>
      <Header
        title="Markets & Subscription Pricing"
        description="Lending and forex live status per market, and subscription fee control per currency."
      />
      <main className="flex-1 space-y-6 overflow-y-auto p-6">
        <SubscriptionPricingManager
          countries={countries ?? []}
          initialPrices={prices ?? []}
        />

        <div className="space-y-3">
          <h2 className="text-sm font-semibold text-ink-900 tracking-tight">Market Live Status</h2>
          {countries?.map((c) => (
            <Card key={c.code}>
              <CardContent className="flex flex-wrap items-center justify-between gap-4 p-4">
                <div className="min-w-52">
                  <p className="font-medium text-ink-900">
                    {c.name} <span className="text-ink-500">({c.code})</span>
                  </p>
                  <p className="text-xs text-ink-500">
                    {c.currency_code} · {c.phone_prefix}
                  </p>
                  <p className="mt-1 text-xs font-medium text-ink-700">
                    {c.is_active && c.forex_enabled
                      ? "Ready · lending and forex live"
                      : c.is_active
                        ? "Ready · lending live"
                        : c.forex_enabled
                          ? "Partial · forex live, lending off"
                          : "Not launched"}
                  </p>
                  <p className="mt-1 text-xs text-ink-500">
                    {metricsByCountry.get(c.code)?.users ?? 0} accounts ·{" "}
                    {metricsByCountry.get(c.code)?.activeLoans ?? 0} active loans ·{" "}
                    {metricsByCountry.get(c.code)?.activeForex ?? 0} active forex requests
                  </p>
                </div>
                <CountryToggles code={c.code} isActive={c.is_active} forexEnabled={c.forex_enabled} />
              </CardContent>
            </Card>
          ))}
        </div>
      </main>
    </>
  );
}
