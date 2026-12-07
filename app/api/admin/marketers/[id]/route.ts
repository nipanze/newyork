import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { MARKETER_STATUS_OPTIONS } from "@/lib/admin/marketers";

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

  const payload = body as { status?: unknown; default_campaign_id?: unknown };
  const update: Record<string, unknown> = {};
  if (payload.status !== undefined) {
    if (!MARKETER_STATUS_OPTIONS.includes(payload.status as (typeof MARKETER_STATUS_OPTIONS)[number])) {
      return NextResponse.json({ error: "Invalid marketer status." }, { status: 400 });
    }
    update.status = payload.status;
    if (payload.status === "active") {
      update.risk_status = "clear";
      update.risk_reason = null;
    } else if (payload.status === "under_review") {
      update.risk_status = "review";
    }
  }
  if ("default_campaign_id" in payload) {
    if (payload.default_campaign_id !== null && typeof payload.default_campaign_id !== "string") {
      return NextResponse.json({ error: "default_campaign_id must be a campaign ID or null." }, { status: 400 });
    }
    update.default_campaign_id = payload.default_campaign_id;
  }
  if (!Object.keys(update).length) {
    return NextResponse.json({ error: "No changes supplied." }, { status: 400 });
  }

  const supabase = createAdminClient();
  const { data: before, error: readError } = await supabase
    .from("referral_marketers")
    .select("*")
    .eq("id", id)
    .maybeSingle();
  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!before) return NextResponse.json({ error: "Marketer not found." }, { status: 404 });

  if (update.default_campaign_id) {
    const { data: campaign, error: campaignError } = await supabase
      .from("referral_campaigns")
      .select("id")
      .eq("id", update.default_campaign_id as string)
      .maybeSingle();
    if (campaignError) return NextResponse.json({ error: campaignError.message }, { status: 500 });
    if (!campaign) return NextResponse.json({ error: "Campaign not found." }, { status: 404 });
  }

  update.updated_at = new Date().toISOString();
  if (payload.status !== undefined) update.last_activity_at = update.updated_at;
  const { error } = await supabase
    .from("referral_marketers")
    .update(update)
    .eq("id", id);

  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  const status = typeof payload.status === "string" ? payload.status : null;
  const { error: auditError } = await supabase.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "referral_marketers",
    entity_id: id,
    action: status ? `dashboard_update_marketer:${status}` : "dashboard_assign_marketer_campaign",
    old_values: {
      status: before.status,
      default_campaign_id: before.default_campaign_id,
      risk_status: before.risk_status,
    },
    new_values: update,
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ ok: true });
}
