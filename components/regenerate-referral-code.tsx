"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";

export function RegenerateReferralCode({
  marketerId,
  currentCode,
}: {
  marketerId: string;
  currentCode: string;
}) {
  const router = useRouter();
  const [confirmation, setConfirmation] = useState("");
  const [open, setOpen] = useState(false);
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState<string | null>(null);

  async function regenerate() {
    setSaving(true);
    setMessage(null);
    try {
      const response = await fetch(`/api/admin/marketers/${marketerId}/referral-code`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ confirm_code: confirmation }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? "Could not regenerate referral code.");
      setMessage(`New code: ${body.referral_code}`);
      setConfirmation("");
      setOpen(false);
      router.refresh();
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Could not regenerate referral code.");
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="space-y-2">
      <Button size="sm" variant="outline" onClick={() => { setOpen((value) => !value); setMessage(null); }}>
        {open ? "Cancel code change" : "Regenerate referral code"}
      </Button>
      {open ? (
        <div className="space-y-2 rounded-md border border-paper-300 p-3">
          <label className="grid gap-1 text-xs text-ink-700">
            Type <strong className="font-mono">{currentCode}</strong> to confirm. Existing links will stop working.
            <input
              value={confirmation}
              onChange={(event) => setConfirmation(event.target.value)}
              className="h-9 rounded-md border border-paper-300 px-3 font-mono text-sm"
            />
          </label>
          <Button
            size="sm"
            variant="destructive"
            disabled={saving || confirmation.trim() !== currentCode}
            onClick={regenerate}
          >
            {saving ? "Regenerating…" : "Confirm regeneration"}
          </Button>
        </div>
      ) : null}
      {message ? <p role="status" className="text-xs text-ink-600">{message}</p> : null}
    </div>
  );
}
