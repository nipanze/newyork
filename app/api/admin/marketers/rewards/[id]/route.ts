import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { REWARD_STATUS_OPTIONS } from "@/lib/admin/marketers";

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
  const payload = body as { status?: unknown; reason?: unknown };
  const status = String(payload.status ?? "");
  if (!REWARD_STATUS_OPTIONS.includes(status as any)) {
    return NextResponse.json({ error: "Invalid reward status." }, { status: 400 });
  }
  const reason = typeof payload.reason === "string" ? payload.reason.trim() : "";
  if (status === "rejected" && !reason) {
    return NextResponse.json({ error: "A reason is required to reject a reward." }, { status: 400 });
  }
  if (reason.length > 500) {
    return NextResponse.json({ error: "Reason must be 500 characters or fewer." }, { status: 400 });
  }

  const supabase = createAdminClient();
  const { data: before, error: readError } = await supabase.from("referral_rewards").select("*").eq("id", id).maybeSingle();
  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!before) return NextResponse.json({ error: "Reward not found." }, { status: 404 });
  const now = new Date().toISOString();
  const update: Record<string, unknown> = { status, updated_at: now };
  if (status === "rejected") update.reason = reason;
  if (status === "approved") {
    update.approved_at = now;
    update.approved_by = admin.user.id;
  }
  if (status === "rejected") {
    update.rejected_at = now;
    update.rejected_by = admin.user.id;
  }
  if (status === "paid") update.paid_at = now;

  const { error } = await supabase.from("referral_rewards").update(update).eq("id", id);
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  const { error: auditError } = await supabase.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "referral_rewards",
    entity_id: id,
    action: `dashboard_update_reward_status:${status}`,
    old_values: { status: before.status, reason: before.reason },
    new_values: update,
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ ok: true });
}
