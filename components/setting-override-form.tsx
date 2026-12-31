"use client";

import { useMemo, useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";
import { getCountryFlag } from "@/lib/country-flags";
import { validateSettingValue, type SettingValueType } from "@/lib/admin/setting-validation";

type GlobalSetting = {
  setting_key: string;
  setting_value: string | null;
  setting_type: SettingValueType;
  description: string | null;
};

export function SettingOverrideForm({
  settings,
  countries,
}: {
  settings: GlobalSetting[];
  countries: { code: string; name: string }[];
}) {
  const router = useRouter();
  const [settingKey, setSettingKey] = useState(settings[0]?.setting_key ?? "");
  const [country, setCountry] = useState("");
  const [value, setValue] = useState(settings[0]?.setting_value ?? "");
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState<string | null>(null);

  const selected = useMemo(
    () => settings.find((setting) => setting.setting_key === settingKey),
    [settings, settingKey]
  );

  function chooseSetting(key: string) {
    setSettingKey(key);
    setValue(settings.find((setting) => setting.setting_key === key)?.setting_value ?? "");
  }

  async function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selected || !country) return;
    const validationError = validateSettingValue(selected.setting_type, value);
    if (validationError) {
      setMessage(validationError);
      return;
    }

    setSaving(true);
    setMessage(null);
    try {
      const response = await fetch("/api/admin/settings", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ setting_key: settingKey, country, setting_value: value }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? "Could not create override.");
      setMessage("Market override created.");
      router.refresh();
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Could not create override.");
    } finally {
      setSaving(false);
    }
  }

  return (
    <form onSubmit={submit} className="flex flex-wrap items-end gap-3 rounded-md border border-paper-200 bg-paper-50 p-4">
      <label className="grid gap-1 text-xs font-medium text-ink-700">
        Global setting
        <select
          value={settingKey}
          onChange={(event) => chooseSetting(event.target.value)}
          className="h-9 min-w-56 rounded-md border border-paper-300 bg-white px-3 text-sm"
          required
        >
          {settings.map((setting) => (
            <option key={setting.setting_key} value={setting.setting_key}>
              {setting.setting_key} ({setting.setting_type})
            </option>
          ))}
        </select>
      </label>
      <label className="grid gap-1 text-xs font-medium text-ink-700">
        Market
        <select
          value={country}
          onChange={(event) => setCountry(event.target.value)}
          className="h-9 min-w-48 rounded-md border border-paper-300 bg-white px-3 text-sm"
          required
        >
          <option value="">Select a market</option>
          {countries.map((item) => (
            <option key={item.code} value={item.code}>
              {getCountryFlag(item.code)} {item.name} ({item.code})
            </option>
          ))}
        </select>
      </label>
      <label className="grid min-w-56 flex-1 gap-1 text-xs font-medium text-ink-700">
        Override value
        {selected?.setting_type === "boolean" ? (
          <select
            value={value}
            onChange={(event) => { setValue(event.target.value); setMessage(null); }}
            className="h-9 rounded-md border border-paper-300 bg-white px-3 text-sm"
          >
            <option value="true">true</option>
            <option value="false">false</option>
          </select>
        ) : selected?.setting_type === "json" ? (
          <textarea
            value={value}
            onChange={(event) => { setValue(event.target.value); setMessage(null); }}
            rows={2}
            className="rounded-md border border-paper-300 bg-white px-3 py-2 font-mono text-xs"
          />
        ) : (
          <input
            type={selected?.setting_type === "number" ? "number" : "text"}
            value={value}
            onChange={(event) => { setValue(event.target.value); setMessage(null); }}
            className="h-9 rounded-md border border-paper-300 bg-white px-3 text-sm"
          />
        )}
      </label>
      <Button type="submit" size="sm" disabled={saving || !settings.length || !country}>
        {saving ? "Creating…" : "Create override"}
      </Button>
      {selected?.description ? (
        <p className="w-full text-xs text-ink-500">{selected.description}</p>
      ) : null}
      {message ? <p role="status" className="w-full text-xs text-ink-600">{message}</p> : null}
    </form>
  );
}
