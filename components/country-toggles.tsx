"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";

export function CountryToggles({
  code,
  isActive,
  forexEnabled,
  isLastActive = false,
}: {
  code: string;
  isActive: boolean;
  forexEnabled?: boolean;
  isLastActive?: boolean;
}) {
  const router = useRouter();
  const [loading, setLoading] = useState<"active" | "forex" | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function toggle(field: "is_active" | "forex_enabled", current: boolean | undefined, kind: "active" | "forex") {
    setLoading(kind);
    setError(null);
    try {
      const response = await fetch(`/api/admin/countries/${code}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ [field]: !current }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? "Could not update market.");
      router.refresh();
    } catch (error) {
      setError(error instanceof Error ? error.message : "Could not update market.");
    } finally {
      setLoading(null);
    }
  }

  return (
    <div className="space-y-1">
      <div className="flex gap-2">
        <Button
          size="sm"
          variant={isActive ? "confirm" : "outline"}
          disabled={loading !== null || (isActive && isLastActive)}
          title={
            isActive && isLastActive
              ? "At least one country must remain active for user login and registration."
              : undefined
          }
          onClick={() => toggle("is_active", isActive, "active")}
        >
          {loading === "active" ? "Updating…" : isActive ? "Active (Login & App)" : "Activate country"}
        </Button>
        <Button
          size="sm"
          variant={forexEnabled ? "confirm" : "outline"}
          disabled={loading !== null}
          onClick={() => toggle("forex_enabled", forexEnabled, "forex")}
        >
          {loading === "forex" ? "Updating…" : forexEnabled ? "Forex live" : "Activate forex"}
        </Button>
      </div>
      {error ? <p role="alert" className="max-w-72 text-right text-xs text-rose-600">{error}</p> : null}
    </div>
  );
}
