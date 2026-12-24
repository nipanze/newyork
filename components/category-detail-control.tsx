"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { SUBSCRIPTION_PLAN_LABELS, SUBSCRIPTION_PLANS } from "@/lib/types";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";

type CategoryDetail = {
  slug: string;
  name: string;
  icon: string;
  description: string | null;
  verification_tier: string;
  is_active: boolean;
  allowed_plans: string[];
};

type Country = {
  code: string;
  name: string;
  currency_code: string;
  is_active: boolean;
};

type ActivationPrice = {
  country_code: string;
  currency_code: string;
  activation_price_minor_units: number;
  enabled: boolean;
  updated_at: string;
};

type CountryOverride = {
  country_code: string;
  is_enabled: boolean;
};

type Capability = {
  slug: string;
  name: string;
  verification_policy: string | null;
  is_active: boolean;
};

const PLANS = SUBSCRIPTION_PLANS;

export function CategoryDetailControl({
  category: initialCategory,
  countries,
  countryOverrides,
  activationPrices: initialActivationPrices,
  activationPricingError,
  capabilities: initialCapabilities,
}: {
  category: CategoryDetail;
  countries: Country[];
  countryOverrides: CountryOverride[];
  activationPrices: ActivationPrice[];
  activationPricingError: string | null;
  capabilities: Capability[];
}) {
  const router = useRouter();
  const [category, setCategory] = useState(initialCategory);
  const [overrides, setOverrides] = useState<Record<string, boolean>>(() => {
    const map: Record<string, boolean> = {};
    for (const row of countryOverrides) {
      map[row.country_code] = row.is_enabled;
    }
    return map;
  });
  const [capabilities, setCapabilities] = useState(initialCapabilities);
  const [activationPrices, setActivationPrices] = useState(initialActivationPrices);
  const [priceDrafts, setPriceDrafts] = useState<Record<string, string>>({});
  const [priceEnabledDrafts, setPriceEnabledDrafts] = useState<Record<string, boolean>>({});
  const [loadingKey, setLoadingKey] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [activeTab, setActiveTab] = useState<"settings" | "countries" | "capabilities" | "pricing">("settings");

  async function saveCategory(key: string, body: Record<string, unknown>) {
    setLoadingKey(key);
    setError(null);
    try {
      const response = await fetch(`/api/admin/settings/categories/${category.slug}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update category settings.");
      return true;
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not update category settings.");
      return false;
    } finally {
      setLoadingKey(null);
    }
  }

  async function updateTier(verificationTier: string) {
    if (!(await saveCategory("tier", { verification_tier: verificationTier }))) return;
    setCategory((prev) => ({ ...prev, verification_tier: verificationTier }));
    router.refresh();
  }

  async function toggleGlobalActive() {
    const next = !category.is_active;
    if (!(await saveCategory("active", { is_active: next }))) return;
    setCategory((prev) => ({ ...prev, is_active: next }));
    router.refresh();
  }

  async function togglePlan(plan: string) {
    const nextPlans = category.allowed_plans.includes(plan)
      ? category.allowed_plans.filter((p) => p !== plan)
      : [...category.allowed_plans, plan];
    if (!(await saveCategory(`plan:${plan}`, { allowed_plans: nextPlans }))) return;
    setCategory((prev) => ({ ...prev, allowed_plans: nextPlans }));
    router.refresh();
  }

  async function setCountryAvailability(countryCode: string, mode: string) {
    const isEnabled = mode === "inherit" ? null : mode === "enabled";
    if (!(await saveCategory(`country:${countryCode}`, { country_code: countryCode, is_enabled: isEnabled }))) {
      return;
    }
    setOverrides((prev) => {
      const next = { ...prev };
      if (isEnabled === null) {
        delete next[countryCode];
      } else {
        next[countryCode] = isEnabled;
      }
      return next;
    });
    router.refresh();
  }

  async function saveActivationPrice(countryCode: string) {
    const saved = activationPrices.find((price) => price.country_code === countryCode);
    const amount = Number(priceDrafts[countryCode] ?? saved?.activation_price_minor_units ?? 0);
    const enabled = priceEnabledDrafts[countryCode] ?? saved?.enabled ?? false;
    if (!Number.isSafeInteger(amount) || amount < 0 || amount > 9_999_999_999_999) {
      setError("Enter a non-negative whole-number activation price.");
      return;
    }
    if (enabled && amount <= 0) {
      setError("Set a price greater than zero before enabling category purchases.");
      return;
    }

    setLoadingKey(`price:${countryCode}`);
    setError(null);
    try {
      const response = await fetch(`/api/admin/settings/categories/${category.slug}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          activation_price_country_code: countryCode,
          activation_price_minor_units: amount,
          activation_price_enabled: enabled,
        }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not save category activation price.");

      const updated = result.data as ActivationPrice;
      setActivationPrices((current) => [
        ...current.filter((price) => price.country_code !== countryCode),
        updated,
      ]);
      setPriceDrafts((current) => {
        const next = { ...current };
        delete next[countryCode];
        return next;
      });
      setPriceEnabledDrafts((current) => {
        const next = { ...current };
        delete next[countryCode];
        return next;
      });
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not save category activation price.");
    } finally {
      setLoadingKey(null);
    }
  }

  async function updateCapability(
    capSlug: string,
    body: { verification_policy?: string; is_active?: boolean }
  ) {
    setLoadingKey(`cap:${capSlug}`);
    setError(null);
    try {
      const response = await fetch(`/api/admin/settings/capabilities/${capSlug}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update capability.");
      setCapabilities((prev) =>
        prev.map((cap) =>
          cap.slug === capSlug
            ? {
                ...cap,
                ...(body.verification_policy !== undefined
                  ? { verification_policy: body.verification_policy }
                  : {}),
                ...(body.is_active !== undefined ? { is_active: body.is_active } : {}),
              }
            : cap
        )
      );
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not update capability.");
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

      <div role="tablist" aria-label={`${category.name} configuration sections`} className="flex gap-1 overflow-x-auto rounded-lg border border-paper-300 bg-white p-1">
        {([
          ["settings", "Global settings"],
          ["countries", "Availability by country"],
          ["pricing", "Activation pricing"],
          ["capabilities", `Services & capabilities (${capabilities.length})`],
        ] as const).map(([tab, label]) => (
          <button
            key={tab}
            type="button"
            role="tab"
            aria-selected={activeTab === tab}
            onClick={() => setActiveTab(tab)}
            className={`shrink-0 rounded-md px-3 py-2 text-xs font-medium transition-colors ${activeTab === tab ? "bg-[#f2f1ec] text-[#14181f] dark:bg-[#f2f1ec] dark:text-[#14181f]" : "text-ink-600 hover:bg-paper-100"}`}
          >
            {label}
          </button>
        ))}
      </div>

      {/* Global Settings */}
      {activeTab === "settings" ? <Card>
        <CardHeader>
          <CardTitle className="text-sm">Global category settings</CardTitle>
        </CardHeader>
        <CardContent className="grid gap-6 p-5 md:grid-cols-3">
          <div className="space-y-2">
            <p className="text-xs font-medium text-ink-500">Global status</p>
            <div className="flex items-center gap-3">
              <Badge variant={category.is_active ? "confirm" : "neutral"}>
                {category.is_active ? "On globally" : "Off globally"}
              </Badge>
              <Button
                size="sm"
                variant={category.is_active ? "outline" : "confirm"}
                disabled={loadingKey !== null}
                onClick={toggleGlobalActive}
              >
                {loadingKey === "active"
                  ? "Saving…"
                  : category.is_active
                    ? "Turn off globally"
                    : "Turn on globally"}
              </Button>
            </div>
          </div>

          <div className="space-y-2">
            <label htmlFor="category-tier-select" className="block text-xs font-medium text-ink-500">
              Verification tier
            </label>
            <select
              id="category-tier-select"
              value={category.verification_tier}
              disabled={loadingKey !== null}
              onChange={(event) => updateTier(event.target.value)}
              className="rounded border border-paper-300 bg-white px-2.5 py-1.5 text-xs text-ink-900"
            >
              <option value="A">Tier A (Open / Standard)</option>
              <option value="B">Tier B (Optional / Role Proof)</option>
              <option value="C">Tier C (Strict Verification)</option>
            </select>
          </div>

          <div className="space-y-2">
            <p className="text-xs font-medium text-ink-500">Allowed subscription plans</p>
            <div className="flex flex-wrap gap-3">
              {PLANS.map((plan) => (
                <label key={plan} className="flex items-center gap-1.5 text-xs capitalize text-ink-800">
                  <input
                    type="checkbox"
                    checked={category.allowed_plans.includes(plan)}
                    disabled={loadingKey !== null}
                    onChange={() => togglePlan(plan)}
                    className="accent-ink-800"
                  />
                  {`${SUBSCRIPTION_PLAN_LABELS[plan]} plan`}
                </label>
              ))}
            </div>
          </div>
        </CardContent>
      </Card> : null}

      {/* Per-Country Availability */}
      {activeTab === "countries" ? <Card>
        <CardHeader>
          <CardTitle className="text-sm">Availability by country</CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Country / Market</TableHead>
                <TableHead>Market Status</TableHead>
                <TableHead>Category Availability</TableHead>
                <TableHead>Effective Status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {countries.map((country) => {
                const override = overrides[country.code];
                const enabled = country.is_active && category.is_active && override !== false;
                const statusLabel = !country.is_active
                  ? "Market not launched"
                  : !category.is_active
                    ? "Disabled globally"
                    : override === false
                      ? "Off in this country"
                      : "Available";

                return (
                  <TableRow key={country.code}>
                    <TableCell className="font-medium text-ink-900">
                      {country.name} <span className="font-mono text-xs text-ink-500">({country.code})</span>
                    </TableCell>
                    <TableCell>
                      <Badge variant={country.is_active ? "confirm" : "neutral"}>
                        {country.is_active ? "Launched" : "Not launched"}
                      </Badge>
                    </TableCell>
                    <TableCell>
                      <select
                        aria-label={`${country.name} availability for ${category.name}`}
                        value={override === undefined ? "inherit" : override ? "enabled" : "disabled"}
                        disabled={loadingKey !== null}
                        onChange={(event) => setCountryAvailability(country.code, event.target.value)}
                        className="rounded border border-paper-300 bg-white px-2 py-1 text-xs text-ink-900"
                      >
                        <option value="inherit">Use global setting</option>
                        <option value="enabled">On in {country.code}</option>
                        <option value="disabled">Off in {country.code}</option>
                      </select>
                    </TableCell>
                    <TableCell>
                      <Badge variant={enabled ? "confirm" : "neutral"}>{statusLabel}</Badge>
                    </TableCell>
                  </TableRow>
                );
              })}
            </TableBody>
          </Table>
        </CardContent>
      </Card> : null}

      {activeTab === "pricing" ? <Card>
        <CardHeader>
          <CardTitle className="text-sm">One-time activation price by country</CardTitle>
          <p className="text-xs text-ink-500">
            Set this category’s own price in each market. These values do not change other categories in the same tier.
          </p>
        </CardHeader>
        {activationPricingError && (
          <CardContent className="border-t border-clay-alert/30 bg-clay-alert/5 p-4">
            <p role="alert" className="text-xs text-clay-alert">
              Category pricing is not available yet. Apply the per-category activation pricing SQL patch in Supabase, then reload this page. ({activationPricingError})
            </p>
          </CardContent>
        )}
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Country / Market</TableHead>
                <TableHead>Activation price</TableHead>
                <TableHead>Purchases</TableHead>
                <TableHead>Updated</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              {countries.map((country) => {
                const saved = activationPrices.find((price) => price.country_code === country.code);
                const amount = priceDrafts[country.code] ?? String(saved?.activation_price_minor_units ?? 0);
                const enabled = priceEnabledDrafts[country.code] ?? saved?.enabled ?? false;
                const saving = loadingKey === `price:${country.code}`;
                const isDirty =
                  amount !== String(saved?.activation_price_minor_units ?? 0) ||
                  enabled !== (saved?.enabled ?? false);

                return (
                  <TableRow key={country.code}>
                    <TableCell className="font-medium text-ink-900">
                      {country.name} <span className="font-mono text-xs text-ink-500">({country.code})</span>
                      <p className="text-[10px] text-ink-500">{country.currency_code}</p>
                    </TableCell>
                    <TableCell>
                      <div className="flex max-w-sm items-center gap-2">
                        <input
                          aria-label={`${category.name} activation price in ${country.name}`}
                          type="number"
                          min="0"
                          max="9999999999999"
                          step="1"
                          value={amount}
                          onChange={(event) =>
                            setPriceDrafts((current) => ({
                              ...current,
                              [country.code]: event.target.value,
                            }))
                          }
                          className="h-8 w-full rounded-md border border-paper-300 bg-white px-2 text-xs text-ink-900"
                        />
                        <span className="shrink-0 text-[10px] text-ink-500">minor units</span>
                      </div>
                    </TableCell>
                    <TableCell>
                      <label className="flex items-center gap-2 text-xs text-ink-700">
                        <input
                          type="checkbox"
                          checked={enabled}
                          disabled={loadingKey !== null}
                          onChange={(event) =>
                            setPriceEnabledDrafts((current) => ({
                              ...current,
                              [country.code]: event.target.checked,
                            }))
                          }
                          className="accent-ink-800"
                        />
                        {enabled ? "Enabled" : "Disabled"}
                      </label>
                    </TableCell>
                    <TableCell className="text-xs text-ink-500">
                      {saved?.updated_at ? new Date(saved.updated_at).toLocaleDateString() : "Not configured"}
                    </TableCell>
                    <TableCell className="text-right">
                      <Button
                        size="sm"
                        disabled={!isDirty || loadingKey !== null || Boolean(activationPricingError)}
                        onClick={() => void saveActivationPrice(country.code)}
                      >
                        {saving ? "Saving…" : "Save"}
                      </Button>
                    </TableCell>
                  </TableRow>
                );
              })}
            </TableBody>
          </Table>
        </CardContent>
      </Card> : null}

      {/* Capabilities inside this Category */}
      {activeTab === "capabilities" ? <Card>
        <CardHeader>
          <CardTitle className="text-sm">
            Services &amp; capabilities in {category.name} ({capabilities.length})
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Capability</TableHead>
                <TableHead>Verification Policy</TableHead>
                <TableHead>Status</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              {!capabilities.length ? (
                <TableRow>
                  <TableCell colSpan={4} className="py-6 text-center text-xs text-ink-500">
                    No capabilities configured under this category.
                  </TableCell>
                </TableRow>
              ) : (
                capabilities.map((cap) => (
                  <TableRow key={cap.slug}>
                    <TableCell>
                      <p className="font-medium text-ink-900">{cap.name}</p>
                      <p className="font-mono text-[10px] text-ink-500">{cap.slug}</p>
                    </TableCell>
                    <TableCell>
                      <select
                        aria-label={`Verification policy for ${cap.name}`}
                        value={cap.verification_policy ?? "optional_proof"}
                        disabled={loadingKey !== null}
                        onChange={(event) =>
                          updateCapability(cap.slug, { verification_policy: event.target.value })
                        }
                        className="rounded border border-paper-300 bg-white px-2 py-1 text-xs text-ink-900"
                      >
                        <option value="open">Open</option>
                        <option value="optional_proof">Optional proof</option>
                        <option value="required_proof">Required proof</option>
                      </select>
                    </TableCell>
                    <TableCell>
                      <Badge variant={cap.is_active ? "confirm" : "neutral"}>
                        {cap.is_active ? "Active" : "Disabled"}
                      </Badge>
                    </TableCell>
                    <TableCell className="text-right">
                      <Button
                        size="sm"
                        variant={cap.is_active ? "outline" : "confirm"}
                        disabled={loadingKey !== null}
                        onClick={() => updateCapability(cap.slug, { is_active: !cap.is_active })}
                      >
                        {loadingKey === `cap:${cap.slug}`
                          ? "Saving…"
                          : cap.is_active
                            ? "Disable"
                            : "Enable"}
                      </Button>
                    </TableCell>
                  </TableRow>
                ))
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card> : null}
    </div>
  );
}
