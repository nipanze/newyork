import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

export async function PATCH(request: Request, { params }: { params: Promise<{ code: string }> }) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { code } = await params;
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!body || typeof body !== "object") {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }
  const { is_active, forex_enabled } = body as { is_active?: boolean; forex_enabled?: boolean };

  if (
    (is_active !== undefined && typeof is_active !== "boolean") ||
    (forex_enabled !== undefined && typeof forex_enabled !== "boolean")
  ) {
    return NextResponse.json({ error: "Market toggles must be boolean values." }, { status: 400 });
  }

  const update: Record<string, unknown> = {};
  if (is_active !== undefined) update.is_active = is_active;
  if (forex_enabled !== undefined) update.forex_enabled = forex_enabled;

  if (Object.keys(update).length === 0) {
    return NextResponse.json({ error: "No changes supplied." }, { status: 400 });
  }

  const supabaseAdmin = createAdminClient();
  const { data: current, error: readError } = await supabaseAdmin
    .from("countries")
    .select("code, is_active, forex_enabled")
    .eq("code", code.toUpperCase())
    .maybeSingle();
  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!current) return NextResponse.json({ error: "Market not found." }, { status: 404 });

  if (is_active === false && current.is_active) {
    const { count: otherActiveCount, error: countError } = await supabaseAdmin
      .from("countries")
      .select("code", { count: "exact", head: true })
      .eq("is_active", true)
      .neq("code", current.code);

    if (countError) return NextResponse.json({ error: countError.message }, { status: 500 });
    if ((otherActiveCount ?? 0) === 0) {
      return NextResponse.json(
        { error: "At least one country must remain active for user login and registration." },
        { status: 409 }
      );
    }
  }

  const { error } = await supabaseAdmin.from("countries").update(update).eq("code", code.toUpperCase());

  if (error) {
    // forex_enabled will 500 here until the Stage 4.7 migration adds the
    // column — surfaced as a normal error rather than a crash.
    return NextResponse.json({ error: error.message }, { status: 500 });
  }

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "countries",
    entity_id: null,
    action: `dashboard_toggle_country:${current.code}`,
    old_values: {
      code: current.code,
      is_active: current.is_active,
      forex_enabled: current.forex_enabled,
    },
    new_values: { code: current.code, ...update },
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ ok: true });
}
