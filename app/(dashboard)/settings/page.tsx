import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { SettingRow } from "@/components/setting-row";
import { SettingOverrideForm } from "@/components/setting-override-form";
import { ArrowRight, ShieldCheck, Tags } from "lucide-react";
import type { SettingValueType } from "@/lib/admin/setting-validation";

export const dynamic = "force-dynamic";

export default async function SettingsPage() {
  const supabase = await createClient();

  const [{ data: settings, error: settingsError }, { data: countries, error: countriesError }] =
    await Promise.all([
      supabase
        .from("system_settings")
        .select("setting_id, setting_key, country, setting_value, setting_type, category, description")
        .order("category")
        .order("setting_key"),
      supabase.from("countries").select("code, name").order("name"),
    ]);

  if (settingsError) throw new Error(`Could not load system settings: ${settingsError.message}`);
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);

  const grouped = new Map<string, typeof settings>();
  for (const s of settings ?? []) {
    const key = s.category ?? "general";
    grouped.set(key, [...(grouped.get(key) ?? []), s]);
  }

  return (
    <>
      <Header title="Settings" description="Global defaults and per-market overrides (system_settings)" />
      <main className="flex-1 space-y-4 overflow-y-auto p-6">
        <div className="grid gap-3 md:grid-cols-2">
          <Link href="/categories" className="block">
            <Card className="h-full border-l-4 border-l-amber-signal bg-white transition-colors hover:border-ink-400">
              <CardContent className="flex items-center justify-between p-4">
                <div className="flex items-center gap-3">
                  <div className="rounded-md bg-amber-signal-soft p-2 text-ink-900">
                    <Tags className="h-5 w-5" />
                  </div>
                  <div>
                    <h3 className="text-sm font-semibold text-ink-900">Manage Categories</h3>
                    <p className="text-xs text-ink-500">
                      Configure request, loan, and Forex categories.
                    </p>
                  </div>
                </div>
                <ArrowRight className="h-4 w-4 text-ink-400" />
              </CardContent>
            </Card>
          </Link>
          <Link href="/settings/capabilities" className="block">
            <Card className="h-full border-l-4 border-l-ink-400 bg-white transition-colors hover:border-ink-600">
              <CardContent className="flex items-center justify-between p-4">
                <div className="flex items-center gap-3">
                  <div className="rounded-md bg-paper-200 p-2 text-ink-900">
                    <ShieldCheck className="h-5 w-5" />
                  </div>
                  <div>
                    <h3 className="text-sm font-semibold text-ink-900">
                      Capability & Verification Policies
                    </h3>
                    <p className="text-xs text-ink-500">
                      Review provider capability rules and verification requirements.
                    </p>
                  </div>
                </div>
                <ArrowRight className="h-4 w-4 text-ink-400" />
              </CardContent>
            </Card>
          </Link>
        </div>
        <Card>
          <CardHeader>
            <CardTitle>Create a market override</CardTitle>
          </CardHeader>
          <CardContent>
            <SettingOverrideForm
              settings={(settings ?? [])
                .filter((setting) => setting.country === null)
                .map((setting) => ({
                  setting_key: setting.setting_key,
                  setting_value: setting.setting_value,
                  setting_type: setting.setting_type as SettingValueType,
                  description: setting.description,
                }))}
              countries={countries ?? []}
            />
          </CardContent>
        </Card>
        {[...grouped.entries()].map(([category, rows]) => (
          <Card key={category}>
            <CardHeader>
              <CardTitle className="capitalize">{category}</CardTitle>
            </CardHeader>
            <CardContent className="p-0">
              {rows?.map((row) => (
                <SettingRow
                  key={row.setting_id}
                  id={row.setting_id}
                  settingKey={row.setting_key}
                  country={row.country}
                  value={row.setting_value}
                  category={row.category}
                  description={row.description}
                  settingType={row.setting_type as SettingValueType}
                />
              ))}
            </CardContent>
          </Card>
        ))}
        {!settings?.length && (
          <p className="text-sm text-ink-500">No system settings found.</p>
        )}
      </main>
    </>
  );
}
