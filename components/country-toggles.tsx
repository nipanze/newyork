"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";

export function CountryToggles({
  code,
  isActive,
  isLastActive = false,
}: {
  code: string;
  isActive: boolean;
  isLastActive?: boolean;
}) {
  const router = useRouter();
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function toggleActive() {
    setLoading(true);
    setError(null);
    try {
      const response = await fetch(`/api/admin/countries/${code}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ is_active: !isActive }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? "Could not update market.");
      router.refresh();
    } catch (error) {
      setError(error instanceof Error ? error.message : "Could not update market.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="space-y-1">
      <Button
        size="sm"
        variant={isActive ? "confirm" : "outline"}
        disabled={loading || (isActive && isLastActive)}
        title={
          isActive && isLastActive
            ? "At least one country must remain active for user login and registration."
            : undefined
        }
        onClick={toggleActive}
      >
        {loading ? "Updating…" : isActive ? "Active (Login & App)" : "Activate country"}
      </Button>
      {error ? <p role="alert" className="max-w-72 text-right text-xs text-clay-alert">{error}</p> : null}
    </div>
  );
}
