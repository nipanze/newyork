import { NextResponse } from "next/server";
import { CAMPAIGN_STATUS_OPTIONS } from "@/lib/admin/marketers";
import { validateCampaignInput } from "@/lib/admin/campaign-validation";
import { createAdminClient } from "@/lib/supabase/admin";
import { requireAdmin } from "@/lib/supabase/require-admin";

export async function POST(request: Request) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  const validated = validateCampaignInput(body);
  if (!validated.data) {
    return NextResponse.json({ error: validated.error }, { status: 400 });
  }

  const supabase = createAdminClient();
  if (validated.data.country) {
    const { data: country, error } = await supabase
      .from("countries")
      .select("code")
      .eq("code", validated.data.country)
      .maybeSingle();
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
    if (!country) return NextResponse.json({ error: "Selected market does not exist." }, { status: 400 });
  }

  const { data: campaign, error } = await supabase
    .from("referral_campaigns")
    .insert({ ...validated.data, created_by: admin.user.id })
    .select("id")
    .single();
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  const { error: auditError } = await supabase.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "referral_campaigns",
    entity_id: campaign.id,
    action: "dashboard_create_campaign",
    new_values: validated.data,
  });
  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });

  return NextResponse.json({ ok: true, id: campaign.id }, { status: 201 });
}
