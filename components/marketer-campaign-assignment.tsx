"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";

export function MarketerCampaignAssignment({
  marketerId,
  currentCampaignId,
  campaigns,
}: {
  marketerId: string;
  currentCampaignId: string | null;
  campaigns: { label: string; value: string }[];
}) {
  const router = useRouter();
  const [campaignId, setCampaignId] = useState(currentCampaignId ?? "");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function save() {
    setSaving(true);
    setError(null);
    try {
      const response = await fetch(`/api/admin/marketers/${marketerId}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ default_campaign_id: campaignId || null }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? "Could not assign campaign.");
      router.refresh();
    } catch (error) {
      setError(error instanceof Error ? error.message : "Could not assign campaign.");
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="space-y-2 rounded-md border border-paper-300 p-3">
      <label className="grid gap-1 text-xs font-medium text-ink-700">
        Default campaign
        <select
          value={campaignId}
          onChange={(event) => setCampaignId(event.target.value)}
          className="h-9 rounded-md border border-paper-300 bg-white px-3 text-sm"
        >
          <option value="">No campaign</option>
          {campaigns.filter((campaign) => campaign.value).map((campaign) => (
            <option key={campaign.value} value={campaign.value}>{campaign.label}</option>
          ))}
        </select>
      </label>
      <Button
        size="sm"
        variant="outline"
        disabled={saving || campaignId === (currentCampaignId ?? "")}
        onClick={save}
      >
        {saving ? "Saving…" : "Save assignment"}
      </Button>
      {error ? <p role="alert" className="text-xs text-rose-600">{error}</p> : null}
    </div>
  );
}
