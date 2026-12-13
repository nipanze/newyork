"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";

export function ProviderCategoryRestrictionEditor({
  slug,
  initialRestricted,
  initialReason,
}: {
  slug: string;
  initialRestricted: boolean;
  initialReason: string | null;
}) {
  const router = useRouter();
  const [restricted, setRestricted] = useState(initialRestricted);
  const [reason, setReason] = useState(initialReason ?? "");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function save() {
    setLoading(true);
    setError(null);
    try {
      const res = await fetch(`/api/admin/settings/provider-restrictions/${encodeURIComponent(slug)}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ restricted, reason: reason.trim() || null }),
      });
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error || "Could not update category restriction.");
      router.refresh();
    } catch (nextError) {
      setError(nextError instanceof Error ? nextError.message : "Could not update category restriction.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="flex items-center gap-2">
      <Button
        size="sm"
        variant={restricted ? "destructive" : "outline"}
        disabled={loading}
        onClick={() => setRestricted((value) => !value)}
      >
        {restricted ? "Restricted" : "Allowed"}
      </Button>
      {restricted && (
        <Input
          value={reason}
          onChange={(event) => setReason(event.target.value)}
          placeholder="Restriction reason"
          className="h-8 max-w-[220px] text-xs"
        />
      )}
      <Button size="sm" variant="ghost" onClick={save} disabled={loading}>
        Save
      </Button>
      {error && <span role="alert" className="text-xs text-clay-alert">{error}</span>}
    </div>
  );
}
