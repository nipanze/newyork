"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";
import { validateSettingValue, type SettingValueType } from "@/lib/admin/setting-validation";

export function SettingRow({
  id,
  settingKey,
  country,
  value,
  category,
  description,
  settingType,
}: {
  id: string;
  settingKey: string;
  country: string | null;
  value: string | null;
  category: string | null;
  description: string | null;
  settingType: SettingValueType;
}) {
  const router = useRouter();
  const [draft, setDraft] = useState(value ?? "");
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState<string | null>(null);

  const dirty = draft !== (value ?? "");
  const validationError = validateSettingValue(settingType, draft);

  async function removeOverride() {
    setSaving(true);
    setMessage(null);
    try {
      const response = await fetch(`/api/admin/settings/${id}`, { method: "DELETE" });
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? "Could not remove market override.");
      router.refresh();
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Could not remove market override.");
    } finally {
      setSaving(false);
    }
  }

  async function save() {
    if (validationError) {
      setMessage(validationError);
      return;
    }

    setSaving(true);
    setMessage(null);
    try {
      const response = await fetch(`/api/admin/settings/${id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ setting_value: draft }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? "Could not save setting.");
      router.refresh();
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Could not save setting.");
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="flex flex-wrap items-center justify-between gap-4 border-b border-paper-200 px-4 py-3 last:border-0">
      <div className="min-w-0">
        <p className="truncate font-medium text-ink-900">{settingKey}</p>
        <p className="text-xs text-ink-500">
          {country ? `Override — ${country}` : "Global default"}
          {category ? ` · ${category}` : ""}
        </p>
        {description ? <p className="mt-1 text-xs text-ink-500">{description}</p> : null}
      </div>
      <div className="min-w-64 flex-1 space-y-1">
        <div className="flex items-center gap-2">
          {settingType === "boolean" ? (
            <select
              value={draft}
              onChange={(event) => { setDraft(event.target.value); setMessage(null); }}
              className="h-9 min-w-40 rounded-md border border-paper-300 bg-white px-3 text-sm text-ink-900"
            >
              <option value="true">true</option>
              <option value="false">false</option>
            </select>
          ) : settingType === "json" ? (
            <textarea
              value={draft}
              onChange={(event) => { setDraft(event.target.value); setMessage(null); }}
              rows={3}
              className="min-h-20 min-w-64 flex-1 rounded-md border border-paper-300 bg-white px-3 py-2 font-mono text-xs text-ink-900"
            />
          ) : (
            <Input
              type={settingType === "number" ? "number" : "text"}
              value={draft}
              onChange={(event) => { setDraft(event.target.value); setMessage(null); }}
              className="min-w-40 font-tabular"
            />
          )}
          <Button size="sm" disabled={!dirty || saving || !!validationError} onClick={save}>
            {saving ? "Saving…" : "Save"}
          </Button>
          {country ? (
            <Button
              size="sm"
              variant="outline"
              disabled={saving}
              onClick={removeOverride}
              title="Remove this market override and use the global default."
            >
              Remove override
            </Button>
          ) : null}
        </div>
        {message || (dirty ? validationError : null) ? (
          <p className="text-xs text-clay-alert">{message ?? validationError}</p>
        ) : null}
      </div>
    </div>
  );
}
