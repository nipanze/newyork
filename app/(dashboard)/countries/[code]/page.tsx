import Link from "next/link";
import { notFound } from "next/navigation";
import { ArrowLeft } from "lucide-react";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent } from "@/components/ui/card";
import { CountryDetailControl } from "@/components/country-detail-control";

export const dynamic = "force-dynamic";

const DEFAULT_FALLBACK_PRICES: Record<string, { lender: number; pro: number }> = {
  UG: { lender: 19900, pro: 49900 },
  KE: { lender: 690, pro: 1790 },
  TZ: { lender: 12900, pro: 32900 },
  RW: { lender: 6500, pro: 16500 },
  BI: { lender: 15000, pro: 38000 },
  SS: { lender: 2500, pro: 6500 },
  CD: { lender: 14000, pro: 35000 },
  SO: { lender: 3000, pro: 7500 },
};

export default async function CountryDetailPage({
  params,
}: {
  params: Promise<{ code: string }>;
}) {
  const { code } = await params;
  const countryCode = code.toUpperCase();
  const supabase = await createClient();

  const [
    { data: country, error: countryError },
    { count: activeCountriesCount, error: activeCountError },
    { count: usersCount, error: usersError },
    { count: activeLoansCount, error: loansError },
    { count: activeForexCount, error: forexError },
    { data: priceRows, error: pricesError },
    { data: categories, error: categoriesError },
    { data: categoryOverrides, error: overridesError },
  ] = await Promise.all([
    supabase
      .from("countries")
      .select("code, name, currency_code, phone_prefix, is_active, forex_enabled")
      .eq("code", countryCode)
      .maybeSingle(),
    supabase
      .from("countries")
      .select("code", { count: "exact", head: true })
      .eq("is_active", true),
    supabase
      .from("profiles")
      .select("id", { count: "exact", head: true })
      .eq("country", countryCode),
    supabase
      .from("loan_requests")
      .select("id", { count: "exact", head: true })
      .eq("country", countryCode)
      .eq("status", "active"),
    (supabase as any)
      .from("forex_requests")
      .select("id", { count: "exact", head: true })
      .eq("country", countryCode)
      .eq("status", "active"),
    supabase
      .from("subscription_prices")
      .select("plan, price_amount, updated_at")
      .eq("country_code", countryCode),
    supabase
      .from("need_categories")
      .select("slug, name, icon, sort_order, verification_tier, is_active, allowed_plans")
      .order("sort_order")
      .order("name"),
    (supabase as any)
      .from("need_category_country_settings")
      .select("category_slug, is_enabled")
      .eq("country_code", countryCode),
  ]);

  if (countryError) throw new Error(`Could not load market: ${countryError.message}`);
  if (!country) notFound();
  if (activeCountError) throw new Error(`Could not count active markets: ${activeCountError.message}`);
  if (usersError) throw new Error(`Could not load accounts: ${usersError.message}`);
  if (loansError) throw new Error(`Could not load loans: ${loansError.message}`);
  if (forexError) throw new Error(`Could not load forex requests: ${forexError.message}`);
  if (pricesError) throw new Error(`Could not load subscription pricing: ${pricesError.message}`);
  if (categoriesError) throw new Error(`Could not load categories: ${categoriesError.message}`);
  if (overridesError) throw new Error(`Could not load category overrides: ${overridesError.message}`);

  const lenderRow = priceRows?.find((row) => row.plan === "lender");
  const proRow = priceRows?.find((row) => row.plan === "pro");
  const fallback = DEFAULT_FALLBACK_PRICES[country.code] ?? { lender: 19900, pro: 49900 };

  return (
    <div className="flex-1 space-y-6 p-6">
      <div>
        <Link
          href="/countries"
          className="inline-flex items-center gap-1 text-xs text-ink-500 hover:text-ink-900"
        >
          <ArrowLeft className="h-3 w-3" /> Back to Markets
        </Link>
      </div>

      <Header
        title={`${country.name} (${country.code})`}
        description={`${country.currency_code} · ${country.phone_prefix} — Manage auth visibility, forex status, subscription pricing, and category availability.`}
      />

      <div className="grid gap-4 sm:grid-cols-3">
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-ink-500">Accounts</p>
            <p className="mt-1 text-xl font-semibold text-ink-950">{usersCount ?? 0}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-ink-500">Active Loans</p>
            <p className="mt-1 text-xl font-semibold text-ink-950">{activeLoansCount ?? 0}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-ink-500">Active Forex Requests</p>
            <p className="mt-1 text-xl font-semibold text-ink-950">{activeForexCount ?? 0}</p>
          </CardContent>
        </Card>
      </div>

      <CountryDetailControl
        country={country}
        isLastActive={country.is_active && (activeCountriesCount ?? 0) <= 1}
        initialLenderPrice={lenderRow?.price_amount ?? fallback.lender}
        initialProPrice={proRow?.price_amount ?? fallback.pro}
        lenderUpdatedAt={lenderRow?.updated_at}
        proUpdatedAt={proRow?.updated_at}
        categories={(categories ?? []) as any}
        categoryOverrides={categoryOverrides ?? []}
      />
    </div>
  );
}
