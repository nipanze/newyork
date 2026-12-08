"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";

type Category = {
  slug: string;
  name: string;
  icon: string;
  sort_order: number;
  verification_tier: string;
  is_active: boolean;
  allowed_plans: string[];
};

const PLANS = ["free", "lender", "pro"] as const;

type Country = {
  code: string;
  name: string;
  is_active: boolean;
};

type CountryOverride = {
  category_slug: string;
  country_code: string;
  is_enabled: boolean;
};

export function CategoryMarketControl({
  categories,
  countries,
  countryOverrides,
}: {
  categories: Category[];
  countries: Country[];
  countryOverrides: CountryOverride[];
}) {
  const router = useRouter();
  const [categoryRows, setCategoryRows] = useState(categories);
  const [overrides, setOverrides] = useState(() => {
    const values: Record<string, boolean> = {};
    for (const override of countryOverrides) {
      values[`${override.country_code}:${override.category_slug}`] = override.is_enabled;
    }
    return values;
  });
  const [selectedCountry, setSelectedCountry] = useState(
    countries.find((country) => country.is_active)?.code ?? countries[0]?.code ?? ""
  );
  const [loadingKey, setLoadingKey] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function save(slug: string, key: string, body: Record<string, unknown>) {
    setLoadingKey(key);
    setError(null);
    try {
      const response = await fetch(`/api/admin/settings/categories/${slug}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update category settings.");
      return true;
    } catch (saveError) {
      setError(saveError instanceof Error ? saveError.message : "Could not update category settings.");
      return false;
    } finally {
      setLoadingKey(null);
    }
  }

  async function updateTier(slug: string, verificationTier: string) {
    if (!(await save(slug, `tier:${slug}`, { verification_tier: verificationTier }))) return;
    setCategoryRows((rows) =>
      rows.map((category) =>
        category.slug === slug ? { ...category, verification_tier: verificationTier } : category
      )
    );
    router.refresh();
  }

  async function toggleCategory(category: Category) {
    const isActive = !category.is_active;
    if (!(await save(category.slug, `active:${category.slug}`, { is_active: isActive }))) return;
    setCategoryRows((rows) =>
      rows.map((row) => (row.slug === category.slug ? { ...row, is_active: isActive } : row))
    );
    router.refresh();
  }

  async function togglePlan(category: Category, plan: (typeof PLANS)[number]) {
    const allowedPlans = category.allowed_plans.includes(plan)
      ? category.allowed_plans.filter((currentPlan) => currentPlan !== plan)
      : [...category.allowed_plans, plan];
    if (
      !(await save(category.slug, `plans:${category.slug}`, {
        allowed_plans: allowedPlans,
      }))
    ) {
      return;
    }
    setCategoryRows((rows) =>
      rows.map((row) =>
        row.slug === category.slug ? { ...row, allowed_plans: allowedPlans } : row
      )
    );
    router.refresh();
  }

  async function setCountryOverride(categorySlug: string, value: string) {
    const isEnabled = value === "inherit" ? null : value === "enabled";
    if (
      !(await save(categorySlug, `country:${categorySlug}`, {
        country_code: selectedCountry,
        is_enabled: isEnabled,
      }))
    ) {
      return;
    }

    const key = `${selectedCountry}:${categorySlug}`;
    setOverrides((current) => {
      const next = { ...current };
      if (isEnabled === null) delete next[key];
      else next[key] = isEnabled;
      return next;
    });
    router.refresh();
  }

  const activeCountry = countries.find((country) => country.code === selectedCountry);

  return (
    <div className="space-y-6">
      {error ? (
        <p role="alert" className="rounded-md border border-clay-alert/30 bg-clay-alert/5 p-3 text-sm text-clay-alert">
          {error}
        </p>
      ) : null}

      <section className="space-y-3">
        <div>
          <h2 className="text-sm font-semibold text-ink-900">Category tier and global availability</h2>
          <p className="mt-1 text-xs text-ink-500">
            Tier A requires phone verification. Tiers B and C require phone and approved identity
            verification. Availability controls apply to both user postings and provider services.
            Turning a category off globally hides it in both systems. Plan access applies to all
            three plans by default.
          </p>
        </div>
        <div className="rounded-md border border-paper-300 bg-white">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Category</TableHead>
                <TableHead>Tier</TableHead>
                <TableHead>Plan access</TableHead>
                <TableHead>Global status</TableHead>
                <TableHead />
              </TableRow>
            </TableHeader>
            <TableBody>
              {categoryRows.map((category) => (
                <TableRow key={category.slug}>
                  <TableCell>
                    <p className="font-medium text-ink-900">
                      {category.icon} {category.name}
                    </p>
                    <p className="font-mono text-[10px] text-ink-500">{category.slug}</p>
                  </TableCell>
                  <TableCell>
                    <select
                      aria-label={`Tier for ${category.name}`}
                      value={category.verification_tier}
                      disabled={loadingKey !== null}
                      onChange={(event) => updateTier(category.slug, event.target.value)}
                      className="rounded border border-paper-300 bg-white px-2 py-1 text-xs text-ink-900"
                    >
                      <option value="A">Tier A</option>
                      <option value="B">Tier B</option>
                      <option value="C">Tier C</option>
                    </select>
                  </TableCell>
                  <TableCell>
                    <div className="flex flex-col gap-1">
                      {PLANS.map((plan) => (
                        <label key={plan} className="flex items-center gap-1.5 text-xs capitalize text-ink-700">
                          <input
                            type="checkbox"
                            aria-label={`${plan} plan access for ${category.name}`}
                            checked={category.allowed_plans.includes(plan)}
                            disabled={loadingKey !== null}
                            onChange={() => togglePlan(category, plan)}
                            className="accent-ink-800"
                          />
                          {plan}
                        </label>
                      ))}
                    </div>
                  </TableCell>
                  <TableCell>
                    <Badge variant={category.is_active ? "confirm" : "neutral"}>
                      {category.is_active ? "On" : "Off"}
                    </Badge>
                  </TableCell>
                  <TableCell className="text-right">
                    <Button
                      size="sm"
                      variant={category.is_active ? "outline" : "confirm"}
                      disabled={loadingKey !== null}
                      onClick={() => toggleCategory(category)}
                    >
                      {loadingKey === `active:${category.slug}`
                        ? "Saving…"
                        : category.is_active
                          ? "Turn off globally"
                          : "Turn on globally"}
                    </Button>
                  </TableCell>
                </TableRow>
              ))}
              {!categoryRows.length ? (
                <TableRow>
                  <TableCell colSpan={5} className="py-6 text-center text-xs text-ink-500">
                    No categories found.
                  </TableCell>
                </TableRow>
              ) : null}
            </TableBody>
          </Table>
        </div>
      </section>

      <section className="space-y-3">
        <div className="flex flex-wrap items-end justify-between gap-3">
          <div>
            <h2 className="text-sm font-semibold text-ink-900">Per-country category availability</h2>
            <p className="mt-1 text-xs text-ink-500">
              Choose whether each category is available for postings and provider services in this
              market, or inherit its global status.
            </p>
          </div>
          <label className="space-y-1">
            <span className="block text-[10px] font-medium uppercase tracking-wide text-ink-500">
              Market
            </span>
            <select
              value={selectedCountry}
              onChange={(event) => setSelectedCountry(event.target.value)}
              className="rounded border border-paper-300 bg-white px-2 py-1.5 text-xs text-ink-900"
            >
              {countries.map((country) => (
                <option key={country.code} value={country.code}>
                  {country.name} ({country.code}){country.is_active ? "" : " — not launched"}
                </option>
              ))}
            </select>
          </label>
        </div>
        <p className="text-xs text-ink-500">
          {activeCountry?.is_active
            ? "Market is launched. Only globally active categories can be shown."
            : "Market is not launched; categories remain hidden until the market is activated."}
        </p>
        <div className="rounded-md border border-paper-300 bg-white">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Category</TableHead>
                <TableHead>Availability in {activeCountry?.name ?? selectedCountry}</TableHead>
                <TableHead>Effective status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {categoryRows.map((category) => {
                const key = `${selectedCountry}:${category.slug}`;
                const override = overrides[key];
                const enabled = activeCountry?.is_active && category.is_active && override !== false;
                const status = !activeCountry?.is_active
                  ? "Market not launched"
                  : !category.is_active
                    ? "Disabled globally"
                    : override === false
                      ? "Off in this market"
                      : "Available";

                return (
                  <TableRow key={category.slug}>
                    <TableCell className="font-medium text-ink-900">{category.icon} {category.name}</TableCell>
                    <TableCell>
                      <select
                        aria-label={`${activeCountry?.name ?? selectedCountry} availability for ${category.name}`}
                        value={override === undefined ? "inherit" : override ? "enabled" : "disabled"}
                        disabled={!selectedCountry || loadingKey !== null}
                        onChange={(event) => setCountryOverride(category.slug, event.target.value)}
                        className="rounded border border-paper-300 bg-white px-2 py-1 text-xs text-ink-900"
                      >
                        <option value="inherit">Use global setting</option>
                        <option value="enabled">On in this market</option>
                        <option value="disabled">Off in this market</option>
                      </select>
                    </TableCell>
                    <TableCell>
                      <Badge variant={enabled ? "confirm" : "neutral"}>{status}</Badge>
                    </TableCell>
                  </TableRow>
                );
              })}
            </TableBody>
          </Table>
        </div>
      </section>
    </div>
  );
}
