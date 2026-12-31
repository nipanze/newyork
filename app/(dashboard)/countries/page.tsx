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
import { StatCard } from "@/components/stat-card";
import { getCountryFlag } from "@/lib/country-flags";
import { formatAmount } from "@/lib/utils";
import { Globe2, Layers, Users, UserCheck } from "lucide-react";

export const dynamic = "force-dynamic";

export default async function CountriesPage() {
  const supabase = await createClient();

  const { data: countries, error: countriesError } = await supabase
    .from("countries")
    .select("code, name, currency_code, phone_prefix, is_active, forex_enabled")
    .order("is_active", { ascending: false })
    .order("code");
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);

  const activeCountries = (countries ?? []).filter((country) => country.is_active);

  let metricsByCountry = new Map<
    string,
    {
      code: string;
      users: number;
      activeUsers: number;
      activeRequests: number;
      revenue: number;
      successfulTransactions: number;
    }
  >();
  let revenueSummaryError: string | null = null;

  const [marketMetrics, revenueSummary] = await Promise.all([
    Promise.all(
      (countries ?? []).map(async (country) => {
        const [users, activeUsers, activeRequests] = await Promise.all([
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
            .from("needs_requests")
            .select("request_id", { count: "exact", head: true })
            .eq("country", country.code)
            .eq("status", "active"),
        ]);
        const error = users.error ?? activeUsers.error ?? activeRequests.error;
        if (error) {
          throw new Error(`Could not load activity for ${country.code}: ${error.message}`);
        }
        return {
          code: country.code,
          users: users.count ?? 0,
          activeUsers: activeUsers.count ?? 0,
          activeRequests: activeRequests.count ?? 0,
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

  return (
    <>
      <Header
        title="Markets"
        description="Market-level users, marketplace activity, and successful platform revenue. Configure pricing under Categories."
      />
      <main className="flex-1 space-y-5 overflow-y-auto p-6">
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
                label="Active accounts"
                value={[...metricsByCountry.values()].reduce((total, row) => total + row.activeUsers, 0)}
                icon={UserCheck}
                tone="confirm"
              />
              <StatCard
                label="Active requests"
                value={[...metricsByCountry.values()].reduce((total, row) => total + row.activeRequests, 0)}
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
                    <span className="font-semibold text-ink-900">Single-country mode ({getCountryFlag(activeCountries[0].code)} {activeCountries[0].name}):</span>{" "}
                    Login and registration in the users app are locked to {getCountryFlag(activeCountries[0].code)} {activeCountries[0].name} ({activeCountries[0].phone_prefix}).
                    The country selector arrow is hidden and the drawer will not open. Activate another country below to enable the country picker.
                  </p>
                ) : (
                  <p>
                    <span className="font-semibold text-ink-900">Multi-country mode ({activeCountries.length} active):</span>{" "}
                    Login and registration show the country selector drawer with only:{" "}
                    <span className="font-medium text-ink-900">
                      {activeCountries.map((country) => `${getCountryFlag(country.code)} ${country.name} (${country.phone_prefix})`).join(", ")}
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
                    <TableHead>Forex</TableHead>
                    <TableHead>Users</TableHead>
                    <TableHead>Active requests</TableHead>
                    <TableHead>All-time successful revenue</TableHead>
                    <TableHead>Paid transactions</TableHead>
                    <TableHead>Quick Toggle</TableHead>
                    <TableHead className="text-right">Details</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {countries?.map((c) => {
                    const metrics = metricsByCountry.get(c.code);
                    return (
                      <TableRow key={c.code}>
                        <TableCell>
                          <Link
                            href={`/countries/${c.code}`}
                            className="font-medium text-ink-900 hover:underline"
                          >
                            {getCountryFlag(c.code)} {c.name} <span className="text-ink-500">({c.code})</span>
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
                        <TableCell>
                          <Badge variant={c.forex_enabled ? "confirm" : "neutral"}>
                            {c.forex_enabled ? "Enabled" : "Disabled"}
                          </Badge>
                        </TableCell>
                        <TableCell className="text-xs text-ink-500">
                          <span className="font-medium text-ink-800">{metrics?.users ?? 0} total</span>
                          <p>{metrics?.activeUsers ?? 0} active</p>
                        </TableCell>
                        <TableCell className="text-xs text-ink-500">
                          {metrics?.activeRequests ?? 0}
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
                            forexEnabled={c.forex_enabled}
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
      </main>
    </>
  );
}
