"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";
import { getCountryFlag } from "@/lib/country-flags";
import { SUBSCRIPTION_PLAN_LABELS, SUBSCRIPTION_PLANS } from "@/lib/types";

type CampaignDraft = {
  id: string;
  name: string;
  description: string | null;
  country: string | null;
  start_date: string | null;
  end_date: string | null;
  status: string;
  qualification_event: string;
  reward_type: string;
  reward_amount: number;
  reward_currency: string;
  max_reward_per_referral: number | null;
  campaign_budget: number | null;
  max_referrals: number | null;
  eligible_plans: string[];
  terms: string | null;
};

export function MarketerCampaignForm({
  campaign,
  countries,
}: {
  campaign?: CampaignDraft;
  countries: { code: string; name: string; currency_code: string }[];
}) {
  const router = useRouter();
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [countryCode, setCountryCode] = useState(campaign?.country ?? "");
  const [rewardCurrency, setRewardCurrency] = useState(campaign?.reward_currency ?? "UGX");

  async function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    const eligiblePlans = form.getAll("eligible_plans").map(String);
    const numberOrNull = (key: string) => {
      const value = String(form.get(key) ?? "").trim();
      return value ? Number(value) : null;
    };
    const amount = numberOrNull("reward_amount");
    const payload = {
      name: String(form.get("name") ?? ""),
      description: String(form.get("description") ?? ""),
      country: String(form.get("country") ?? ""),
      start_date: String(form.get("start_date") ?? ""),
      end_date: String(form.get("end_date") ?? ""),
      status: String(form.get("status") ?? "draft"),
      qualification_event: String(form.get("qualification_event") ?? ""),
      reward_type: String(form.get("reward_type") ?? "fixed"),
      reward_amount: amount ?? Number.NaN,
      reward_currency: String(form.get("reward_currency") ?? ""),
      max_reward_per_referral: numberOrNull("max_reward_per_referral"),
      campaign_budget: numberOrNull("campaign_budget"),
      max_referrals: numberOrNull("max_referrals"),
      eligible_plans: eligiblePlans,
      terms: String(form.get("terms") ?? ""),
    };

    setSaving(true);
    setMessage(null);
    try {
      const response = await fetch(
        campaign ? `/api/admin/marketers/campaigns/${campaign.id}` : "/api/admin/marketers/campaigns",
        {
          method: campaign ? "PATCH" : "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(payload),
        }
      );
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? "Could not save campaign.");
      setMessage(campaign ? "Campaign updated." : "Campaign created.");
      router.refresh();
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Could not save campaign.");
    } finally {
      setSaving(false);
    }
  }

  return (
    <details className="rounded-md border border-paper-300 bg-white p-4">
      <summary className="cursor-pointer text-sm font-semibold text-ink-900">
        {campaign ? "Edit campaign" : "Create campaign"}
      </summary>
      <form onSubmit={submit} className="mt-4 grid gap-3 md:grid-cols-2">
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Campaign name
          <input name="name" required maxLength={120} defaultValue={campaign?.name ?? ""} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Market
          <select
            name="country"
            value={countryCode}
            onChange={(event) => {
              const nextCountry = event.target.value;
              setCountryCode(nextCountry);
              const selectedCountry = countries.find((country) => country.code === nextCountry);
              if (selectedCountry) setRewardCurrency(selectedCountry.currency_code);
            }}
            className="h-9 rounded-md border border-paper-300 bg-white px-3 text-sm"
          >
            <option value="">All markets</option>
            {countries.map((country) => <option key={country.code} value={country.code}>{getCountryFlag(country.code)} {country.name} ({country.code})</option>)}
          </select>
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Description
          <input name="description" defaultValue={campaign?.description ?? ""} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Status
          <select name="status" defaultValue={campaign?.status ?? "draft"} className="h-9 rounded-md border border-paper-300 bg-white px-3 text-sm">
            {["draft", "active", "paused", "ended", "deactivated"].map((status) => <option key={status} value={status}>{status}</option>)}
          </select>
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Qualification event
          <input name="qualification_event" required maxLength={100} defaultValue={campaign?.qualification_event ?? "verified_referral"} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Reward type
          <select name="reward_type" defaultValue={campaign?.reward_type ?? "fixed"} className="h-9 rounded-md border border-paper-300 bg-white px-3 text-sm">
            {["fixed", "tiered", "manual"].map((type) => <option key={type} value={type}>{type}</option>)}
          </select>
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Reward amount
          <input name="reward_amount" type="number" min="0" step="1" required defaultValue={campaign?.reward_amount ?? 0} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Reward currency
          <input
            name="reward_currency"
            required
            minLength={3}
            maxLength={3}
            value={rewardCurrency}
            onChange={(event) => setRewardCurrency(event.target.value.toUpperCase())}
            className="h-9 rounded-md border border-paper-300 px-3 text-sm uppercase"
          />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Start date
          <input name="start_date" type="date" defaultValue={campaign?.start_date ?? ""} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          End date
          <input name="end_date" type="date" defaultValue={campaign?.end_date ?? ""} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Maximum reward per referral
          <input name="max_reward_per_referral" type="number" min="0" step="1" defaultValue={campaign?.max_reward_per_referral ?? ""} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Campaign budget
          <input name="campaign_budget" type="number" min="0" step="1" defaultValue={campaign?.campaign_budget ?? ""} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <label className="grid gap-1 text-xs font-medium text-ink-700">
          Maximum referrals
          <input name="max_referrals" type="number" min="0" step="1" defaultValue={campaign?.max_referrals ?? ""} className="h-9 rounded-md border border-paper-300 px-3 text-sm" />
        </label>
        <fieldset className="grid gap-2 text-xs font-medium text-ink-700">
          <legend>Eligible plans</legend>
          <div className="flex flex-wrap gap-4">
            {SUBSCRIPTION_PLANS.map((plan) => (
              <label key={plan} className="flex items-center gap-1 font-normal">
                <input type="checkbox" name="eligible_plans" value={plan} defaultChecked={campaign?.eligible_plans.includes(plan) ?? true} />
                {`${SUBSCRIPTION_PLAN_LABELS[plan]} plan`}
              </label>
            ))}
          </div>
        </fieldset>
        <label className="grid gap-1 text-xs font-medium text-ink-700 md:col-span-2">
          Terms
          <textarea name="terms" rows={3} defaultValue={campaign?.terms ?? ""} className="rounded-md border border-paper-300 px-3 py-2 text-sm" />
        </label>
        <div className="flex items-center gap-3 md:col-span-2">
          <Button type="submit" size="sm" disabled={saving}>{saving ? "Saving…" : campaign ? "Save changes" : "Create campaign"}</Button>
          {message ? <p role="status" className="text-xs text-ink-600">{message}</p> : null}
        </div>
      </form>
    </details>
  );
}
