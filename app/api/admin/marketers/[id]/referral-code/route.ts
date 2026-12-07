import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { requireAdmin } from "@/lib/supabase/require-admin";

export async function POST(request: Request, { params }: { params: Promise<{ id: string }> }) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { id } = await params;
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!body || typeof body !== "object" || typeof (body as { confirm_code?: unknown }).confirm_code !== "string") {
    return NextResponse.json({ error: "Current referral code confirmation is required." }, { status: 400 });
  }

  const supabase = createAdminClient();
  const { data: marketer, error: readError } = await supabase
    .from("referral_marketers")
    .select("id, referral_code")
    .eq("id", id)
    .maybeSingle();
  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!marketer) return NextResponse.json({ error: "Marketer not found." }, { status: 404 });

  if ((body as { confirm_code: string }).confirm_code.trim() !== marketer.referral_code) {
    return NextResponse.json({ error: "Entered code does not match the current referral code." }, { status: 400 });
  }

  const { data, error } = await supabase.rpc("admin_regenerate_marketer_referral_code", {
    p_marketer_id: id,
  });
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  const result = Array.isArray(data) ? data[0] : data;
  if (!result?.new_code) {
    return NextResponse.json({ error: "The database did not return a new referral code." }, { status: 500 });
  }

  const { error: auditError } = await supabase.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "referral_marketers",
    entity_id: id,
    action: "dashboard_regenerate_referral_code",
    old_values: { referral_code: result.old_code },
    new_values: { referral_code: result.new_code },
  });
  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });

  return NextResponse.json({ ok: true, referral_code: result.new_code });
}
