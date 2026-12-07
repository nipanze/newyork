import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { PAYOUT_STATUS_OPTIONS } from "@/lib/admin/marketers";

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
  if (!PAYOUT_STATUS_OPTIONS.includes(status as any)) {
    return NextResponse.json({ error: "Invalid payout status." }, { status: 400 });
  }
  const reason = typeof payload.reason === "string" ? payload.reason.trim() : "";
  if (status === "failed" && !reason) {
    return NextResponse.json({ error: "A failure reason is required." }, { status: 400 });
  }
  if (reason.length > 500) {
    return NextResponse.json({ error: "Reason must be 500 characters or fewer." }, { status: 400 });
  }

  const supabase = createAdminClient();
  const { data: before, error: readError } = await supabase.from("referral_payouts").select("*").eq("id", id).maybeSingle();
  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!before) return NextResponse.json({ error: "Payout not found." }, { status: 404 });
  const now = new Date().toISOString();
  const update: Record<string, unknown> = { status, updated_at: now };
  if (status === "failed") update.failure_reason = reason;
  if (status === "approved") {
    update.approved_at = now;
    update.approved_by = admin.user.id;
  }
  if (status === "paid") update.completed_at = now;

  const { error } = await supabase.from("referral_payouts").update(update).eq("id", id);
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  const { error: auditError } = await supabase.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "referral_payouts",
    entity_id: id,
    action: `dashboard_update_payout_status:${status}`,
    old_values: { status: before.status, failure_reason: before.failure_reason },
    new_values: update,
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ ok: true });
}
