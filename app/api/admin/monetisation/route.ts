import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

type MonetisationAction =
  | "category_activation"
  | "provider_plan"
  | "pro_membership";

function isWholePrice(value: unknown): value is number {
  return typeof value === "number"
    && Number.isSafeInteger(value)
    && value >= 0
    && value <= 9_999_999_999;
}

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
  const action = values.action as MonetisationAction;
  const countryCode = typeof values.country_code === "string"
    ? values.country_code.trim().toUpperCase()
    : "";

  if (!countryCode) {
    return NextResponse.json({ error: "A country is required." }, { status: 400 });
  }
  if (!["category_activation", "provider_plan", "pro_membership"].includes(action)) {
    return NextResponse.json({ error: "Invalid monetisation action." }, { status: 400 });
  }
  if (!isWholePrice(values.price_minor_units)) {
    return NextResponse.json(
      { error: "Price must be a whole number between 0 and 9,999,999,999." },
      { status: 400 },
    );
  }
  if (typeof values.enabled !== "boolean") {
    return NextResponse.json({ error: "enabled must be true or false." }, { status: 400 });
  }

  const supabaseAdmin = createAdminClient();
  const { data: country, error: countryError } = await supabaseAdmin
    .from("countries")
    .select("code, currency_code")
    .eq("code", countryCode)
    .maybeSingle();
  if (countryError) return NextResponse.json({ error: countryError.message }, { status: 500 });
  if (!country) return NextResponse.json({ error: "Market not found." }, { status: 404 });

  let data: Record<string, unknown> | null = null;
  let error: { message: string } | null = null;
  let entityType = "";
  let entityId = "";
  let oldValues: Record<string, unknown> | null = null;

  if (action === "provider_plan") {
    const durationType = values.duration_type;
    if (!["daily", "weekly", "monthly"].includes(String(durationType))) {
      return NextResponse.json({ error: "Invalid Provider Plan duration." }, { status: 400 });
    }
    const durationDays = durationType === "daily" ? 1 : durationType === "weekly" ? 7 : 30;
    const payload = {
      country_code: country.code,
      currency_code: country.currency_code,
      duration_type: durationType,
      duration_days: durationDays,
      price_minor_units: values.price_minor_units,
      enabled: values.enabled,
      updated_at: new Date().toISOString(),
      updated_by: admin.user.id,
    };

    const before = await supabaseAdmin
      .from("provider_plan_options")
      .select("*")
      .eq("country_code", country.code)
      .eq("duration_type", durationType)
      .maybeSingle();
    if (before.error) return NextResponse.json({ error: before.error.message }, { status: 500 });
    oldValues = before.data;

    const saved = await supabaseAdmin
      .from("provider_plan_options")
      .upsert(payload, { onConflict: "country_code,duration_type" })
      .select()
      .single();
    data = saved.data;
    error = saved.error;
    entityType = "provider_plan_options";
    entityId = `${country.code}:${durationType}`;
  } else if (action === "category_activation") {
    const tier = String(values.tier ?? "").toUpperCase();
    if (!["A", "B", "C"].includes(tier)) {
      return NextResponse.json({ error: "Tier must be A, B, or C." }, { status: 400 });
    }
    const payload = {
      country_code: country.code,
      currency_code: country.currency_code,
      tier,
      activation_price_minor_units: values.price_minor_units,
      enabled: values.enabled,
      updated_at: new Date().toISOString(),
      updated_by: admin.user.id,
    };

    const before = await supabaseAdmin
      .from("category_activation_prices")
      .select("*")
      .eq("country_code", country.code)
      .eq("tier", tier)
      .maybeSingle();
    if (before.error) return NextResponse.json({ error: before.error.message }, { status: 500 });
    oldValues = before.data;

    const saved = await supabaseAdmin
      .from("category_activation_prices")
      .upsert(payload, { onConflict: "country_code,tier" })
      .select()
      .single();
    data = saved.data;
    error = saved.error;
    entityType = "category_activation_prices";
    entityId = `${country.code}:${tier}`;
  } else {
    const payload = {
      country_code: country.code,
      currency_code: country.currency_code,
      duration_months: 1,
      price_minor_units: values.price_minor_units,
      enabled: values.enabled,
      benefits: values.benefits && typeof values.benefits === "object"
        ? values.benefits
        : {
            priority_visibility: true,
            enhanced_tools: true,
            additional_activation_points: true,
          },
      updated_at: new Date().toISOString(),
      updated_by: admin.user.id,
    };

    const before = await supabaseAdmin
      .from("pro_membership_options")
      .select("*")
      .eq("country_code", country.code)
      .maybeSingle();
    if (before.error) return NextResponse.json({ error: before.error.message }, { status: 500 });
    oldValues = before.data;

    const saved = await supabaseAdmin
      .from("pro_membership_options")
      .upsert(payload, { onConflict: "country_code" })
      .select()
      .single();
    data = saved.data;
    error = saved.error;
    entityType = "pro_membership_options";
    entityId = country.code;
  }

  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  const audit = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: entityType,
    entity_id: entityId,
    action: `dashboard_update_${action}:${countryCode}`,
    old_values: oldValues,
    new_values: data,
  });
  if (audit.error) return NextResponse.json({ error: audit.error.message }, { status: 500 });

  return NextResponse.json({ ok: true, data });
}
