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
  const body = await request.json().catch(() => ({}));
  const { suspended, reason } = body as {
    suspended?: boolean;
    reason?: string | null;
  };
  if (typeof suspended !== "boolean") {
    return NextResponse.json({ error: "suspended must be true or false." }, { status: 400 });
  }
  if (suspended && !reason?.trim()) {
    return NextResponse.json({ error: "A suspension reason is required." }, { status: 400 });
  }

  const { error: rpcError } = await admin.supabase.rpc(
    "admin_set_provider_capability_suspension",
    {
      p_capability_id: id,
      p_suspended: suspended,
      p_reason: suspended ? reason?.trim() : null,
    }
  );

  if (rpcError) {
    if (!["PGRST202", "42883"].includes(rpcError.code ?? "")) {
      return NextResponse.json({ error: rpcError.message }, { status: rpcError.code === "42501" ? 403 : 500 });
    }

    const supabaseAdmin = createAdminClient();
    const now = new Date().toISOString();
    const { data: capability } = await supabaseAdmin
      .from("provider_capabilities")
      .select("user_id")
      .eq("id", id)
      .maybeSingle();
    if (!capability) {
      return NextResponse.json({ error: "Provider capability not found." }, { status: 404 });
    }

    const { error: updateError } = await supabaseAdmin
      .from("provider_capabilities")
      .update({
        is_active: false,
        activation_status: suspended ? "suspended" : "inactive",
        suspended_at: suspended ? now : null,
        suspended_by: suspended ? admin.user.id : null,
        deactivated_at: suspended ? now : null,
        deactivation_reason: suspended ? reason?.trim() : null,
        activation_updated_at: now,
      })
      .eq("id", id);
    if (updateError) {
      return NextResponse.json({ error: updateError.message }, { status: 500 });
    }
  }

  return NextResponse.json({ success: true });
}
