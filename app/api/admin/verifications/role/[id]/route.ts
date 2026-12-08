import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

export async function PATCH(request: Request, { params }: { params: Promise<{ id: string }> }) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { id } = await params;
  const body = await request.json().catch(() => ({}));
  const { decision, rejection_reason, expires_at } = body as {
    decision?: "approve" | "reject" | "expire";
    rejection_reason?: string;
    expires_at?: string | null;
  };

  if (!decision || !["approve", "reject", "expire"].includes(decision)) {
    return NextResponse.json({ error: "decision must be 'approve', 'reject', or 'expire'." }, { status: 400 });
  }

  if (decision === "reject" && !rejection_reason?.trim()) {
    return NextResponse.json({ error: "A rejection reason is required when rejecting a role claim." }, { status: 400 });
  }

  const { data: submittedClaim, error: preflightError } = await admin.supabase
    .from("provider_role_qualification_claims")
    .select("id, status, evidence_object_path")
    .eq("id", id)
    .maybeSingle();
  if (preflightError) {
    return NextResponse.json({ error: preflightError.message }, { status: 500 });
  }
  if (!submittedClaim) {
    return NextResponse.json({ error: "Role qualification claim not found." }, { status: 404 });
  }
  if (submittedClaim.status !== "pending_review" || !submittedClaim.evidence_object_path) {
    return NextResponse.json(
      { error: "Role qualifications can be reviewed only after evidence is submitted." },
      { status: 409 }
    );
  }

  const { error: rpcError } = await admin.supabase.rpc("admin_review_provider_role_qualification", {
    p_claim_id: id,
    p_action: decision,
    p_reject_reason: rejection_reason?.trim() || null,
    p_expires_at: expires_at || null,
  });

  if (!rpcError) {
    return NextResponse.json({ success: true });
  }

  if (!["PGRST202", "42883"].includes(rpcError.code ?? "")) {
    const status =
      rpcError.code === "42501"
        ? 403
        : rpcError.code === "P0212"
          ? 404
          : rpcError.code === "22023"
            ? 409
            : 500;
    return NextResponse.json({ error: rpcError.message }, { status });
  }

  const supabaseAdmin = createAdminClient();
  const now = new Date().toISOString();

  const { data: claim, error: claimError } = await supabaseAdmin
    .from("provider_role_qualification_claims")
    .select("id, status")
    .eq("id", id)
    .maybeSingle();

  if (claimError) {
    return NextResponse.json({ error: claimError.message }, { status: 500 });
  }
  if (!claim) {
    return NextResponse.json({ error: "Role qualification claim not found." }, { status: 404 });
  }
  if (claim.status !== "pending_review") {
    return NextResponse.json(
      { error: "Only submitted qualification evidence can be reviewed." },
      { status: 409 }
    );
  }

  const { data: updatedClaim, error: updateError } = await supabaseAdmin
    .from("provider_role_qualification_claims")
    .update({
      status: decision === "approve" ? "verified" : decision === "reject" ? "rejected" : "expired",
      reject_reason: decision === "reject" ? rejection_reason?.trim() : null,
      expires_at: decision === "approve" ? expires_at ?? null : null,
      reviewed_by: admin.user.id,
      reviewed_at: now,
      updated_at: now,
    })
    .eq("id", id)
    .eq("status", "pending_review")
    .select("id")
    .maybeSingle();

  if (updateError) {
    return NextResponse.json({ error: updateError.message }, { status: 500 });
  }
  if (!updatedClaim) {
    return NextResponse.json(
      { error: "This claim changed while it was being reviewed. Refresh and try again." },
      { status: 409 }
    );
  }

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "provider_role_qualification_claim",
    entity_id: id,
    action: `review_role_claim_${decision}`,
    new_values: {
      decision,
      rejection_reason: rejection_reason || null,
      reviewed_at: now,
    },
  });
  if (auditError) {
    return NextResponse.json({ error: auditError.message }, { status: 500 });
  }

  return NextResponse.json({ success: true });
}
