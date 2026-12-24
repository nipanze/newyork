"use client";

import { useMemo, useState } from "react";
import { useRouter } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import type { Country } from "@/lib/types";

type ProviderOption = {
  country_code: string;
  duration_type: "daily" | "weekly" | "monthly";
  duration_days: number;
  price_minor_units: number;
  currency_code: string;
  enabled: boolean;
};

type CategoryPrice = {
  country_code: string;
  tier: "A" | "B" | "C";
  activation_price_minor_units: number;
  currency_code: string;
  enabled: boolean;
};

type ProOption = {
  country_code: string;
  price_minor_units: number;
  currency_code: string;
  enabled: boolean;
};

export function MonetisationPricingManager({
  countries,
  providerOptions,
  categoryPrices,
  proOptions,
}: {
  countries: Country[];
  providerOptions: ProviderOption[];
  categoryPrices: CategoryPrice[];
  proOptions: ProOption[];
}) {
  const [search, setSearch] = useState("");
  const filtered = useMemo(
    () => countries.filter((country) => {
      const needle = search.trim().toLowerCase();
      return !needle
        || country.name.toLowerCase().includes(needle)
        || country.code.toLowerCase().includes(needle)
        || country.currency_code.toLowerCase().includes(needle);
    }).sort((a, b) => a.name.localeCompare(b.name)),
    [countries, search],
  );

  return (
    <Card className="border-paper-300 shadow-sm">
      <CardHeader className="border-b border-paper-200 bg-paper-50/50 pb-4">
        <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
          <div>
            <CardTitle className="text-lg font-semibold text-ink-900">
              Monetisation Control
            </CardTitle>
            <CardDescription className="mt-1 text-xs text-ink-500">
              Configure category purchases, Provider Plan durations, and Pro Membership independently per country.
            </CardDescription>
          </div>
          <Input
            placeholder="Search market or currency..."
            value={search}
            onChange={(event) => setSearch(event.target.value)}
            className="h-9 w-full text-xs sm:w-60"
          />
        </div>
      </CardHeader>
      <CardContent className="divide-y divide-paper-200 p-0">
        {filtered.map((country) => (
          <CountryMonetisationRow
            key={country.code}
            country={country}
            providerOptions={providerOptions.filter((row) => row.country_code === country.code)}
            categoryPrices={categoryPrices.filter((row) => row.country_code === country.code)}
            proOption={proOptions.find((row) => row.country_code === country.code)}
          />
        ))}
      </CardContent>
    </Card>
  );
}

function CountryMonetisationRow({
  country,
  providerOptions,
  categoryPrices,
  proOption,
}: {
  country: Country;
  providerOptions: ProviderOption[];
  categoryPrices: CategoryPrice[];
  proOption?: ProOption;
}) {
  const router = useRouter();
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [savingKey, setSavingKey] = useState<string | null>(null);

  async function save(payload: Record<string, unknown>, key: string) {
    setSavingKey(key);
    setMessage(null);
    setError(null);
    try {
      const response = await fetch("/api/admin/monetisation", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          country_code: country.code,
          ...payload,
        }),
      });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(body.error || "Could not save monetisation setting.");
      setMessage("Saved");
      router.refresh();
    } catch (nextError) {
      setError(nextError instanceof Error ? nextError.message : "Could not save.");
    } finally {
      setSavingKey(null);
    }
  }

  return (
    <div className="space-y-5 p-5">
      <div className="flex items-center justify-between">
        <div>
          <div className="flex items-center gap-2">
            <span className="font-semibold text-ink-900">{country.name}</span>
            <Badge variant={country.is_active ? "confirm" : "neutral"} className="text-[10px]">
              {country.is_active ? "Live Market" : "Inactive"}
            </Badge>
          </div>
          <p className="mt-0.5 text-xs text-ink-500">
            {country.currency_code} · {country.code}
          </p>
        </div>
        <div className="text-right text-xs">
          {message && <p className="font-medium text-teal-confirm">{message}</p>}
          {error && <p className="font-medium text-clay-alert">{error}</p>}
        </div>
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        <section className="rounded-lg border border-paper-200 bg-white p-4">
          <h3 className="text-sm font-semibold text-ink-900">Category Activation Buying</h3>
          <p className="mt-1 text-xs text-ink-500">One-time purchase price per tier.</p>
          <div className="mt-3 space-y-3">
            {(["A", "B", "C"] as const).map((tier) => {
              const existing = categoryPrices.find((row) => row.tier === tier);
              return (
                <CategoryPriceControl
                  key={tier}
                  tier={tier}
                  currencyCode={country.currency_code}
                  initialPrice={existing?.activation_price_minor_units ?? 0}
                  initialEnabled={existing?.enabled ?? false}
                  savingKey={savingKey}
                  onSave={save}
                />
              );
            })}
          </div>
        </section>

        <section className="rounded-lg border border-paper-200 bg-white p-4">
          <h3 className="text-sm font-semibold text-ink-900">Provider Plan</h3>
          <p className="mt-1 text-xs text-ink-500">One permission, three independent durations.</p>
          <div className="mt-3 space-y-3">
            {(["daily", "weekly", "monthly"] as const).map((duration) => {
              const existing = providerOptions.find((row) => row.duration_type === duration);
              return (
                <DurationControl
                  key={duration}
                  duration={duration}
                  currencyCode={country.currency_code}
                  initialPrice={existing?.price_minor_units ?? 0}
                  initialEnabled={existing?.enabled ?? false}
                  savingKey={savingKey}
                  onSave={save}
                />
              );
            })}
          </div>
        </section>

        <section className="rounded-lg border border-paper-200 bg-white p-4">
          <h3 className="text-sm font-semibold text-ink-900">Pro Membership</h3>
          <p className="mt-1 text-xs text-ink-500">Separate premium membership; never provider verification.</p>
          <ProControl
            currencyCode={country.currency_code}
            initialPrice={proOption?.price_minor_units ?? 0}
            initialEnabled={proOption?.enabled ?? false}
            savingKey={savingKey}
            onSave={save}
          />
        </section>
      </div>
    </div>
  );
}

function CategoryPriceControl({
  tier,
  currencyCode,
  initialPrice,
  initialEnabled,
  savingKey,
  onSave,
}: {
  tier: "A" | "B" | "C";
  currencyCode: string;
  initialPrice: number;
  initialEnabled: boolean;
  savingKey: string | null;
  onSave: (payload: Record<string, unknown>, key: string) => Promise<void>;
}) {
  const [price, setPrice] = useState(String(initialPrice));
  const [enabled, setEnabled] = useState(initialEnabled);
  const key = `category_activation:${tier}`;
  const dirty = price !== String(initialPrice) || enabled !== initialEnabled;
  return (
    <div className="space-y-2 rounded-md border border-paper-200 p-3">
      <div className="flex items-center justify-between text-xs">
        <span className="font-medium text-ink-700">Tier {tier}</span>
        <label className="flex items-center gap-2 text-ink-600">
          <input type="checkbox" checked={enabled} onChange={(event) => setEnabled(event.target.checked)} />
          Buying {enabled ? "on" : "off"}
        </label>
      </div>
      <div className="flex items-center gap-2">
        <Input type="number" min="0" step="1" value={price} onChange={(event) => setPrice(event.target.value)} className="h-8 text-xs" />
        <span className="text-[10px] text-ink-500">{currencyCode}</span>
        <Button
          size="sm"
          className="h-8 px-3 text-xs"
          disabled={!dirty || savingKey === key || !isPrice(price)}
          onClick={() => void onSave({
            action: "category_activation",
            tier,
            price_minor_units: Number(price),
            enabled,
          }, key)}
        >
          {savingKey === key ? "…" : "Save"}
        </Button>
      </div>
    </div>
  );
}

function DurationControl({
  duration,
  currencyCode,
  initialPrice,
  initialEnabled,
  savingKey,
  onSave,
}: {
  duration: "daily" | "weekly" | "monthly";
  currencyCode: string;
  initialPrice: number;
  initialEnabled: boolean;
  savingKey: string | null;
  onSave: (payload: Record<string, unknown>, key: string) => Promise<void>;
}) {
  const [price, setPrice] = useState(String(initialPrice));
  const [enabled, setEnabled] = useState(initialEnabled);
  const key = `provider_plan:${duration}`;
  const dirty = price !== String(initialPrice) || enabled !== initialEnabled;
  const durationLabel = duration[0].toUpperCase() + duration.slice(1);
  return (
    <div className="space-y-2 rounded-md border border-paper-200 p-3">
      <div className="flex items-center justify-between text-xs">
        <span className="font-medium text-ink-700">{durationLabel} · {duration === "daily" ? 1 : duration === "weekly" ? 7 : 30} days</span>
        <label className="flex items-center gap-2 text-ink-600">
          <input type="checkbox" checked={enabled} onChange={(event) => setEnabled(event.target.checked)} />
          Plan {enabled ? "on" : "off"}
        </label>
      </div>
      <div className="flex items-center gap-2">
        <Input type="number" min="0" step="1" value={price} onChange={(event) => setPrice(event.target.value)} className="h-8 text-xs" />
        <span className="text-[10px] text-ink-500">{currencyCode}</span>
        <Button
          size="sm"
          className="h-8 px-3 text-xs"
          disabled={!dirty || savingKey === key || !isPrice(price)}
          onClick={() => void onSave({
            action: "provider_plan",
            duration_type: duration,
            price_minor_units: Number(price),
            enabled,
          }, key)}
        >
          {savingKey === key ? "…" : "Save"}
        </Button>
      </div>
    </div>
  );
}

function ProControl({
  currencyCode,
  initialPrice,
  initialEnabled,
  savingKey,
  onSave,
}: {
  currencyCode: string;
  initialPrice: number;
  initialEnabled: boolean;
  savingKey: string | null;
  onSave: (payload: Record<string, unknown>, key: string) => Promise<void>;
}) {
  const [price, setPrice] = useState(String(initialPrice));
  const [enabled, setEnabled] = useState(initialEnabled);
  const key = "pro_membership";
  const dirty = price !== String(initialPrice) || enabled !== initialEnabled;
  return (
    <div className="mt-3 space-y-3 rounded-md border border-paper-200 p-3">
      <label className="flex items-center gap-2 text-xs text-ink-600">
        <input type="checkbox" checked={enabled} onChange={(event) => setEnabled(event.target.checked)} />
        Pro Membership {enabled ? "on" : "off"}
      </label>
      <div className="flex items-center gap-2">
        <Input type="number" min="0" step="1" value={price} onChange={(event) => setPrice(event.target.value)} className="h-8 text-xs" />
        <span className="text-[10px] text-ink-500">{currencyCode} / month</span>
      </div>
      <Button
        size="sm"
        className="h-8 px-3 text-xs"
        disabled={!dirty || savingKey === key || !isPrice(price)}
        onClick={() => void onSave({
          action: "pro_membership",
          price_minor_units: Number(price),
          enabled,
        }, key)}
      >
        {savingKey === key ? "Saving…" : "Save Pro Settings"}
      </Button>
    </div>
  );
}

function isPrice(value: string) {
  const amount = Number(value);
  return value.trim() !== ""
    && Number.isSafeInteger(amount)
    && amount >= 0
    && amount <= 9_999_999_999;
}
