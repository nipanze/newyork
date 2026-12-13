import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

export async function PATCH(request: Request) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!body || typeof body !== "object") {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }

  const values = body as Record<string, unknown>;
  const updates: Record<string, unknown> = {};
  for (const key of ["individual_allowance", "company_allowance"] as const) {
    if (values[key] !== undefined) {
      if (!Number.isInteger(values[key]) || Number(values[key]) < 0) {
        return NextResponse.json({ error: `${key} must be a non-negative integer.` }, { status: 400 });
      }
      updates[key] = Number(values[key]);
    }
  }
  for (const key of ["individual_plan", "company_plan"] as const) {
    if (values[key] !== undefined) {
      if (typeof values[key] !== "string" || !["free", "lender", "pro"].includes(values[key] as string)) {
        return NextResponse.json({ error: `${key} must be free, lender, or pro.` }, { status: 400 });
      }
      updates[key] = values[key];
    }
  }
  if (values.tier_costs !== undefined) {
    if (!values.tier_costs || typeof values.tier_costs !== "object" || Array.isArray(values.tier_costs)) {
      return NextResponse.json({ error: "tier_costs must be an object." }, { status: 400 });
    }
    const tierCosts = values.tier_costs as Record<string, unknown>;
    for (const tier of ["A", "B", "C"]) {
      if (!Object.prototype.hasOwnProperty.call(tierCosts, tier)
        || !Number.isInteger(tierCosts[tier])
        || Number(tierCosts[tier]) < 0) {
        return NextResponse.json({ error: `Tier ${tier} cost must be a non-negative integer.` }, { status: 400 });
      }
    }
    updates.tier_costs = tierCosts;
  }
  if (!Object.keys(updates).length) {
    return NextResponse.json({ error: "No fields to update." }, { status: 400 });
  }

  const supabaseAdmin = createAdminClient();
  const { data: before } = await supabaseAdmin
    .from("provider_activation_policy")
    .select("*")
    .eq("singleton", true)
    .maybeSingle();

  updates.updated_at = new Date().toISOString();
  updates.updated_by = admin.user.id;
  const { error } = await supabaseAdmin
    .from("provider_activation_policy")
    .upsert({ singleton: true, ...before, ...updates }, { onConflict: "singleton" });
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "provider_activation_policy",
    entity_id: "singleton",
    action: "update_provider_activation_policy",
    old_values: before,
    new_values: { singleton: true, ...updates },
  });
  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });

  return NextResponse.json({ success: true });
}
