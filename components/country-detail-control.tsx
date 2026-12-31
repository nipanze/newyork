"use client";

import { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { getCountryFlag } from "@/lib/country-flags";
import { formatDateTime } from "@/lib/utils";
import { SUBSCRIPTION_PLAN_LABELS } from "@/lib/types";

type CountryDetail = {
  code: string;
  name: string;
  currency_code: string;
  phone_prefix: string;
  is_active: boolean;
  forex_enabled: boolean;
};

type CategoryRow = {
  slug: string;
  name: string;
  icon: string;
  verification_tier: string;
  is_active: boolean;
  allowed_plans: string[];
};

export function CountryDetailControl({
  country: initialCountry,
  isLastActive,
  initialLenderPrice,
  initialProPrice,
  lenderUpdatedAt,
  proUpdatedAt,
  categories,
  categoryOverrides: initialOverrides,
}: {
  country: CountryDetail;
  isLastActive: boolean;
  initialLenderPrice: number;
  initialProPrice: number;
  lenderUpdatedAt?: string;
  proUpdatedAt?: string;
  categories: CategoryRow[];
  categoryOverrides: { category_slug: string; is_enabled: boolean }[];
}) {
  const router = useRouter();
  const [country, setCountry] = useState(initialCountry);
  const [lenderPrice, setLenderPrice] = useState(String(initialLenderPrice));
  const [proPrice, setProPrice] = useState(String(initialProPrice));
  const [savedLenderPrice, setSavedLenderPrice] = useState(initialLenderPrice);
  const [savedProPrice, setSavedProPrice] = useState(initialProPrice);
  const [overrides, setOverrides] = useState<Record<string, boolean>>(() => {
    const map: Record<string, boolean> = {};
    for (const row of initialOverrides) {
      map[row.category_slug] = row.is_enabled;
    }
    return map;
  });
  const [loadingKey, setLoadingKey] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  async function toggleMarketActive() {
    const nextValue = !country.is_active;
    setLoadingKey("is_active");
    setError(null);
    setNotice(null);
    try {
      const response = await fetch(`/api/admin/countries/${country.code}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ is_active: nextValue }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update market.");
      setCountry((prev) => ({ ...prev, is_active: nextValue }));
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not update market.");
    } finally {
      setLoadingKey(null);
    }
  }

  async function toggleForexEnabled() {
    const nextValue = !country.forex_enabled;
    setLoadingKey("forex_enabled");
    setError(null);
    setNotice(null);
    try {
      const response = await fetch(`/api/admin/countries/${country.code}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ forex_enabled: nextValue }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update Forex availability.");
      setCountry((prev) => ({ ...prev, forex_enabled: nextValue }));
      setNotice(`Forex ${nextValue ? "enabled" : "disabled"} for ${getCountryFlag(country.code)} ${country.name}.`);
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not update Forex availability.");
    } finally {
      setLoadingKey(null);
    }
  }

  async function savePrice(plan: "lender" | "pro") {
    const rawValue = plan === "lender" ? lenderPrice : proPrice;
    const parsed = Number(rawValue.trim());
    if (!Number.isSafeInteger(parsed) || parsed < 0 || parsed > 9_999_999_999) {
      setError("Price must be a whole number between 0 and 9,999,999,999.");
      return;
    }

    setLoadingKey(`price:${plan}`);
    setError(null);
    setNotice(null);
    try {
      const response = await fetch("/api/admin/subscription-prices", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          country_code: country.code,
          currency_code: country.currency_code,
          plan,
          price_amount: parsed,
        }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update subscription price.");
      if (plan === "lender") setSavedLenderPrice(parsed);
      else setSavedProPrice(parsed);
      setNotice(
        `Saved ${SUBSCRIPTION_PLAN_LABELS[plan]} price (${country.currency_code} ${parsed.toLocaleString()}).`
      );
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not update subscription price.");
    } finally {
      setLoadingKey(null);
    }
  }

  async function setCategoryAvailability(categorySlug: string, mode: string) {
    const isEnabled = mode === "inherit" ? null : mode === "enabled";
    setLoadingKey(`cat:${categorySlug}`);
    setError(null);
    setNotice(null);
    try {
      const response = await fetch(`/api/admin/settings/categories/${categorySlug}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          country_code: country.code,
          is_enabled: isEnabled,
        }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update category availability.");
      setOverrides((prev) => {
        const next = { ...prev };
        if (isEnabled === null) {
          delete next[categorySlug];
        } else {
          next[categorySlug] = isEnabled;
        }
        return next;
      });
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not update category availability.");
    } finally {
      setLoadingKey(null);
    }
  }

  return (
    <div className="space-y-6">
      {error && (
        <p role="alert" className="rounded-md border border-clay-alert/40 bg-clay-alert/10 px-4 py-2 text-xs text-clay-alert">
          {error}
        </p>
      )}
      {notice && (
        <p className="rounded-md border border-teal-confirm/40 bg-teal-confirm-soft px-4 py-2 text-xs text-teal-confirm">
          {notice}
        </p>
      )}

      {/* Market Status & Auth */}
      <Card>
        <CardHeader>
          <CardTitle className="text-sm">Market Live Status &amp; Auth Control</CardTitle>
        </CardHeader>
        <CardContent className="space-y-3 p-5">
          <p className="text-xs font-medium text-ink-500">Login, registration &amp; app visibility</p>
          <div className="flex flex-wrap items-center gap-3">
            <Badge variant={country.is_active ? "confirm" : "neutral"}>
              {country.is_active ? "Active (Login & App)" : "Inactive"}
            </Badge>
            <Button
              size="sm"
              variant={country.is_active ? "outline" : "confirm"}
              disabled={loadingKey !== null || (country.is_active && isLastActive)}
              title={
                country.is_active && isLastActive
                  ? "At least one country must remain active for user login and registration."
                  : undefined
              }
              onClick={toggleMarketActive}
            >
              {loadingKey === "is_active"
                ? "Saving…"
                : country.is_active
                  ? "Deactivate country"
                  : "Activate country"}
            </Button>
          </div>
          <p className="text-xs text-ink-500">
            {country.is_active && isLastActive
              ? "This is the only active country. Users are locked to it during login and registration."
              : country.is_active
                ? "Shown in the login/registration country selector when multiple countries are active."
                : "Hidden from login and registration country selection."}
            {" "}
            Category availability (including{" "}
            <Link href="/categories/forex_money_services" className="text-ink-800 underline hover:text-ink-900">
              Forex &amp; Money Services
            </Link>
            ) is controlled in the table below.
          </p>
          <div className="flex flex-wrap items-center gap-3 border-t border-paper-200 pt-3">
            <p className="text-xs font-medium text-ink-500">Forex marketplace availability</p>
            <Badge variant={country.forex_enabled ? "confirm" : "neutral"}>
              {country.forex_enabled ? "Enabled" : "Disabled"}
            </Badge>
            <Button
              size="sm"
              variant={country.forex_enabled ? "outline" : "confirm"}
              disabled={loadingKey !== null}
              onClick={toggleForexEnabled}
            >
              {loadingKey === "forex_enabled"
                ? "Saving…"
                : country.forex_enabled
                  ? "Disable Forex"
                  : "Enable Forex"}
            </Button>
            <p className="w-full text-xs text-ink-500">
              This market-wide switch is separate from the enabled trading currencies in{" "}
              <Link href="/categories" className="text-ink-800 underline hover:text-ink-900">
                Categories
              </Link>
              .
            </p>
          </div>
        </CardContent>
      </Card>

      {/* Subscription Pricing */}
      <Card>
        <CardHeader>
          <CardTitle className="text-sm">
            Subscription Pricing ({country.currency_code})
          </CardTitle>
        </CardHeader>
        <CardContent className="grid gap-6 p-5 md:grid-cols-2">
          <div className="space-y-2">
            <div className="flex items-center justify-between">
              <label className="text-xs font-medium text-ink-700" htmlFor="lender-price">
                Provider plan monthly price ({country.currency_code})
              </label>
              {lenderUpdatedAt && (
                <span className="text-[11px] text-ink-400">
                  Updated {formatDateTime(lenderUpdatedAt)}
                </span>
              )}
            </div>
            <div className="flex items-center gap-2">
              <Input
                id="lender-price"
                type="number"
                min={0}
                value={lenderPrice}
                onChange={(e) => setLenderPrice(e.target.value)}
                className="h-9 text-xs"
              />
              <Button
                size="sm"
                variant="confirm"
                disabled={loadingKey !== null || lenderPrice.trim() === String(savedLenderPrice)}
                onClick={() => savePrice("lender")}
              >
                {loadingKey === "price:lender" ? "Saving…" : "Save"}
              </Button>
            </div>
          </div>

          <div className="space-y-2">
            <div className="flex items-center justify-between">
              <label className="text-xs font-medium text-ink-700" htmlFor="pro-price">
                Pro monthly price ({country.currency_code})
              </label>
              {proUpdatedAt && (
                <span className="text-[11px] text-ink-400">
                  Updated {formatDateTime(proUpdatedAt)}
                </span>
              )}
            </div>
            <div className="flex items-center gap-2">
              <Input
                id="pro-price"
                type="number"
                min={0}
                value={proPrice}
                onChange={(e) => setProPrice(e.target.value)}
                className="h-9 text-xs"
              />
              <Button
                size="sm"
                variant="confirm"
                disabled={loadingKey !== null || proPrice.trim() === String(savedProPrice)}
                onClick={() => savePrice("pro")}
              >
                {loadingKey === "price:pro" ? "Saving…" : "Save"}
              </Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* Per-Country Category Availability */}
      <Card>
        <CardHeader>
          <CardTitle className="text-sm">
            Category Availability in {getCountryFlag(country.code)} {country.name} ({country.code})
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Category</TableHead>
                <TableHead>Global</TableHead>
                <TableHead>Tier</TableHead>
                <TableHead>Plans</TableHead>
                <TableHead>Override in {country.code}</TableHead>
                <TableHead>Effective</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {categories.map((cat) => {
                const override = overrides[cat.slug];
                const mode =
                  override === undefined ? "inherit" : override ? "enabled" : "disabled";
                const effective =
                  country.is_active && cat.is_active && (override ?? true);
                const busy = loadingKey === `cat:${cat.slug}`;

                return (
                  <TableRow key={cat.slug}>
                    <TableCell>
                      <Link
                        href={`/categories/${cat.slug}`}
                        className="font-medium text-ink-900 hover:underline"
                      >
                        {cat.icon ? `${cat.icon} ` : ""}
                        {cat.name}
                      </Link>
                      <p className="font-mono text-[11px] text-ink-400">{cat.slug}</p>
                    </TableCell>
                    <TableCell>
                      <Badge variant={cat.is_active ? "confirm" : "neutral"}>
                        {cat.is_active ? "On" : "Off"}
                      </Badge>
                    </TableCell>
                    <TableCell className="text-xs text-ink-700">
                      Tier {cat.verification_tier}
                    </TableCell>
                    <TableCell className="text-xs text-ink-500">
                      {cat.allowed_plans?.length ? cat.allowed_plans.join(", ") : "None"}
                    </TableCell>
                    <TableCell>
                      <div className="flex flex-wrap gap-1.5">
                        <Button
                          size="sm"
                          variant={mode === "inherit" ? "default" : "outline"}
                          disabled={busy || loadingKey !== null}
                          onClick={() => setCategoryAvailability(cat.slug, "inherit")}
                        >
                          Inherit
                        </Button>
                        <Button
                          size="sm"
                          variant={mode === "enabled" ? "confirm" : "outline"}
                          disabled={busy || loadingKey !== null}
                          onClick={() => setCategoryAvailability(cat.slug, "enabled")}
                        >
                          Enabled
                        </Button>
                        <Button
                          size="sm"
                          variant={mode === "disabled" ? "destructive" : "outline"}
                          disabled={busy || loadingKey !== null}
                          onClick={() => setCategoryAvailability(cat.slug, "disabled")}
                        >
                          Disabled
                        </Button>
                      </div>
                    </TableCell>
                    <TableCell>
                      <Badge variant={effective ? "confirm" : "neutral"}>
                        {effective ? "Available" : "Hidden"}
                      </Badge>
                    </TableCell>
                  </TableRow>
                );
              })}
            </TableBody>
          </Table>
        </CardContent>
      </Card>
    </div>
  );
}
