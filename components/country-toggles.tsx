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
  forexEnabled: boolean;
  isLastActive?: boolean;
}) {
  const router = useRouter();
  const [loadingKey, setLoadingKey] = useState<"market" | "forex" | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function toggle(
    payload: { is_active?: boolean; forex_enabled?: boolean },
    key: "market" | "forex"
  ) {
    setLoadingKey(key);
    setError(null);
    try {
      const response = await fetch(`/api/admin/countries/${code}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update market.");
      router.refresh();
    } catch (error) {
      setError(error instanceof Error ? error.message : "Could not update market.");
    } finally {
      setLoadingKey(null);
    }
  }

  return (
    <div className="space-y-1">
      <div className="flex flex-wrap gap-2">
        <Button
          size="sm"
          variant={isActive ? "confirm" : "outline"}
          disabled={loadingKey !== null || (isActive && isLastActive)}
          title={
            isActive && isLastActive
              ? "At least one country must remain active for user login and registration."
              : undefined
          }
          onClick={() => toggle({ is_active: !isActive }, "market")}
        >
          {loadingKey === "market" ? "Updating…" : isActive ? "Login & app on" : "Enable market"}
        </Button>
        <Button
          size="sm"
          variant={forexEnabled ? "confirm" : "outline"}
          disabled={loadingKey !== null}
          onClick={() => toggle({ forex_enabled: !forexEnabled }, "forex")}
        >
          {loadingKey === "forex" ? "Updating…" : forexEnabled ? "Forex on" : "Enable Forex"}
        </Button>
      </div>
      {error ? <p role="alert" className="max-w-72 text-right text-xs text-clay-alert">{error}</p> : null}
    </div>
  );
}
