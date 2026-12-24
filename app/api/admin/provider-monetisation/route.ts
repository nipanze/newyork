import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

const MAX_PRICE = 9_999_999_999_999;
const tiers = ["A", "B", "C"] as const;
const durations = ["daily", "weekly", "monthly"] as const;
const proBenefits = [
  "priority_visibility",
  "enhanced_tools",
  "additional_activation_points",
] as const;

function isPrice(value: unknown): value is number {
  return (
    typeof value === "number" &&
    Number.isSafeInteger(value) &&
    value >= 0 &&
    value <= MAX_PRICE
  );
}

export async function GET() {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const supabaseAdmin = createAdminClient();
  const [activationPrices, providerPlanOptions, proMembershipOptions] =
    await Promise.all([
      supabaseAdmin
        .from("category_activation_prices")
        .select("country_code, currency_code, tier, activation_price_minor_units, enabled, updated_at"),
      supabaseAdmin
        .from("provider_plan_options")
        .select("country_code, currency_code, duration_type, duration_days, price_minor_units, enabled, updated_at"),
      supabaseAdmin
        .from("pro_membership_options")
        .select("country_code, currency_code, duration_months, price_minor_units, enabled, benefits, updated_at"),
    ]);

  const error =
    activationPrices.error ??
    providerPlanOptions.error ??
    proMembershipOptions.error;
  if (error) {
    return NextResponse.json(
      { error: `Could not load monetisation settings: ${error.message}` },
      { status: 500 }
    );
  }

  return NextResponse.json({
    activationPrices: activationPrices.data ?? [],
    providerPlanOptions: providerPlanOptions.data ?? [],
    proMembershipOptions: proMembershipOptions.data ?? [],
  });
}

export async function PATCH(request: Request) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json(
      { error: "Request body must be valid JSON." },
      { status: 400 }
    );
  }
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json(
      { error: "Request body must be a JSON object." },
      { status: 400 }
    );
  }

  const value = body as Record<string, unknown>;
  if (
    typeof value.country_code !== "string" ||
    !/^[A-Za-z]{2}$/.test(value.country_code) ||
    !isPrice(value.price_minor_units) ||
    typeof value.enabled !== "boolean"
  ) {
    return NextResponse.json(
      { error: "A valid country, non-negative whole-number price, and enabled status are required." },
      { status: 400 }
    );
  }

  const countryCode = value.country_code.toUpperCase();
  const supabaseAdmin = createAdminClient();
  const { data: country, error: countryError } = await supabaseAdmin
    .from("countries")
    .select("code, currency_code")
    .eq("code", countryCode)
    .maybeSingle();
  if (countryError) {
    return NextResponse.json({ error: countryError.message }, { status: 500 });
  }
  if (!country) {
    return NextResponse.json({ error: "Market not found." }, { status: 404 });
  }
  if (value.enabled && value.price_minor_units === 0) {
    return NextResponse.json(
      { error: "An enabled option must have a price greater than zero." },
      { status: 400 }
    );
  }

  let rpcName: string;
  let rpcArgs: Record<string, unknown>;
  let entityType: string;
  let entityKey: string;
  let action: string;
  let previous: Record<string, unknown> | null = null;
  let query;

  if (value.kind === "activation") {
    if (typeof value.tier !== "string" || !tiers.includes(value.tier as (typeof tiers)[number])) {
      return NextResponse.json({ error: "Tier must be A, B, or C." }, { status: 400 });
    }
    entityType = "category_activation_prices";
    entityKey = `${country.code}:${value.tier}`;
    action = "update_category_activation_price";
    rpcName = "admin_set_category_activation_price";
    rpcArgs = {
      p_country_code: country.code,
      p_tier: value.tier,
      p_price_minor_units: value.price_minor_units,
      p_enabled: value.enabled,
    };
    query = supabaseAdmin
      .from("category_activation_prices")
      .select("*")
      .eq("country_code", country.code)
      .eq("tier", value.tier)
      .maybeSingle();
  } else if (value.kind === "provider_plan") {
    if (
      typeof value.duration_type !== "string" ||
      !durations.includes(value.duration_type as (typeof durations)[number])
    ) {
      return NextResponse.json(
        { error: "Duration must be daily, weekly, or monthly." },
        { status: 400 }
      );
    }
    entityType = "provider_plan_options";
    entityKey = `${country.code}:${value.duration_type}`;
    action = "update_provider_plan_option";
    rpcName = "admin_set_provider_plan_option";
    rpcArgs = {
      p_country_code: country.code,
      p_duration_type: value.duration_type,
      p_price_minor_units: value.price_minor_units,
      p_enabled: value.enabled,
    };
    query = supabaseAdmin
      .from("provider_plan_options")
      .select("*")
      .eq("country_code", country.code)
      .eq("duration_type", value.duration_type)
      .maybeSingle();
  } else if (value.kind === "pro_membership") {
    if (
      !value.benefits ||
      typeof value.benefits !== "object" ||
      Array.isArray(value.benefits) ||
      Object.entries(value.benefits).some(
        ([key, enabled]) =>
          !proBenefits.includes(key as (typeof proBenefits)[number]) ||
          typeof enabled !== "boolean"
      )
    ) {
      return NextResponse.json(
        { error: "Pro benefits must be boolean values for the supported benefit keys." },
        { status: 400 }
      );
    }
    entityType = "pro_membership_options";
    entityKey = country.code;
    action = "update_pro_membership_option";
    rpcName = "admin_set_pro_membership_option";
    rpcArgs = {
      p_country_code: country.code,
      p_price_minor_units: value.price_minor_units,
      p_enabled: value.enabled,
      p_benefits: value.benefits,
    };
    query = supabaseAdmin
      .from("pro_membership_options")
      .select("*")
      .eq("country_code", country.code)
      .maybeSingle();
  } else {
    return NextResponse.json({ error: "Unknown monetisation setting kind." }, { status: 400 });
  }

  const { data: previousRow, error: previousError } = await query;
  if (previousError) {
    return NextResponse.json({ error: previousError.message }, { status: 500 });
  }
  previous = previousRow;

  // Use the signed-in admin client so security-definer RPCs receive auth.uid().
  const { data, error } = await admin.supabase.rpc(rpcName, rpcArgs);
  if (error) {
    return NextResponse.json({ error: error.message }, { status: 400 });
  }

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: entityType,
    entity_id: entityKey,
    action,
    old_values: previous,
    new_values: { ...rpcArgs, currency_code: country.currency_code },
  });
  if (auditError) {
    return NextResponse.json({ error: auditError.message }, { status: 500 });
  }

  return NextResponse.json({ ok: true, data });
}
