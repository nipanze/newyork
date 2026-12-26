import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";
import { validateSettingValue, type SettingValueType } from "@/lib/admin/setting-validation";

export async function PATCH(request: Request, { params }: { params: Promise<{ id: string }> }) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { id } = await params;
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!body || typeof body !== "object") {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }
  const { setting_value } = body as { setting_value?: string };

  if (typeof setting_value !== "string") {
    return NextResponse.json({ error: "setting_value must be a string." }, { status: 400 });
  }

  const supabaseAdmin = createAdminClient();
  const { data: current, error: readError } = await supabaseAdmin
    .from("system_settings")
    .select("setting_id, setting_value, setting_type")
    .eq("setting_id", id)
    .maybeSingle();

  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!current) return NextResponse.json({ error: "Setting not found." }, { status: 404 });

  const validationError = validateSettingValue(current.setting_type as SettingValueType, setting_value);
  if (validationError) return NextResponse.json({ error: validationError }, { status: 400 });

  const { error: updateError } = await supabaseAdmin
    .from("system_settings")
    .update({ setting_value })
    .eq("setting_id", id);

  if (updateError) {
    return NextResponse.json({ error: updateError.message }, { status: 500 });
  }

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "system_settings",
    entity_id: id,
    action: "dashboard_update_setting",
    old_values: { setting_value: current.setting_value },
    new_values: { setting_value },
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ ok: true });
}

export async function DELETE(_request: Request, { params }: { params: Promise<{ id: string }> }) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { id } = await params;
  const supabaseAdmin = createAdminClient();
  const { data: current, error: readError } = await supabaseAdmin
    .from("system_settings")
    .select("setting_id, setting_key, country, setting_value")
    .eq("setting_id", id)
    .maybeSingle();

  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!current) return NextResponse.json({ error: "Setting not found." }, { status: 404 });
  if (current.country === null) {
    return NextResponse.json({ error: "Global settings cannot be removed here." }, { status: 400 });
  }

  const { error: deleteError } = await supabaseAdmin
    .from("system_settings")
    .delete()
    .eq("setting_id", id);
  if (deleteError) return NextResponse.json({ error: deleteError.message }, { status: 500 });

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "system_settings",
    entity_id: id,
    action: "dashboard_remove_setting_override",
    old_values: current,
    new_values: { setting_key: current.setting_key, country: current.country, uses_global_default: true },
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ ok: true });
}
