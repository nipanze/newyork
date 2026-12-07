import { NextResponse } from "next/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { CAMPAIGN_STATUS_OPTIONS } from "@/lib/admin/marketers";
import { validateCampaignInput } from "@/lib/admin/campaign-validation";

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

  const record = body as Record<string, unknown>;
  const statusOnly = Object.keys(record).length === 1 && "status" in record;
  let update: Record<string, unknown>;
  if (statusOnly) {
    if (!CAMPAIGN_STATUS_OPTIONS.includes(record.status as (typeof CAMPAIGN_STATUS_OPTIONS)[number])) {
      return NextResponse.json({ error: "Invalid campaign status." }, { status: 400 });
    }
    update = { status: record.status };
  } else {
    const validated = validateCampaignInput(body);
    if (!validated.data) {
      return NextResponse.json({ error: validated.error }, { status: 400 });
    }
    update = validated.data;
  }

  const supabase = createAdminClient();
  const { data: before, error: readError } = await supabase
    .from("referral_campaigns")
    .select("*")
    .eq("id", id)
    .maybeSingle();
  if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
  if (!before) return NextResponse.json({ error: "Campaign not found." }, { status: 404 });

  if (!statusOnly && update.country) {
    const { data: country, error } = await supabase
      .from("countries")
      .select("code")
      .eq("code", update.country as string)
      .maybeSingle();
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
    if (!country) return NextResponse.json({ error: "Selected market does not exist." }, { status: 400 });
  }

  const { error } = await supabase
    .from("referral_campaigns")
    .update({ ...update, updated_at: new Date().toISOString() })
    .eq("id", id);
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  const { error: auditError } = await supabase.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "referral_campaigns",
    entity_id: id,
    action: statusOnly
      ? `dashboard_update_campaign_status:${String(update.status)}`
      : "dashboard_update_campaign",
    old_values: before,
    new_values: update,
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ ok: true });
}
