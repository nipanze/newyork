import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

export async function PATCH(
  request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { id } = await params;
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }

  const input = body as Record<string, unknown>;
  const updates: Record<string, unknown> = {};
  for (const key of ["identity_required", "phone_required", "provider_verification_required", "is_active"]) {
    if (input[key] !== undefined) {
      if (typeof input[key] !== "boolean") {
        return NextResponse.json({ error: `${key} must be a boolean.` }, { status: 400 });
      }
      updates[key] = input[key];
    }
  }

  if (input.required_evidence !== undefined) {
    if (
      !Array.isArray(input.required_evidence) ||
      input.required_evidence.some(
        (value) => typeof value !== "string" || !value.trim() || value.trim().length > 160
      )
    ) {
      return NextResponse.json(
        { error: "required_evidence must be a list of non-empty evidence keys (up to 160 characters each)." },
        { status: 400 }
      );
    }
    const evidenceKeys = [...new Set(input.required_evidence.map((value) => (value as string).trim()))];
    updates.required_evidence = evidenceKeys;
    updates.evidence_requirements = evidenceKeys;
  }

  if (input.expires_after_days !== undefined) {
    if (
      input.expires_after_days !== null &&
      (!Number.isSafeInteger(input.expires_after_days) || Number(input.expires_after_days) <= 0)
    ) {
      return NextResponse.json(
        { error: "expires_after_days must be a positive whole number or null." },
        { status: 400 }
      );
    }
    updates.expires_after_days = input.expires_after_days;
  }

  if (!Object.keys(updates).length) {
    return NextResponse.json({ error: "No verification requirement changes supplied." }, { status: 400 });
  }

  const supabaseAdmin = createAdminClient();
  const { data: before, error: readError } = await supabaseAdmin
    .from("verification_requirements")
    .select("*")
    .eq("id", id)
    .maybeSingle();
  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!before) return NextResponse.json({ error: "Verification requirement not found." }, { status: 404 });

  const { error: updateError } = await supabaseAdmin
    .from("verification_requirements")
    .update(updates)
    .eq("id", id);
  if (updateError) return NextResponse.json({ error: updateError.message }, { status: 500 });

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "verification_requirements",
    entity_id: id,
    action: "update_verification_requirement",
    old_values: before,
    new_values: updates,
  });
  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });

  return NextResponse.json({ success: true });
}
