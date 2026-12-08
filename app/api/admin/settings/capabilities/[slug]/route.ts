import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

export async function PATCH(request: Request, { params }: { params: Promise<{ slug: string }> }) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { slug } = await params;
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!body || typeof body !== "object") {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }
  const { verification_policy, is_active } = body as {
    verification_policy?: unknown;
    is_active?: unknown;
  };

  const supabaseAdmin = createAdminClient();
  const updates: Record<string, unknown> = {};

  if (verification_policy !== undefined) {
    if (
      typeof verification_policy !== "string" ||
      !["open", "optional_proof", "required_proof"].includes(verification_policy)
    ) {
      return NextResponse.json({ error: "Invalid verification policy." }, { status: 400 });
    }
    updates.verification_policy = verification_policy;
  }

  if (is_active !== undefined && typeof is_active !== "boolean") {
    return NextResponse.json({ error: "is_active must be a boolean." }, { status: 400 });
  }
  if (typeof is_active === "boolean") {
    updates.is_active = is_active;
  }

  if (Object.keys(updates).length === 0) {
    return NextResponse.json({ error: "No fields to update." }, { status: 400 });
  }

  const { data: before, error: readError } = await supabaseAdmin
    .from("need_capabilities")
    .select("slug, verification_policy, is_active")
    .eq("slug", slug)
    .maybeSingle();
  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!before) return NextResponse.json({ error: "Capability not found." }, { status: 404 });

  const { error } = await supabaseAdmin
    .from("need_capabilities")
    .update(updates)
    .eq("slug", slug);

  if (error) {
    return NextResponse.json({ error: error.message }, { status: 500 });
  }

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "need_capabilities",
    entity_id: null,
    action: "update_capability_policy",
    old_values: before,
    new_values: { slug, ...updates },
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ success: true });
}

