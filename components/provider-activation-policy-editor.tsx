"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";

type Policy = {
  individual_allowance: number;
  company_allowance: number;
  tier_costs: Record<string, number>;
  individual_plan: string;
  company_plan: string;
};

export function ProviderActivationPolicyEditor({ policy }: { policy: Policy }) {
  const router = useRouter();
  const [draft, setDraft] = useState(policy);
  const [loading, setLoading] = useState(false);
  const [saved, setSaved] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function save() {
    setLoading(true);
    setSaved(false);
    setError(null);
    try {
      const res = await fetch("/api/admin/settings/provider-activation", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(draft),
      });
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error || "Could not save provider activation policy.");
      setSaved(true);
      router.refresh();
    } catch (nextError) {
      setError(nextError instanceof Error ? nextError.message : "Could not save provider activation policy.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="space-y-4">
      <div className="grid gap-4 md:grid-cols-2">
        <label className="text-xs font-medium text-ink-700">
          Individual point allowance
          <Input
            type="number"
            min="0"
            value={draft.individual_allowance}
            onChange={(event) => setDraft((value) => ({ ...value, individual_allowance: Number(event.target.value) }))}
            className="mt-1"
          />
        </label>
        <label className="text-xs font-medium text-ink-700">
          Company point allowance
          <Input
            type="number"
            min="0"
            value={draft.company_allowance}
            onChange={(event) => setDraft((value) => ({ ...value, company_allowance: Number(event.target.value) }))}
            className="mt-1"
          />
        </label>
        <label className="text-xs font-medium text-ink-700">
          Individual required plan
          <select
            value={draft.individual_plan}
            onChange={(event) => setDraft((value) => ({ ...value, individual_plan: event.target.value }))}
            className="mt-1 h-9 w-full rounded-md border border-paper-300 bg-white px-3 text-sm"
          >
            <option value="free">Free</option>
            <option value="lender">Provider</option>
            <option value="pro">Pro</option>
          </select>
        </label>
        <label className="text-xs font-medium text-ink-700">
          Company required plan
          <select
            value={draft.company_plan}
            onChange={(event) => setDraft((value) => ({ ...value, company_plan: event.target.value }))}
            className="mt-1 h-9 w-full rounded-md border border-paper-300 bg-white px-3 text-sm"
          >
            <option value="free">Free</option>
            <option value="lender">Provider</option>
            <option value="pro">Pro</option>
          </select>
        </label>
      </div>
      <div className="grid gap-3 sm:grid-cols-3">
        {["A", "B", "C"].map((tier) => (
          <label key={tier} className="text-xs font-medium text-ink-700">
            Tier {tier} cost
            <Input
              type="number"
              min="0"
              value={draft.tier_costs[tier] ?? 0}
              onChange={(event) => setDraft((value) => ({
                ...value,
                tier_costs: { ...value.tier_costs, [tier]: Number(event.target.value) },
              }))}
              className="mt-1"
            />
          </label>
        ))}
      </div>
      <div className="flex items-center gap-3">
        <Button size="sm" onClick={save} disabled={loading}>
          {loading ? "Saving…" : "Save Activation Policy"}
        </Button>
        {saved && <span className="text-xs font-medium text-teal-confirm">Saved</span>}
        {error && <span role="alert" className="text-xs text-clay-alert">{error}</span>}
      </div>
    </div>
  );
}
