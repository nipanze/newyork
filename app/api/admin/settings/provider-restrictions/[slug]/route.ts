import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

export async function PATCH(
  request: Request,
  { params }: { params: Promise<{ slug: string }> }
) {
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
  const { restricted, reason } = body as { restricted?: unknown; reason?: unknown };
  if (typeof restricted !== "boolean") {
    return NextResponse.json({ error: "restricted must be a boolean." }, { status: 400 });
  }
  if (reason !== undefined && reason !== null && typeof reason !== "string") {
    return NextResponse.json({ error: "reason must be text or null." }, { status: 400 });
  }

  const supabaseAdmin = createAdminClient();
  const { data: before } = await supabaseAdmin
    .from("provider_activation_restrictions")
    .select("category_slug, restricted, reason")
    .eq("category_slug", slug)
    .maybeSingle();

  const next = {
    category_slug: slug,
    restricted,
    reason: restricted ? (typeof reason === "string" ? reason.trim() || null : null) : null,
    updated_at: new Date().toISOString(),
    updated_by: admin.user.id,
  };
  const { error } = await supabaseAdmin
    .from("provider_activation_restrictions")
    .upsert(next, { onConflict: "category_slug" });
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "provider_activation_restrictions",
    entity_id: slug,
    action: "update_provider_activation_restriction",
    old_values: before,
    new_values: next,
  });
  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });

  return NextResponse.json({ success: true });
}
