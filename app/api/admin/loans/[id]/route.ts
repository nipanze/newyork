import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

const VALID_MODERATION_ACTIONS = ["cancel", "mark_review", "clear_review", "restore"] as const;
type ModerationAction = (typeof VALID_MODERATION_ACTIONS)[number];

export async function PATCH(request: Request, { params }: { params: Promise<{ id: string }> }) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { id } = await params;
  const body = await request.json().catch(() => null);
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }
  const { action, note } = body as { action?: string; note?: string };

  if (!action || !VALID_MODERATION_ACTIONS.includes(action as ModerationAction)) {
    return NextResponse.json(
      { error: `action must be one of: ${VALID_MODERATION_ACTIONS.join(", ")}` },
      { status: 400 }
    );
  }
  if (note !== undefined && (typeof note !== "string" || note.trim().length > 500)) {
    return NextResponse.json({ error: "note must be 500 characters or fewer." }, { status: 400 });
  }
  if (action === "mark_review" && !note?.trim()) {
    return NextResponse.json({ error: "A reason is required to flag a loan for review." }, { status: 400 });
  }

  const supabaseAdmin = createAdminClient();

  const { data: loan, error: fetchError } = await supabaseAdmin
    .from("loan_requests")
    .select("id, status, title, borrower_id, expires_at, admin_review_status, admin_review_note")
    .eq("id", id)
    .single();

  if (fetchError || !loan) {
    const missingReviewFields =
      fetchError?.code === "42703" ||
      /admin_review_status.*does not exist/i.test(fetchError?.message ?? "");
    return NextResponse.json(
      { error: missingReviewFields ? "Apply sql/patch_admin_moderation.sql before using review flags." : fetchError?.message ?? "Loan request not found." },
      { status: missingReviewFields ? 409 : fetchError ? 500 : 404 }
    );
  }

  const typedAction = action as ModerationAction;
  const update: Record<string, unknown> = {};
  if (typedAction === "cancel") {
    update.status = "cancelled";
    update.cancelled_at = new Date().toISOString();
  } else if (typedAction === "restore") {
    update.status = "active";
    update.cancelled_at = null;
    update.admin_review_status = "clear";
    update.admin_review_note = null;
    update.admin_reviewed_by = admin.user.id;
    update.admin_reviewed_at = new Date().toISOString();
    // If the loan has already expired or expires_at is empty, give it 30 days of active lifetime
    if (!loan.expires_at || new Date(loan.expires_at).getTime() <= Date.now()) {
      update.expires_at = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString();
    }
  } else if (typedAction === "mark_review") {
    update.admin_review_status = "review";
    update.admin_review_note = note!.trim();
    update.admin_reviewed_by = admin.user.id;
    update.admin_reviewed_at = new Date().toISOString();
  } else {
    update.admin_review_status = "clear";
    update.admin_review_note = null;
    update.admin_reviewed_by = admin.user.id;
    update.admin_reviewed_at = new Date().toISOString();
  }

  const { error: updateError } = await supabaseAdmin
    .from("loan_requests")
    .update(update)
    .eq("id", id);

  if (updateError) {
    return NextResponse.json({ error: updateError.message }, { status: 500 });
  }

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "loan_requests",
    entity_id: id,
    action: `dashboard_loan_${typedAction}`,
    description: note?.trim() || null,
    old_values: {
      status: loan.status,
      admin_review_status: loan.admin_review_status,
      admin_review_note: loan.admin_review_note,
    },
    new_values: update,
  });
  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });

  return NextResponse.json({
    ok: true,
    status: typedAction === "cancel" ? "cancelled" : typedAction === "restore" ? "active" : loan.status,
    reviewStatus: typedAction === "mark_review" ? "review" : "clear",
  });
}
