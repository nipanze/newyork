import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { Header } from "@/components/header";
import { Badge } from "@/components/ui/badge";
import { Card, CardContent } from "@/components/ui/card";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { CountryToggles } from "@/components/country-toggles";
import { MonetisationPricingManager } from "@/components/monetisation-pricing-manager";
import { getParam, type DashboardSearchParams } from "@/lib/dashboard-filters";
import { cn } from "@/lib/utils";

export const dynamic = "force-dynamic";

type MarketsTab = "status" | "pricing";

export default async function CountriesPage({
  searchParams,
}: {
  searchParams: Promise<DashboardSearchParams>;
}) {
  const params = await searchParams;
  const rawTab = getParam(params, "tab");
  const activeTab: MarketsTab = rawTab === "pricing" ? "pricing" : "status";

  const supabase = await createClient();

  const { data: countries, error: countriesError } = await supabase
    .from("countries")
    .select("code, name, currency_code, phone_prefix, is_active")
    .order("is_active", { ascending: false })
    .order("code");
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);

  const activeCountries = (countries ?? []).filter((country) => country.is_active);

  let providerOptions: {
    country_code: string;
    currency_code: string;
    duration_type: "daily" | "weekly" | "monthly";
    duration_days: number;
    price_minor_units: number;
    enabled: boolean;
  }[] = [];
  let categoryPrices: {
    country_code: string;
    currency_code: string;
    tier: "A" | "B" | "C";
    activation_price_minor_units: number;
    enabled: boolean;
  }[] = [];
  let proOptions: {
    country_code: string;
    currency_code: string;
    price_minor_units: number;
    enabled: boolean;
  }[] = [];

  if (activeTab === "pricing") {
    const adminAccess = await requireAdmin();
    if ("error" in adminAccess) redirect("/login");
    const adminClient = createAdminClient();
    const [
      { data: planRows, error: planError },
      { data: activationRows, error: activationError },
      { data: proRows, error: proError },
    ] = await Promise.all([
      adminClient
        .from("provider_plan_options")
        .select("country_code, currency_code, duration_type, duration_days, price_minor_units, enabled"),
      adminClient
        .from("category_activation_prices")
        .select("country_code, currency_code, tier, activation_price_minor_units, enabled"),
      adminClient
        .from("pro_membership_options")
        .select("country_code, currency_code, price_minor_units, enabled"),
    ]);
    if (planError) throw new Error(`Could not load Provider Plan options: ${planError.message}`);
    if (activationError) throw new Error(`Could not load category activation prices: ${activationError.message}`);
    if (proError) throw new Error(`Could not load Pro Membership options: ${proError.message}`);
    providerOptions = planRows ?? [];
    categoryPrices = activationRows ?? [];
    proOptions = proRows ?? [];
  }

  let metricsByCountry = new Map<
    string,
    { code: string; users: number; activeLoans: number; activeForex: number }
  >();

  if (activeTab === "status") {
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
    metricsByCountry = new Map(marketMetrics.map((metrics) => [metrics.code, metrics]));
  }

  const tabs: { key: MarketsTab; label: string }[] = [
    { key: "status", label: `Market Status & Auth (${activeCountries.length} active)` },
    { key: "pricing", label: "Subscription Pricing" },
  ];

  return (
    <>
      <Header
        title="Markets & Subscription Pricing"
        description="Control market availability and configure category activation, Provider Plan, and Pro Membership pricing per country."
      />
      <main className="flex-1 space-y-5 overflow-y-auto p-6">
        <div className="flex flex-wrap items-center gap-2 border-b border-paper-300 pb-3">
          {tabs.map((tab) => (
            <Link
              key={tab.key}
              href={`/countries?tab=${tab.key}`}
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

        {activeTab === "pricing" ? (
          <MonetisationPricingManager
            countries={countries ?? []}
            providerOptions={providerOptions}
            categoryPrices={categoryPrices}
            proOptions={proOptions}
          />
        ) : (
          <div className="space-y-3">
            <Card>
              <CardContent className="p-4 text-xs text-ink-700">
                {activeCountries.length === 0 ? (
                  <p className="font-medium text-clay-alert">
                    No countries are currently active. Activate at least one country below so users can log in and register.
                  </p>
                ) : activeCountries.length === 1 ? (
                  <p>
                    <span className="font-semibold text-ink-900">Single-country mode ({activeCountries[0].name}):</span>{" "}
                    Login and registration in the users app are locked to {activeCountries[0].name} ({activeCountries[0].phone_prefix}).
                    The country selector arrow is hidden and the drawer will not open. Activate another country below to enable the country picker.
                  </p>
                ) : (
                  <p>
                    <span className="font-semibold text-ink-900">Multi-country mode ({activeCountries.length} active):</span>{" "}
                    Login and registration show the country selector drawer with only:{" "}
                    <span className="font-medium text-ink-900">
                      {activeCountries.map((country) => `${country.name} (${country.phone_prefix})`).join(", ")}
                    </span>
                    .
                  </p>
                )}
              </CardContent>
            </Card>

            <div className="rounded-md border border-paper-300 bg-paper-100">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Market</TableHead>
                    <TableHead>Login &amp; App</TableHead>
                    <TableHead>Activity</TableHead>
                    <TableHead>Quick Toggle</TableHead>
                    <TableHead className="text-right">Details</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {countries?.map((c) => {
                    const metrics = metricsByCountry.get(c.code);
                    const activeRequests = (metrics?.activeLoans ?? 0) + (metrics?.activeForex ?? 0);
                    return (
                      <TableRow key={c.code}>
                        <TableCell>
                          <Link
                            href={`/countries/${c.code}`}
                            className="font-medium text-ink-900 hover:underline"
                          >
                            {c.name} <span className="text-ink-500">({c.code})</span>
                          </Link>
                          <p className="text-xs text-ink-500">
                            {c.currency_code} · {c.phone_prefix}
                          </p>
                        </TableCell>
                        <TableCell>
                          <Badge variant={c.is_active ? "confirm" : "neutral"}>
                            {c.is_active ? "Active" : "Inactive"}
                          </Badge>
                        </TableCell>
                        <TableCell className="text-xs text-ink-500">
                          {metrics?.users ?? 0} accounts · {activeRequests} active requests
                        </TableCell>
                        <TableCell>
                          <CountryToggles
                            code={c.code}
                            isActive={c.is_active}
                            isLastActive={c.is_active && activeCountries.length <= 1}
                          />
                        </TableCell>
                        <TableCell className="text-right">
                          <Link
                            href={`/countries/${c.code}`}
                            className="text-xs font-medium text-ink-700 hover:text-ink-900 underline"
                          >
                            Configure →
                          </Link>
                        </TableCell>
                      </TableRow>
                    );
                  })}
                </TableBody>
              </Table>
            </div>
          </div>
        )}
      </main>
    </>
  );
}
