"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";

export function ProviderActivationActions({
  capabilityId,
  activationStatus,
}: {
  capabilityId: string;
  activationStatus?: string;
}) {
  const router = useRouter();
  const [loading, setLoading] = useState(false);
  const [reason, setReason] = useState("");
  const [showReason, setShowReason] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const suspended = activationStatus === "suspended";

  async function submit(nextSuspended: boolean) {
    if (nextSuspended && showReason && !reason.trim()) {
      setError("Provide a suspension reason.");
      return;
    }
    if (nextSuspended && !showReason) {
      setShowReason(true);
      return;
    }

    setLoading(true);
    setError(null);
    try {
      const response = await fetch(`/api/admin/providers/capabilities/${capabilityId}/suspension`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          suspended: nextSuspended,
          reason: nextSuspended ? reason.trim() : null,
        }),
      });
      const data = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(data.error || "Could not update capability activation.");
      setShowReason(false);
      setReason("");
      router.refresh();
    } catch (nextError: any) {
      setError(nextError.message || "Could not update capability activation.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="space-y-2">
      {suspended ? (
        <Button
          size="sm"
          variant="confirm"
          disabled={loading}
          onClick={() => submit(false)}
        >
          {loading ? "Restoring…" : "Restore"}
        </Button>
      ) : (
        <Button
          size="sm"
          variant="destructive"
          disabled={loading}
          onClick={() => submit(true)}
        >
          {loading ? "Updating…" : showReason ? "Confirm Suspend" : "Suspend"}
        </Button>
      )}
      {showReason && !suspended && (
        <div className="flex items-center gap-2">
          <Input
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            placeholder="Suspension reason"
            className="max-w-[220px] text-xs"
            autoFocus
          />
          <Button
            size="sm"
            variant="ghost"
            onClick={() => {
              setShowReason(false);
              setError(null);
            }}
          >
            Cancel
          </Button>
        </div>
      )}
      {error && <p className="text-xs text-clay-alert">{error}</p>}
    </div>
  );
}
