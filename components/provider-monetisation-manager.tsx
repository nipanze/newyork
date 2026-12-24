"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import type { Country } from "@/lib/types";

type ActivationPrice = {
  country_code: string;
  currency_code: string;
  tier: "A" | "B" | "C";
  activation_price_minor_units: number;
  enabled: boolean;
  updated_at: string;
};

type ProviderPlanOption = {
  country_code: string;
  currency_code: string;
  duration_type: "daily" | "weekly" | "monthly";
  duration_days: number;
  price_minor_units: number;
  enabled: boolean;
  updated_at: string;
};

type ProMembershipOption = {
  country_code: string;
  currency_code: string;
  duration_months: number;
  price_minor_units: number;
  enabled: boolean;
  benefits: Record<string, boolean>;
  updated_at: string;
};

type MonetisationSettings = {
  activationPrices: ActivationPrice[];
  providerPlanOptions: ProviderPlanOption[];
  proMembershipOptions: ProMembershipOption[];
};

type ProBenefitKey =
  | "priority_visibility"
  | "enhanced_tools"
  | "additional_activation_points";

const PRO_BENEFITS: { key: ProBenefitKey; label: string }[] = [
  { key: "priority_visibility", label: "Priority visibility" },
  { key: "enhanced_tools", label: "Enhanced provider tools" },
  { key: "additional_activation_points", label: "Additional activation points" },
];

const EMPTY_SETTINGS: MonetisationSettings = {
  activationPrices: [],
  providerPlanOptions: [],
  proMembershipOptions: [],
};

export function ProviderMonetisationManager({ countries }: { countries: Country[] }) {
  const [settings, setSettings] = useState(EMPTY_SETTINGS);
  const [drafts, setDrafts] = useState<Record<string, string>>({});
  const [enabledDrafts, setEnabledDrafts] = useState<Record<string, boolean>>({});
  const [benefitDrafts, setBenefitDrafts] = useState<Record<string, Record<ProBenefitKey, boolean>>>({});
  const [search, setSearch] = useState("");
  const [loading, setLoading] = useState(true);
  const [loadingError, setLoadingError] = useState<string | null>(null);
  const [savingKey, setSavingKey] = useState<string | null>(null);
  const [message, setMessage] = useState<{ key: string; kind: "success" | "error"; text: string } | null>(null);

  const loadSettings = useCallback(async () => {
    setLoading(true);
    setLoadingError(null);
    try {
      const response = await fetch("/api/admin/provider-monetisation");
      const body = await response.json();
      if (!response.ok) {
        throw new Error(body.error || "Could not load provider monetisation settings.");
      }
      const nextSettings = body as MonetisationSettings;
      setSettings(nextSettings);
      setDrafts({});
      setEnabledDrafts({});
      setBenefitDrafts({});
    } catch (error) {
      setLoadingError(
        error instanceof Error ? error.message : "Could not load provider monetisation settings."
      );
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadSettings();
  }, [loadSettings]);

  const filteredCountries = useMemo(
    () =>
      [...countries]
        .filter(
          (country) =>
            country.name.toLowerCase().includes(search.toLowerCase()) ||
            country.code.toLowerCase().includes(search.toLowerCase()) ||
            country.currency_code.toLowerCase().includes(search.toLowerCase())
        )
        .sort((left, right) => {
          if (left.is_active !== right.is_active) return left.is_active ? -1 : 1;
          return left.name.localeCompare(right.name);
        }),
    [countries, search]
  );

  function optionKey(country: string, kind: string, option: string) {
    return `${country}:${kind}:${option}`;
  }

  function setPriceDraft(key: string, value: string) {
    setDrafts((current) => ({ ...current, [key]: value }));
  }

  function setEnabledDraft(key: string, value: boolean) {
    setEnabledDrafts((current) => ({ ...current, [key]: value }));
  }

  function getPriceDraft(key: string, amount: number) {
    return drafts[key] ?? String(amount ?? 0);
  }

  function getEnabledDraft(key: string, enabled: boolean) {
    return enabledDrafts[key] ?? Boolean(enabled);
  }

  async function saveOption(
    key: string,
    body: Record<string, unknown>,
    successText: string
  ) {
    const rawPrice = drafts[key];
    const amount = rawPrice === undefined ? Number(body.price_minor_units) : Number(rawPrice);
    if (!Number.isSafeInteger(amount) || amount < 0 || amount > 9_999_999_999_999) {
      setMessage({ key, kind: "error", text: "Enter a whole-number amount within the supported range." });
      return;
    }
    const enabled = getEnabledDraft(key, Boolean(body.enabled));
    if (enabled && amount <= 0) {
      setMessage({ key, kind: "error", text: "Set a price greater than zero before enabling this option." });
      return;
    }

    setSavingKey(key);
    setMessage(null);
    try {
      const response = await fetch("/api/admin/provider-monetisation", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ ...body, price_minor_units: amount, enabled }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error || "Could not save setting.");
      setMessage({ key, kind: "success", text: successText });
      await loadSettings();
    } catch (error) {
      setMessage({
        key,
        kind: "error",
        text: error instanceof Error ? error.message : "Could not save setting.",
      });
    } finally {
      setSavingKey(null);
    }
  }

  function getBenefitDraft(countryCode: string, saved: Record<string, boolean> | null | undefined) {
    return (
      benefitDrafts[countryCode] ?? {
        priority_visibility: Boolean(saved?.priority_visibility),
        enhanced_tools: Boolean(saved?.enhanced_tools),
        additional_activation_points: Boolean(saved?.additional_activation_points),
      }
    );
  }

  async function saveProOption(
    countryCode: string,
    currencyCode: string,
    saved: ProMembershipOption | undefined,
    key: string
  ) {
    const benefits = getBenefitDraft(countryCode, saved?.benefits);
    await saveOption(
      key,
      {
        kind: "pro_membership",
        country_code: countryCode,
        benefits,
        price_minor_units: getPriceDraft(key, saved?.price_minor_units ?? 0),
        enabled: getEnabledDraft(key, saved?.enabled ?? false),
        currency_code: currencyCode,
      },
      "Pro membership settings saved."
    );
  }

  return (
    <div className="space-y-4">
      <Card>
        <CardHeader className="gap-3 sm:flex-row sm:items-center sm:justify-between">
          <div>
            <CardTitle className="text-lg">Provider Monetisation Controls</CardTitle>
            <CardDescription className="mt-1">
              Configure permanent category activation, the three Provider Plan durations, and separate Pro membership pricing by market.
            </CardDescription>
          </div>
          <Input
            aria-label="Search markets"
            placeholder="Search market or currency"
            value={search}
            onChange={(event) => setSearch(event.target.value)}
            className="h-9 w-full text-xs sm:w-64"
          />
        </CardHeader>
        <CardContent className="border-t border-paper-200 p-4 text-xs text-ink-600">
          Prices are entered as whole-number currency minor units. Options remain unavailable until enabled with a positive price.
        </CardContent>
      </Card>

      {loading && (
        <Card>
          <CardContent className="p-5 text-sm text-ink-500">Loading monetisation settings…</CardContent>
        </Card>
      )}
      {loadingError && (
        <Card className="border-clay-alert/40">
          <CardContent className="space-y-3 p-5">
            <p role="alert" className="text-sm text-clay-alert">{loadingError}</p>
            <Button size="sm" variant="outline" onClick={() => void loadSettings()}>
              Retry
            </Button>
          </CardContent>
        </Card>
      )}

      {!loading && !loadingError && filteredCountries.map((country) => {
        const proOption = settings.proMembershipOptions.find(
          (option) => option.country_code === country.code
        );
        const proKey = optionKey(country.code, "pro", "monthly");
        const benefits = getBenefitDraft(country.code, proOption?.benefits);

        return (
          <Card key={country.code}>
            <CardHeader className="flex-row items-center justify-between border-b border-paper-200">
              <div>
                <CardTitle>{country.name}</CardTitle>
                <CardDescription className="mt-1">
                  {country.code} · {country.currency_code}
                </CardDescription>
              </div>
              <Badge variant={country.is_active ? "confirm" : "neutral"}>
                {country.is_active ? "Live market" : "Inactive market"}
              </Badge>
            </CardHeader>
            <CardContent className="space-y-6 p-4">
              <section className="space-y-3">
                <div>
                  <h4 className="text-sm font-semibold text-ink-900">Category activation</h4>
                  <p className="text-xs text-ink-500">One-time category unlock price by tier.</p>
                </div>
                <div className="grid gap-3 lg:grid-cols-3">
                  {(["A", "B", "C"] as const).map((tier) => {
                    const row = settings.activationPrices.find(
                      (option) => option.country_code === country.code && option.tier === tier
                    );
                    const key = optionKey(country.code, "activation", tier);
                    return (
                      <PriceControl
                        key={key}
                        title={`Tier ${tier}`}
                        price={getPriceDraft(key, row?.activation_price_minor_units ?? 0)}
                        enabled={getEnabledDraft(key, row?.enabled ?? false)}
                        saving={savingKey === key}
                        message={message?.key === key ? message : null}
                        onPriceChange={(value) => setPriceDraft(key, value)}
                        onEnabledChange={(value) => setEnabledDraft(key, value)}
                        onSave={() => saveOption(
                          key,
                          {
                            kind: "activation",
                            country_code: country.code,
                            tier,
                            price_minor_units: row?.activation_price_minor_units ?? 0,
                            enabled: row?.enabled ?? false,
                          },
                          `Tier ${tier} activation price saved.`
                        )}
                      />
                    );
                  })}
                </div>
              </section>

              <section className="space-y-3 border-t border-paper-200 pt-5">
                <div>
                  <h4 className="text-sm font-semibold text-ink-900">Provider Plan</h4>
                  <p className="text-xs text-ink-500">All durations grant the same offer permission.</p>
                </div>
                <div className="grid gap-3 lg:grid-cols-3">
                  {(["daily", "weekly", "monthly"] as const).map((duration) => {
                    const row = settings.providerPlanOptions.find(
                      (option) => option.country_code === country.code && option.duration_type === duration
                    );
                    const key = optionKey(country.code, "provider", duration);
                    const days = row?.duration_days ?? (duration === "daily" ? 1 : duration === "weekly" ? 7 : 30);
                    return (
                      <PriceControl
                        key={key}
                        title={`${duration[0].toUpperCase()}${duration.slice(1)} · ${days} day${days === 1 ? "" : "s"}`}
                        price={getPriceDraft(key, row?.price_minor_units ?? 0)}
                        enabled={getEnabledDraft(key, row?.enabled ?? false)}
                        saving={savingKey === key}
                        message={message?.key === key ? message : null}
                        onPriceChange={(value) => setPriceDraft(key, value)}
                        onEnabledChange={(value) => setEnabledDraft(key, value)}
                        onSave={() => saveOption(
                          key,
                          {
                            kind: "provider_plan",
                            country_code: country.code,
                            duration_type: duration,
                            price_minor_units: row?.price_minor_units ?? 0,
                            enabled: row?.enabled ?? false,
                          },
                          `${duration[0].toUpperCase()}${duration.slice(1)} Provider Plan price saved.`
                        )}
                      />
                    );
                  })}
                </div>
              </section>

              <section className="space-y-3 border-t border-paper-200 pt-5">
                <div>
                  <h4 className="text-sm font-semibold text-ink-900">Pro membership · {proOption?.duration_months ?? 1} month</h4>
                  <p className="text-xs text-ink-500">Pro remains separate from Provider Plan and does not grant verification. Save the price and benefits together.</p>
                </div>
                <PriceControl
                  title="Pro membership"
                  saveLabel="Save Pro settings"
                  price={getPriceDraft(proKey, proOption?.price_minor_units ?? 0)}
                  enabled={getEnabledDraft(proKey, proOption?.enabled ?? false)}
                  saving={savingKey === proKey}
                  message={message?.key === proKey ? message : null}
                  onPriceChange={(value) => setPriceDraft(proKey, value)}
                  onEnabledChange={(value) => setEnabledDraft(proKey, value)}
                  onSave={() => void saveProOption(country.code, country.currency_code, proOption, proKey)}
                />
                <div className="grid gap-2 sm:grid-cols-3">
                  {PRO_BENEFITS.map((benefit) => (
                    <label key={benefit.key} className="flex items-center gap-2 text-xs text-ink-700">
                      <input
                        type="checkbox"
                        checked={benefits[benefit.key]}
                        onChange={(event) =>
                          setBenefitDrafts((current) => ({
                            ...current,
                            [country.code]: {
                              ...benefits,
                              [benefit.key]: event.target.checked,
                            },
                          }))
                        }
                        className="h-4 w-4 accent-ink-900"
                      />
                      {benefit.label}
                    </label>
                  ))}
                </div>
              </section>
            </CardContent>
          </Card>
        );
      })}

      {!loading && !loadingError && filteredCountries.length === 0 && (
        <Card>
          <CardContent className="p-6 text-center text-sm text-ink-500">
            No matching markets found.
          </CardContent>
        </Card>
      )}
    </div>
  );
}

function PriceControl({
  title,
  saveLabel = "Save",
  price,
  enabled,
  saving,
  message,
  onPriceChange,
  onEnabledChange,
  onSave,
}: {
  title: string;
  saveLabel?: string;
  price: string;
  enabled: boolean;
  saving: boolean;
  message: { kind: "success" | "error"; text: string } | null;
  onPriceChange: (value: string) => void;
  onEnabledChange: (value: boolean) => void;
  onSave: () => void;
}) {
  return (
    <div className="space-y-2 rounded-md border border-paper-300 bg-paper-50 p-3">
      <div className="flex items-center justify-between gap-2">
        <p className="text-xs font-semibold text-ink-800">{title}</p>
        <label className="flex items-center gap-1.5 text-[11px] text-ink-600">
          <input
            type="checkbox"
            checked={enabled}
            onChange={(event) => onEnabledChange(event.target.checked)}
            className="h-3.5 w-3.5 accent-ink-900"
          />
          Enabled
        </label>
      </div>
      <div className="flex gap-2">
        <Input
          type="number"
          min="0"
          max="9999999999999"
          step="1"
          value={price}
          onChange={(event) => onPriceChange(event.target.value)}
          aria-label={`${title} price in minor currency units`}
          className="h-8 text-xs tabular-nums"
        />
        <Button
          type="button"
          size="sm"
          disabled={saving}
          onClick={onSave}
          className="h-8 shrink-0 px-3 text-xs"
        >
          {saving ? "…" : saveLabel}
        </Button>
      </div>
      {message && (
        <p
          role={message.kind === "error" ? "alert" : "status"}
          className={`text-[11px] ${message.kind === "error" ? "text-clay-alert" : "text-teal-confirm"}`}
        >
          {message.text}
        </p>
      )}
    </div>
  );
}
