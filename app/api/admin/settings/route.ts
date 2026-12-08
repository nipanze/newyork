import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";
import { validateSettingValue, type SettingValueType } from "@/lib/admin/setting-validation";

export async function POST(request: Request) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!body || typeof body !== "object") {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }

  const { setting_key, country, setting_value } = body as {
    setting_key?: string;
    country?: string;
    setting_value?: string;
  };
  if (!setting_key || !country || typeof setting_value !== "string") {
    return NextResponse.json(
      { error: "setting_key, country, and string setting_value are required." },
      { status: 400 }
    );
  }

  const supabaseAdmin = createAdminClient();
  const countryCode = country.toUpperCase();
  const { data: market, error: marketError } = await supabaseAdmin
    .from("countries")
    .select("code")
    .eq("code", countryCode)
    .maybeSingle();
  if (marketError) return NextResponse.json({ error: marketError.message }, { status: 500 });
  if (!market) return NextResponse.json({ error: "Market not found." }, { status: 404 });

  const { data: baseSetting, error: baseError } = await supabaseAdmin
    .from("system_settings")
    .select("setting_key, setting_type, setting_value")
    .eq("setting_key", setting_key)
    .is("country", null)
    .maybeSingle();
  if (baseError) return NextResponse.json({ error: baseError.message }, { status: 500 });
  if (!baseSetting) return NextResponse.json({ error: "Global setting not found." }, { status: 404 });

  const validationError = validateSettingValue(baseSetting.setting_type as SettingValueType, setting_value);
  if (validationError) return NextResponse.json({ error: validationError }, { status: 400 });

  const { data: existing, error: existingError } = await supabaseAdmin
    .from("system_settings")
    .select("setting_id")
    .eq("setting_key", setting_key)
    .eq("country", countryCode)
    .maybeSingle();
  if (existingError) return NextResponse.json({ error: existingError.message }, { status: 500 });
  if (existing) {
    return NextResponse.json(
      { error: "This market already has an override. Edit it in the settings list." },
      { status: 409 }
    );
  }

  const { data: created, error: insertError } = await supabaseAdmin
    .from("system_settings")
    .insert({
      setting_key,
      country: countryCode,
      setting_value,
      setting_type: baseSetting.setting_type,
    })
    .select("setting_id")
    .single();
  if (insertError) return NextResponse.json({ error: insertError.message }, { status: 500 });

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "system_settings",
    entity_id: created.setting_id,
    action: "dashboard_create_setting_override",
    old_values: { setting_value: baseSetting.setting_value },
    new_values: { setting_key, country: countryCode, setting_value },
  });
  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });

  return NextResponse.json({ ok: true, setting_id: created.setting_id });
}
