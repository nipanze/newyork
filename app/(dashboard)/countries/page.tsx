import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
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
import { SubscriptionPricingManager } from "@/components/subscription-pricing-manager";
import { StatCard } from "@/components/stat-card";
import { getParam, type DashboardSearchParams } from "@/lib/dashboard-filters";
import { cn, formatAmount } from "@/lib/utils";
import { Globe2, Layers, Users, UserCheck } from "lucide-react";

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

  let prices: {
    id: string;
    country_code: string;
    currency_code: string;
    plan: "lender" | "pro";
    price_amount: number;
    price_minor_units: number;
    updated_at: string;
  }[] = [];

  if (activeTab === "pricing") {
    const { data: priceRows, error: pricesError } = await supabase
      .from("subscription_prices")
      .select("id, country_code, currency_code, plan, price_amount, price_minor_units, updated_at");
    if (pricesError) throw new Error(`Could not load subscription pricing: ${pricesError.message}`);
    prices = priceRows ?? [];
  }

  let metricsByCountry = new Map<
    string,
    {
      code: string;
      users: number;
      activeUsers: number;
      activeLoans: number;
      activeForex: number;
      revenue: number;
      successfulTransactions: number;
    }
  >();
  let revenueSummaryError: string | null = null;

  if (activeTab === "status") {
    const [marketMetrics, revenueSummary] = await Promise.all([
      Promise.all(
        (countries ?? []).map(async (country) => {
          const [users, activeUsers, loans, forex] = await Promise.all([
            supabase
              .from("profiles")
              .select("id", { count: "exact", head: true })
              .eq("country", country.code),
            supabase
              .from("profiles")
              .select("id", { count: "exact", head: true })
              .eq("country", country.code)
              .eq("account_status", "active"),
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
          const error = users.error ?? activeUsers.error ?? loans.error ?? forex.error;
          if (error) {
            throw new Error(`Could not load activity for ${country.code}: ${error.message}`);
          }
          return {
            code: country.code,
            users: users.count ?? 0,
            activeUsers: activeUsers.count ?? 0,
            activeLoans: loans.count ?? 0,
            activeForex: forex.count ?? 0,
          };
        })
      ),
      supabase.rpc("admin_market_revenue_summary"),
    ]);

    revenueSummaryError = revenueSummary.error
      ? `Could not load market revenue: ${revenueSummary.error.message}. Apply sql/20261224140000_admin_market_revenue_summary.sql in Supabase.`
      : null;
    const revenueByCountry = new Map<string, {
      revenue: number;
      successfulTransactions: number;
    }>(
      (revenueSummary.data ?? []).map((row: {
        country_code: string;
        revenue_minor_units: number | string;
        successful_transaction_count: number;
      }) => [
        row.country_code,
        {
          revenue: Number(row.revenue_minor_units),
          successfulTransactions: Number(row.successful_transaction_count),
        },
      ] as [string, { revenue: number; successfulTransactions: number }])
    );

    metricsByCountry = new Map(
      marketMetrics.map((metrics) => [
        metrics.code,
        {
          ...metrics,
          revenue: revenueByCountry.get(metrics.code)?.revenue ?? 0,
          successfulTransactions:
            revenueByCountry.get(metrics.code)?.successfulTransactions ?? 0,
        },
      ])
    );
  }

  const tabs: { key: MarketsTab; label: string }[] = [
    { key: "status", label: `Market Status & Auth (${activeCountries.length} active)` },
    { key: "pricing", label: "Legacy Subscription Pricing" },
  ];

  return (
    <>
      <Header
        title="Markets"
        description="Control country login, registration, and market availability. Provider Plan and Pro pricing are managed under Categories."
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
          <SubscriptionPricingManager
            countries={countries ?? []}
            initialPrices={prices}
          />
        ) : (
          <div className="space-y-3">
            <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
              <StatCard
                label="Markets"
                value={(countries ?? []).length}
                icon={Globe2}
              />
              <StatCard
                label="Total users"
                value={[...metricsByCountry.values()].reduce((total, row) => total + row.users, 0)}
                icon={Users}
              />
              <StatCard
                label="Active users"
                value={[...metricsByCountry.values()].reduce((total, row) => total + row.activeUsers, 0)}
                icon={UserCheck}
                tone="confirm"
              />
              <StatCard
                label="Active requests"
                value={[...metricsByCountry.values()].reduce(
                  (total, row) => total + row.activeLoans + row.activeForex,
                  0
                )}
                icon={Layers}
              />
            </div>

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

            {revenueSummaryError && (
              <p role="alert" className="rounded-md border border-clay-alert/30 bg-white p-3 text-xs text-clay-alert">
                {revenueSummaryError}
              </p>
            )}

            <div className="rounded-md border border-paper-300 bg-paper-100">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Market</TableHead>
                    <TableHead>Login &amp; App</TableHead>
                    <TableHead>Users</TableHead>
                    <TableHead>Active requests</TableHead>
                    <TableHead>Successful revenue</TableHead>
                    <TableHead>Paid transactions</TableHead>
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
                          <span className="font-medium text-ink-800">{metrics?.users ?? 0} total</span>
                          <p>{metrics?.activeUsers ?? 0} active</p>
                        </TableCell>
                        <TableCell className="text-xs text-ink-500">
                          {activeRequests}
                        </TableCell>
                        <TableCell className="text-xs font-medium text-ink-800">
                          {revenueSummaryError
                            ? "Unavailable"
                            : formatAmount(metrics?.revenue ?? 0, c.currency_code)}
                        </TableCell>
                        <TableCell className="text-xs text-ink-500">
                          {revenueSummaryError ? "—" : metrics?.successfulTransactions ?? 0}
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
