"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";

type ModerationAction = "cancel" | "mark_review" | "clear_review" | "restore";

export function ForexModerationActions({
  requestId,
  currentStatus,
  currentReviewStatus,
}: {
  requestId: string;
  currentStatus: string;
  currentReviewStatus: string;
}) {
  const router = useRouter();
  const [loading, setLoading] = useState<ModerationAction | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function moderate(action: ModerationAction) {
    let note: string | undefined;
    if (action === "cancel" && !confirm("Are you sure you want to cancel this forex request?")) {
      return;
    }
    if (action === "restore" && !confirm("Restore this forex request back to active status?")) {
      return;
    }
    if (action === "mark_review") {
      const enteredNote = prompt("Why should this forex request be reviewed?");
      if (enteredNote === null) return;
      note = enteredNote.trim();
      if (!note) {
        setError("Enter a reason to flag this forex request for review.");
        return;
      }
    }

    setLoading(action);
    setError(null);
    try {
      const res = await fetch(`/api/admin/forex/${requestId}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action, note }),
      });
      setLoading(null);
      if (!res.ok) {
        const body = await res.json().catch(() => ({}));
        setError(body.error ?? "Action failed.");
        return;
      }
      router.refresh();
    } catch (e) {
      setLoading(null);
      setError(e instanceof Error ? e.message : "Network error");
    }
  }

  const isCancelled = currentStatus === "cancelled";
  const isFlagged = currentReviewStatus === "review";

  return (
    <div className="space-y-3">
      <p className="text-xs font-medium uppercase tracking-wide text-ink-500">
        Moderation controls
      </p>
      <div className="flex flex-wrap gap-2">
        {isCancelled ? (
          <Button
            size="sm"
            variant="confirm"
            disabled={!!loading}
            onClick={() => moderate("restore")}
          >
            {loading === "restore" ? "Restoring…" : "Restore request to active"}
          </Button>
        ) : (
          <>
            <Button
              size="sm"
              variant="destructive"
              disabled={!!loading}
              onClick={() => moderate("cancel")}
            >
              {loading === "cancel" ? "Cancelling…" : "Cancel request"}
            </Button>
            <Button
              size="sm"
              variant={isFlagged ? "confirm" : "signal"}
              disabled={!!loading}
              onClick={() => moderate(isFlagged ? "clear_review" : "mark_review")}
            >
              {loading === "mark_review"
                ? "Flagging…"
                : loading === "clear_review"
                  ? "Clearing…"
                  : isFlagged
                    ? "Clear review flag"
                    : "Flag for review"}
            </Button>
          </>
        )}
      </div>
      <p className="text-xs text-ink-500">
        Cancel and restore control request visibility. Review flags are internal metadata. All
        moderation events are written to the audit log.
      </p>
      {error && <p className="text-xs text-clay-alert">{error}</p>}
    </div>
  );
}
