"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";

type Action = {
  label: string;
  value: string;
  variant?: "default" | "outline" | "destructive" | "confirm";
  confirm?: string;
  reasonRequired?: boolean;
};

export function MarketerActions({
  endpoint,
  actions,
  bodyKey = "status",
}: {
  endpoint: string;
  actions: Action[];
  bodyKey?: string;
}) {
  const router = useRouter();
  const [loading, setLoading] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [reasonAction, setReasonAction] = useState<Action | null>(null);
  const [reason, setReason] = useState("");

  async function run(action: Action) {
    if (action.reasonRequired) {
      setReasonAction(action);
      setReason("");
      setError(null);
      return;
    }
    if (action.confirm && !window.confirm(action.confirm)) return;
    await submit(action);
  }

  async function submit(action: Action, reasonText?: string) {
    setLoading(action.value);
    setError(null);
    try {
      const res = await fetch(endpoint, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ [bodyKey]: action.value, ...(reasonText ? { reason: reasonText } : {}) }),
      });
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error ?? "Update failed.");
      setReasonAction(null);
      router.refresh();
    } catch (error) {
      setError(error instanceof Error ? error.message : "Update failed.");
    } finally {
      setLoading(null);
    }
  }

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap gap-2">
        {actions.map((action) => (
          <Button
            key={action.value}
            size="sm"
            variant={action.variant ?? "outline"}
            disabled={loading !== null}
            onClick={() => run(action)}
          >
            {loading === action.value ? "Saving..." : action.label}
          </Button>
        ))}
      </div>
      {reasonAction ? (
        <div className="space-y-2 rounded-md border border-paper-300 p-3">
          <label className="grid gap-1 text-xs font-medium text-ink-700">
            Reason for {reasonAction.label.toLowerCase()} (required)
            <textarea
              value={reason}
              onChange={(event) => setReason(event.target.value)}
              maxLength={500}
              rows={3}
              className="rounded-md border border-paper-300 bg-white px-3 py-2 text-sm"
              required
            />
          </label>
          <div className="flex gap-2">
            <Button
              size="sm"
              variant={reasonAction.variant ?? "destructive"}
              disabled={!reason.trim() || loading !== null}
              onClick={() => submit(reasonAction, reason.trim())}
            >
              {loading ? "Saving…" : `Confirm ${reasonAction.label.toLowerCase()}`}
            </Button>
            <Button size="sm" variant="outline" disabled={loading !== null} onClick={() => setReasonAction(null)}>
              Cancel
            </Button>
          </div>
        </div>
      ) : null}
      {error ? <p className="text-xs text-clay-alert">{error}</p> : null}
    </div>
  );
}
