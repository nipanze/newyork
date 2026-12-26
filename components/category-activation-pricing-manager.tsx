"use client";

import { Fragment, useCallback, useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";

type Tier = {
  id: string;
  tier_code: "A" | "B" | "C";
  name: string;
  description: string;
  active: boolean;
};
type Category = {
  slug: string;
  name: string;
  icon: string;
  sort_order: number;
  verification_tier: "A" | "B" | "C";
  is_active: boolean;
};
type Country = { code: string; name: string; currency_code: string; is_active: boolean };
type TierPrice = {
  id: string;
  tier_code: "A" | "B" | "C" | null;
  country_code: string;
  currency_code: string;
  currency_symbol: string;
  activation_amount_minor_units: number;
  active: boolean;
};
type CategoryOverride = {
  id: string;
  category_slug: string;
  country_code: string;
  activation_amount_minor_units: number;
  active: boolean;
};
type PricingSettings = {
  tiers: Tier[];
  categories: Category[];
  countries: Country[];
  prices: TierPrice[];
  overrides: CategoryOverride[];
};

const tierCodes = ["A", "B", "C"] as const;
const tierLabels: Record<(typeof tierCodes)[number], string> = {
  A: "General Services",
  B: "Professional Services",
  C: "Specialised & Financial Services",
};

function exponent(currencyCode: string) {
  return ["UGX", "RWF"].includes(currencyCode.toUpperCase()) ? 0 : 2;
}

function displayAmount(amountMinorUnits: number, currencyCode: string) {
  return (amountMinorUnits / 10 ** exponent(currencyCode)).toLocaleString("en", {
    maximumFractionDigits: 0,
  });
}

export function CategoryActivationPricingManager() {
  const [settings, setSettings] = useState<PricingSettings | null>(null);
  const [countryCode, setCountryCode] = useState("");
  const [amountDrafts, setAmountDrafts] = useState<Record<string, string>>({});
  const [activeDrafts, setActiveDrafts] = useState<Record<string, boolean>>({});
  const [loading, setLoading] = useState(true);
  const [loadingError, setLoadingError] = useState<string | null>(null);
  const [savingKey, setSavingKey] = useState<string | null>(null);
  const [message, setMessage] = useState<{ key: string; text: string; error: boolean } | null>(null);

  const loadSettings = useCallback(async () => {
    setLoading(true);
    setLoadingError(null);
    try {
      const response = await fetch("/api/admin/category-activation-pricing");
      const body = await response.json();
      if (!response.ok) {
        throw new Error(body.error ?? "Could not load category activation pricing.");
      }
      const next = body as PricingSettings;
      setSettings(next);
      setCountryCode((current) =>
        next.countries.some((country) => country.code === current)
          ? current
          : next.countries[0]?.code ?? ""
      );
      setAmountDrafts({});
      setActiveDrafts({});
    } catch (error) {
      setLoadingError(
        error instanceof Error ? error.message : "Could not load category activation pricing."
      );
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadSettings();
  }, [loadSettings]);

  const selectedCountry = settings?.countries.find((country) => country.code === countryCode);
  const pricesByTier = useMemo(
    () =>
      new Map(
        (settings?.prices ?? [])
          .filter((price) => price.country_code === countryCode && price.tier_code)
          .map((price) => [price.tier_code!, price])
      ),
    [countryCode, settings]
  );
  const overridesByCategory = useMemo(
    () =>
      new Map(
        (settings?.overrides ?? [])
          .filter((override) => override.country_code === countryCode)
          .map((override) => [override.category_slug, override])
      ),
    [countryCode, settings]
  );

  function currentAmount(key: string, amountMinorUnits: number) {
    const country = selectedCountry;
    if (!country) return "";
    return amountDrafts[key] ?? displayAmount(amountMinorUnits, country.currency_code);
  }

  function currentActive(key: string, active: boolean) {
    return activeDrafts[key] ?? active;
  }

  async function save(body: Record<string, unknown>, key: string, successText: string) {
    setSavingKey(key);
    setMessage(null);
    try {
      const response = await fetch("/api/admin/category-activation-pricing", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not save activation pricing.");
      setMessage({ key, text: successText, error: false });
      await loadSettings();
    } catch (error) {
      setMessage({
        key,
        text: error instanceof Error ? error.message : "Could not save activation pricing.",
        error: true,
      });
    } finally {
      setSavingKey(null);
    }
  }

  function saveTierPrice(tierCode: "A" | "B" | "C") {
    if (!selectedCountry) return;
    const saved = pricesByTier.get(tierCode);
    const key = `tier:${tierCode}:${countryCode}`;
    const amount = Number(currentAmount(key, saved?.activation_amount_minor_units ?? 0).replaceAll(",", ""));
    const active = currentActive(key, saved?.active ?? false);
    if (!Number.isSafeInteger(amount) || amount < 0) {
      setMessage({ key, text: "Enter a non-negative whole-number price.", error: true });
      return;
    }
    if (active && amount === 0) {
      setMessage({ key, text: "Set a positive price before enabling this market.", error: true });
      return;
    }
    void save(
      { action: "tier_price", tier_code: tierCode, country_code: countryCode, amount, active },
      key,
      `Tier ${tierCode} price saved.`
    );
  }

  function saveTierStatus(tierCode: "A" | "B" | "C", active: boolean) {
    const key = `tier-status:${tierCode}`;
    void save(
      { action: "tier_status", tier_code: tierCode, active },
      key,
      `Tier ${tierCode} ${active ? "enabled" : "disabled"} globally.`
    );
  }

  function saveCategoryOverride(category: Category) {
    if (!selectedCountry) return;
    const key = `override:${category.slug}:${countryCode}`;
    const rawAmount = currentAmount(
      key,
      overridesByCategory.get(category.slug)?.activation_amount_minor_units ?? 0
    ).replaceAll(",", "").trim();
    if (!rawAmount) {
      setMessage({ key, text: "Enter a whole-number override price.", error: true });
      return;
    }
    const amount = Number(rawAmount);
    if (!Number.isSafeInteger(amount) || amount <= 0) {
      setMessage({ key, text: "An override price must be a positive whole number.", error: true });
      return;
    }
    void save(
      {
        action: "category_override",
        category_slug: category.slug,
        country_code: countryCode,
        amount,
        active: true,
      },
      key,
      `${category.name} override saved.`
    );
  }

  function removeCategoryOverride(category: Category) {
    const key = `override:${category.slug}:${countryCode}`;
    void save(
      { action: "remove_override", category_slug: category.slug, country_code: countryCode },
      key,
      `${category.name} now uses its Tier ${category.verification_tier} price.`
    );
  }

  function updateTier(category: Category, tierCode: "A" | "B" | "C") {
    if (tierCode === category.verification_tier) return;
    const key = `category:${category.slug}`;
    void save(
      { action: "tier_assignment", category_slug: category.slug, tier_code: tierCode },
      key,
      `${category.name} assigned to Tier ${tierCode}.`
    );
  }

  const orderedCategories = useMemo(
    () =>
      [...(settings?.categories ?? [])].sort((first, second) => {
        const tierDifference = tierCodes.indexOf(first.verification_tier) - tierCodes.indexOf(second.verification_tier);
        return tierDifference || first.sort_order - second.sort_order || first.name.localeCompare(second.name);
      }),
    [settings]
  );

  return (
    <div className="space-y-5">
      <Card>
        <CardHeader className="gap-3 sm:flex-row sm:items-center sm:justify-between">
          <div>
            <CardTitle className="text-lg">Category activation pricing</CardTitle>
            <CardDescription className="mt-1">
              Configure the three category tiers by market. Category prices inherit their tier price unless an override is set.
            </CardDescription>
          </div>
          {settings?.countries.length ? (
            <label className="flex items-center gap-2 text-xs text-ink-600">
              Market
              <select
                aria-label="Activation pricing market"
                value={countryCode}
                onChange={(event) => setCountryCode(event.target.value)}
                className="h-9 rounded-md border border-paper-300 bg-white px-2 text-xs text-ink-900"
              >
                {settings.countries.map((country) => (
                  <option key={country.code} value={country.code}>
                    {country.name} · {country.currency_code} · {country.is_active ? "Live" : "Inactive"}
                  </option>
                ))}
              </select>
              <Link href="/countries" className="text-ink-800 underline hover:text-ink-900">
                Manage markets
              </Link>
            </label>
          ) : null}
        </CardHeader>
        <CardContent className="border-t border-paper-200 p-4 text-xs text-ink-600">
          Enter prices in whole major currency units. These launch prices are configured per market and are not exchange-rate conversions.
          Country login and app availability is managed in{" "}
          <Link href="/countries" className="font-medium text-ink-800 underline hover:text-ink-900">
            Markets
          </Link>
          .
        </CardContent>
      </Card>

      {loading && (
        <Card><CardContent className="p-5 text-sm text-ink-500">Loading activation pricing…</CardContent></Card>
      )}
      {loadingError && (
        <Card className="border-clay-alert/40">
          <CardContent className="space-y-3 p-5">
            <p role="alert" className="text-sm text-clay-alert">{loadingError}</p>
            <Button size="sm" variant="outline" onClick={() => void loadSettings()}>Retry</Button>
          </CardContent>
        </Card>
      )}
      {message && message.key === "global" ? (
        <p
          role={message.error ? "alert" : "status"}
          className={`rounded-md border p-3 text-sm ${message.error ? "border-clay-alert/30 bg-clay-alert/5 text-clay-alert" : "border-teal-confirm/30 bg-teal-confirm/5 text-teal-confirm"}`}
        >
          {message.text}
        </p>
      ) : null}

      {!loading && !loadingError && settings && selectedCountry && (
        <>
          <Card>
            <CardHeader>
              <CardTitle className="text-sm">Tier prices · {selectedCountry.name}</CardTitle>
              <CardDescription>
                {selectedCountry.currency_code} prices are stored in exact currency subunits for checkout.
              </CardDescription>
            </CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Tier</TableHead>
                    <TableHead>Activation amount ({selectedCountry.currency_code})</TableHead>
                    <TableHead>Market pricing</TableHead>
                    <TableHead>Global tier</TableHead>
                    <TableHead />
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {tierCodes.map((tierCode) => {
                    const row = pricesByTier.get(tierCode);
                    const tier = settings.tiers.find((item) => item.tier_code === tierCode);
                    const key = `tier:${tierCode}:${countryCode}`;
                    const amount = currentAmount(key, row?.activation_amount_minor_units ?? 0);
                    const active = currentActive(key, row?.active ?? false);
                    const tierActive = currentActive(
                      `tier-status:${tierCode}`,
                      tier?.active ?? false
                    );
                    const dirty =
                      amount.replaceAll(",", "") !==
                        displayAmount(row?.activation_amount_minor_units ?? 0, selectedCountry.currency_code).replaceAll(",", "") ||
                      active !== (row?.active ?? false);
                    const tierStatusDirty = tierActive !== (tier?.active ?? false);
                    return (
                      <TableRow key={tierCode}>
                        <TableCell>
                          <p className="font-medium text-ink-900">Tier {tierCode} · {tier?.name ?? tierLabels[tierCode]}</p>
                          <p className="text-[10px] text-ink-500">{tier?.description}</p>
                        </TableCell>
                        <TableCell>
                          <Input
                            type="number"
                            min="0"
                            step="1"
                            value={amount}
                            aria-label={`Tier ${tierCode} price in ${selectedCountry.name}`}
                            onChange={(event) => setAmountDrafts((current) => ({ ...current, [key]: event.target.value }))}
                            className="h-8 max-w-48 text-xs tabular-nums"
                          />
                        </TableCell>
                        <TableCell>
                          <label className="flex items-center gap-2 text-xs text-ink-700">
                            <input
                              type="checkbox"
                              checked={active}
                              onChange={(event) => setActiveDrafts((current) => ({ ...current, [key]: event.target.checked }))}
                              className="accent-ink-900"
                            />
                            {active ? "Enabled" : "Disabled"}
                          </label>
                        </TableCell>
                        <TableCell>
                          <label className="flex items-center gap-2 text-xs text-ink-700">
                            <input
                              type="checkbox"
                              checked={tierActive}
                              onChange={(event) =>
                                setActiveDrafts((current) => ({
                                  ...current,
                                  [`tier-status:${tierCode}`]: event.target.checked,
                                }))
                              }
                              className="accent-ink-900"
                            />
                            {tierActive ? "Tier enabled" : "Tier disabled"}
                          </label>
                        </TableCell>
                        <TableCell className="text-right">
                          <div className="flex flex-col items-end gap-1">
                            <Button
                              size="sm"
                              disabled={!dirty || savingKey !== null}
                              onClick={() => saveTierPrice(tierCode)}
                            >
                              {savingKey === key ? "Saving…" : "Save price"}
                            </Button>
                            <Button
                              size="sm"
                              variant="outline"
                              disabled={!tierStatusDirty || savingKey !== null}
                              onClick={() => saveTierStatus(tierCode, tierActive)}
                            >
                              {savingKey === `tier-status:${tierCode}` ? "Saving…" : "Save tier status"}
                            </Button>
                          </div>
                          {message?.key === key ? (
                            <p role={message.error ? "alert" : "status"} className={`mt-1 text-[10px] ${message.error ? "text-clay-alert" : "text-teal-confirm"}`}>
                              {message.text}
                            </p>
                          ) : null}
                          {message?.key === `tier-status:${tierCode}` ? (
                            <p role={message.error ? "alert" : "status"} className={`mt-1 text-[10px] ${message.error ? "text-clay-alert" : "text-teal-confirm"}`}>
                              {message.text}
                            </p>
                          ) : null}
                        </TableCell>
                      </TableRow>
                    );
                  })}
                </TableBody>
              </Table>
            </CardContent>
          </Card>

          <Card>
            <CardHeader>
              <CardTitle className="text-sm">Marketplace categories and effective prices</CardTitle>
              <CardDescription>
                Preview shows the selected tier price or the category-specific override for {selectedCountry.name}. Remove an override to return to tier pricing.
              </CardDescription>
            </CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Category</TableHead>
                    <TableHead>Assigned tier</TableHead>
                    <TableHead>Category override ({selectedCountry.currency_code})</TableHead>
                    <TableHead>Effective price preview</TableHead>
                    <TableHead />
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {tierCodes.map((tierCode) => (
                    <Fragment key={`tier-section-${tierCode}`}>
                      <TableRow key={`tier-${tierCode}`} className="bg-paper-100">
                        <TableCell colSpan={5} className="py-2 font-semibold text-ink-900">
                          Tier {tierCode} · {settings.tiers.find((item) => item.tier_code === tierCode)?.name ?? tierLabels[tierCode]}
                        </TableCell>
                      </TableRow>
                      {orderedCategories.filter((category) => category.verification_tier === tierCode).map((category) => {
                        const override = overridesByCategory.get(category.slug);
                        const tierPrice = pricesByTier.get(category.verification_tier);
                        const key = `override:${category.slug}:${countryCode}`;
                        const draft = amountDrafts[key];
                        const savedOverrideAmount = override
                          ? displayAmount(override.activation_amount_minor_units, selectedCountry.currency_code)
                          : "";
                        const overrideAmount = draft ?? savedOverrideAmount;
                        const tierAmount = currentAmount(
                          `tier:${category.verification_tier}:${countryCode}`,
                          tierPrice?.activation_amount_minor_units ?? 0
                        );
                        const previewAmount = overrideAmount.trim()
                          ? overrideAmount
                          : tierAmount;
                        const hasEffectivePrice =
                          category.is_active &&
                          currentActive(
                            `tier-status:${category.verification_tier}`,
                            settings.tiers.find((tier) => tier.tier_code === category.verification_tier)?.active ?? false
                          ) &&
                          currentActive(`tier:${category.verification_tier}:${countryCode}`, tierPrice?.active ?? false) &&
                          Number(previewAmount.replaceAll(",", "")) > 0;
                        const previewLabel = hasEffectivePrice
                          ? `${selectedCountry.currency_code} ${Number(previewAmount.replaceAll(",", "")).toLocaleString("en")}`
                          : "Unavailable";
                        const overrideDirty = overrideAmount.trim() !== savedOverrideAmount.replaceAll(",", "");
                        const rowKey = `category:${category.slug}`;

                        return (
                          <TableRow key={category.slug}>
                            <TableCell>
                              <p className="font-medium text-ink-900">{category.icon} {category.name}</p>
                              <p className="font-mono text-[10px] text-ink-500">{category.slug}</p>
                            </TableCell>
                            <TableCell>
                              <select
                                aria-label={`Activation tier for ${category.name}`}
                                value={category.verification_tier}
                                disabled={savingKey !== null}
                                onChange={(event) => updateTier(category, event.target.value as "A" | "B" | "C")}
                                className="rounded border border-paper-300 bg-white px-2 py-1.5 text-xs text-ink-900"
                              >
                                {tierCodes.map((code) => <option key={code} value={code}>Tier {code}</option>)}
                              </select>
                            </TableCell>
                            <TableCell>
                              <div className="flex max-w-56 items-center gap-2">
                                <Input
                                  type="number"
                                  min="0"
                                  step="1"
                                  placeholder="Use tier price"
                                  value={overrideAmount}
                                  aria-label={`${category.name} override price in ${selectedCountry.name}`}
                                  onChange={(event) => setAmountDrafts((current) => ({ ...current, [key]: event.target.value }))}
                                  className="h-8 text-xs tabular-nums"
                                />
                                {override?.active ? <Badge variant="neutral">Override</Badge> : null}
                              </div>
                            </TableCell>
                            <TableCell>
                              <div>
                                <p className="font-medium text-ink-900">{previewLabel}</p>
                                <p className="text-[10px] text-ink-500">
                                  {overrideAmount.trim() ? "Category override" : `Tier ${category.verification_tier}`}
                                  {!category.is_active ? " · category hidden" : ""}
                                </p>
                              </div>
                            </TableCell>
                            <TableCell className="text-right">
                              <div className="flex justify-end gap-2">
                                <Button
                                  size="sm"
                                  disabled={!overrideDirty || savingKey !== null || !overrideAmount.trim()}
                                  onClick={() => saveCategoryOverride(category)}
                                >
                                  {savingKey === key ? "Saving…" : "Save override"}
                                </Button>
                                {override ? (
                                  <Button
                                    size="sm"
                                    variant="outline"
                                    disabled={savingKey !== null}
                                    onClick={() => removeCategoryOverride(category)}
                                  >
                                    Remove
                                  </Button>
                                ) : null}
                              </div>
                              {message?.key === key ? (
                                <p role={message.error ? "alert" : "status"} className={`mt-1 text-[10px] ${message.error ? "text-clay-alert" : "text-teal-confirm"}`}>
                                  {message.text}
                                </p>
                              ) : null}
                              {message?.key === rowKey ? (
                                <p role={message.error ? "alert" : "status"} className={`mt-1 text-[10px] ${message.error ? "text-clay-alert" : "text-teal-confirm"}`}>
                                  {message.text}
                                </p>
                              ) : null}
                            </TableCell>
                          </TableRow>
                        );
                      })}
                    </Fragment>
                  ))}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </>
      )}
    </div>
  );
}
