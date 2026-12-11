import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

export async function PATCH(request: Request) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const body = await request.json().catch(() => ({}));
  const { submission_id, decision, rejection_reason } = body as {
    submission_id?: string;
    decision?: "approve" | "reject";
    rejection_reason?: string;
  };

  if (!submission_id || !decision) {
    return NextResponse.json({ error: "submission_id and decision are required." }, { status: 400 });
  }

  if (decision !== "approve" && decision !== "reject") {
    return NextResponse.json({ error: "decision must be 'approve' or 'reject'." }, { status: 400 });
  }

  if (decision === "reject" && !rejection_reason?.trim()) {
    return NextResponse.json({ error: "A rejection reason is required when rejecting company verification." }, { status: 400 });
  }

  // Try the RPC first so notifications and capability activation stay transactional.
  const { error: rpcError } = await admin.supabase.rpc("admin_review_provider_company_document", {
    p_submission_id: submission_id,
    p_action: decision,
    p_reject_reason: rejection_reason?.trim() || null,
  });

  if (!rpcError) {
    return NextResponse.json({ success: true });
  }

  if (!["PGRST202", "42883", "42501"].includes(rpcError.code ?? "")) {
    const status =
      rpcError.code === "P0212"
        ? 404
        : rpcError.code === "P0204"
          ? 409
          : 500;
    return NextResponse.json({ error: rpcError.message }, { status });
  }

  // Fallback for deployments that have not applied the latest review RPC,
  // or where its SECURITY DEFINER permissions are not yet active.
  const supabaseAdmin = createAdminClient();
  const now = new Date().toISOString();

  const { data: submission, error: fetchError } = await supabaseAdmin
    .from("provider_company_verification_submissions")
    .select("id, user_id, category_slug, document_type, status")
    .eq("id", submission_id)
    .maybeSingle();

  if (fetchError) {
    return NextResponse.json({ error: fetchError.message }, { status: 500 });
  }
  if (!submission) {
    return NextResponse.json({ error: "Company document was not found." }, { status: 404 });
  }
  if (submission.status === "approved" || submission.status === "rejected") {
    return NextResponse.json(
      { error: "This company document has already been reviewed. Refresh and try again." },
      { status: 409 }
    );
  }

  const { data: updatedSubmission, error: updateError } = await supabaseAdmin
    .from("provider_company_verification_submissions")
    .update({
      status: decision === "approve" ? "approved" : "rejected",
      reject_reason: decision === "reject" ? rejection_reason?.trim() : null,
      reviewed_by: admin.user.id,
      reviewed_at: now,
      updated_at: now,
    })
    .eq("id", submission_id)
    .eq("status", "pending")
    .select("id")
    .maybeSingle();

  if (updateError) {
    return NextResponse.json({ error: updateError.message }, { status: 500 });
  }
  if (!updatedSubmission) {
    return NextResponse.json(
      { error: "This company document changed while it was being reviewed. Refresh and try again." },
      { status: 409 }
    );
  }

  let allApproved = false;
  if (decision === "approve") {
    const { data: approvedDocuments } = await supabaseAdmin
      .from("provider_company_verification_submissions")
      .select("document_type")
      .eq("user_id", submission.user_id)
      .eq("status", "approved")
      .in("document_type", ["business_registration", "business_licence"]);

    const documentTypes = new Set(
      (approvedDocuments ?? []).map((document) => document.document_type)
    );
    allApproved =
      documentTypes.has("business_registration") &&
      documentTypes.has("business_licence");

    if (allApproved) {
      await supabaseAdmin
        .from("provider_capabilities")
        .update({
          verification_level: "provider_verified",
          verified_by: admin.user.id,
          verified_at: now,
          activation_status: "verified",
          activation_updated_at: now,
        })
        .eq("user_id", submission.user_id)
        .eq("identity_type", "company");
    }
  } else {
    const { data: approvedDocuments } = await supabaseAdmin
      .from("provider_company_verification_submissions")
      .select("document_type")
      .eq("user_id", submission.user_id)
      .eq("status", "approved")
      .in("document_type", ["business_registration", "business_licence"]);

    const documentTypes = new Set(
      (approvedDocuments ?? []).map((document) => document.document_type)
    );
    allApproved =
      documentTypes.has("business_registration") &&
      documentTypes.has("business_licence");

    if (!allApproved) {
      await supabaseAdmin
        .from("provider_capabilities")
        .update({
          verification_level: "self_declared",
          verified_by: null,
          verified_at: null,
        })
        .eq("user_id", submission.user_id)
        .eq("identity_type", "company");
    }
  }

  const documentLabel =
    submission.document_type === "business_registration"
      ? "Business registration certificate"
      : submission.document_type === "business_licence"
        ? "Licences or authorization documents"
        : "Company verification document";

  const notificationTitle =
    decision === "approve"
      ? allApproved
        ? "Company verification approved"
        : "Company document approved"
      : "Company document rejected";
  const notificationBody =
    decision === "approve"
      ? allApproved
        ? `${documentLabel} approved. All required company documents are verified; services are ready for activation.`
        : `${documentLabel} was approved. Approve both registration and licence to complete company verification.`
      : `${documentLabel} was rejected${rejection_reason?.trim() ? `: ${rejection_reason.trim().slice(0, 180)}` : "."}`;

  await supabaseAdmin.from("notifications").insert({
    user_id: submission.user_id,
    type: "system",
    title: notificationTitle,
    body: notificationBody,
    data: {
      kind:
        decision === "approve"
          ? "provider_company_document_approved"
          : "provider_company_document_rejected",
      category_slug: submission.category_slug,
      document_type: submission.document_type,
      submission_id: submission.id,
      all_approved: allApproved,
      reject_reason: decision === "reject" ? rejection_reason?.trim() : null,
    },
  });

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "provider_company_verification",
    action: `review_company_document_${decision}`,
    new_values: {
      submission_id,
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
