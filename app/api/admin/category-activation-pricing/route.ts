import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

const supportedCountries = ["UG", "KE", "TZ", "RW", "NG", "ZA", "EG"] as const;
const supportedTiers = ["A", "B", "C"] as const;
const categorySlugs = [
  "domestic_household",
  "traditional_cultural",
  "marketing_promotion",
  "education_training",
  "events_production",
  "photo_video_music_talent",
  "beauty_fashion_styling",
  "machinery_equipment",
  "business_professional_services",
  "procurement_sourcing",
  "transport_logistics",
  "construction_building",
  "technology_digital",
  "agriculture_agribusiness",
  "energy_utilities",
  "pets_animal_services",
  "financial_services",
  "forex_money_services",
  "travel_international",
  "business_investment",
  "health_medical",
  "property_real_estate",
  "investment_services",
  "investment_opportunities",
  "savings_cooperatives",
] as const;
const maxMinorUnits = 9_999_999_999_999;

function isRecord(value: unknown): value is Record<string, unknown> {
  return Boolean(value && typeof value === "object" && !Array.isArray(value));
}

function isWholeAmount(value: unknown): value is number {
  return (
    typeof value === "number" &&
    Number.isSafeInteger(value) &&
    value >= 0
  );
}

function toMinorUnits(amount: number, currencyCode: string) {
  const exponent = ["UGX", "RWF"].includes(currencyCode.toUpperCase()) ? 0 : 2;
  const minorUnits = amount * 10 ** exponent;
  return Number.isSafeInteger(minorUnits) && minorUnits <= maxMinorUnits
    ? minorUnits
    : null;
}

export async function GET() {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const db = admin.supabase;
  const [tiersResult, categoriesResult, countriesResult, pricesResult, overridesResult] =
    await Promise.all([
      db
        .from("marketplace_activation_tiers")
        .select("id, tier_code, name, description, active")
        .order("tier_code"),
      db
        .from("need_categories")
        .select("slug, name, icon, sort_order, verification_tier, is_active")
        .in("slug", [...categorySlugs])
        .order("sort_order"),
      db
        .from("countries")
        .select("code, name, currency_code, is_active")
        .in("code", [...supportedCountries])
        .order("name"),
      db
        .from("marketplace_activation_prices")
        .select("id, tier_id, country_code, currency_code, currency_symbol, activation_amount_minor_units, active, updated_at"),
      db
        .from("marketplace_activation_category_overrides")
        .select("id, category_slug, country_code, activation_amount_minor_units, active, updated_at")
        .in("category_slug", [...categorySlugs])
        .in("country_code", [...supportedCountries]),
    ]);

  const failed = [
    tiersResult,
    categoriesResult,
    countriesResult,
    pricesResult,
    overridesResult,
  ].find((result) => result.error);
  if (failed?.error) {
    return NextResponse.json(
      { error: `Could not load category activation pricing: ${failed.error.message}` },
      { status: 500 }
    );
  }

  const tierById = new Map(
    (tiersResult.data ?? []).map((tier: { id: string; tier_code: string }) => [
      tier.id,
      tier.tier_code,
    ])
  );
  const categories = (categoriesResult.data ?? []) as Array<{
    slug: string;
    name: string;
    icon: string;
    sort_order: number;
    verification_tier: string;
    is_active: boolean;
  }>;
  const missingCategories = categorySlugs.filter(
    (slug) => !categories.some((category) => category.slug === slug)
  );
  if (missingCategories.length) {
    return NextResponse.json(
      { error: `Marketplace categories are missing: ${missingCategories.join(", ")}` },
      { status: 500 }
    );
  }

  return NextResponse.json({
    tiers: tiersResult.data ?? [],
    categories,
    countries: countriesResult.data ?? [],
    prices: (pricesResult.data ?? []).map(
      (price: { tier_id: string; [key: string]: unknown }) => ({
        ...price,
        tier_code: tierById.get(price.tier_id) ?? null,
      })
    ),
    overrides: overridesResult.data ?? [],
  });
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
  if (!isRecord(body)) {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }

  const db = createAdminClient();
  if (body.action === "tier_status") {
    if (
      typeof body.tier_code !== "string" ||
      !supportedTiers.includes(body.tier_code as (typeof supportedTiers)[number]) ||
      typeof body.active !== "boolean"
    ) {
      return NextResponse.json(
        { error: "Choose Tier A, B, or C and provide an enabled status." },
        { status: 400 }
      );
    }

    const { data: current, error: readError } = await db
      .from("marketplace_activation_tiers")
      .select("id, tier_code, active")
      .eq("tier_code", body.tier_code)
      .maybeSingle();
    if (readError) return NextResponse.json({ error: readError.message }, { status: 500 });
    if (!current) return NextResponse.json({ error: "Activation tier not found." }, { status: 404 });

    const { data, error } = await db
      .from("marketplace_activation_tiers")
      .update({ active: body.active, updated_at: new Date().toISOString() })
      .eq("tier_code", body.tier_code)
      .select("id, tier_code, active")
      .single();
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });

    const { error: auditError } = await db.from("audit_logs").insert({
      user_id: admin.user.id,
      event_type: "admin_action",
      entity_type: "marketplace_activation_tiers",
      entity_id: null,
      action: "update_marketplace_activation_tier_status",
      old_values: current,
      new_values: { tier_code: body.tier_code, active: body.active },
      metadata: { entity_key: body.tier_code },
    });
    if (auditError) {
      return NextResponse.json(
        { error: `Tier status was saved but audit logging failed: ${auditError.message}` },
        { status: 500 }
      );
    }
    return NextResponse.json({ success: true, data });
  }

  const countryCode =
    typeof body.country_code === "string" ? body.country_code.toUpperCase() : "";
  let rpcName: string;
  let rpcArgs: Record<string, unknown>;
  let entityType: string;
  let entityId: string;
  let action: string;
  let previous: unknown = null;
  let currencyCode: string | undefined;

  if (body.action === "tier_assignment") {
    if (
      typeof body.category_slug !== "string" ||
      !categorySlugs.includes(body.category_slug as (typeof categorySlugs)[number]) ||
      typeof body.tier_code !== "string" ||
      !supportedTiers.includes(body.tier_code as (typeof supportedTiers)[number])
    ) {
      return NextResponse.json({ error: "Choose an existing category and Tier A, B, or C." }, { status: 400 });
    }
    entityType = "need_categories";
    entityId = body.category_slug;
    action = "update_marketplace_activation_tier";
    rpcName = "admin_set_marketplace_category_activation_tier";
    rpcArgs = {
      p_category_slug: body.category_slug,
      p_tier_code: body.tier_code,
    };
    const { data, error } = await db
      .from("need_categories")
      .select("slug, verification_tier")
      .eq("slug", body.category_slug)
      .maybeSingle();
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
    previous = data;
  } else if (body.action === "tier_price" || body.action === "category_override") {
    if (
      !supportedCountries.includes(countryCode as (typeof supportedCountries)[number]) ||
      !isWholeAmount(body.amount) ||
      typeof body.active !== "boolean" ||
      (body.active && body.amount === 0)
    ) {
      return NextResponse.json(
        { error: "Provide a supported market, non-negative whole-number price, and enabled status." },
        { status: 400 }
      );
    }

    const { data: country, error: countryError } = await db
      .from("countries")
      .select("code, currency_code")
      .eq("code", countryCode)
      .maybeSingle();
    if (countryError) return NextResponse.json({ error: countryError.message }, { status: 500 });
    if (!country) return NextResponse.json({ error: "Market not found." }, { status: 404 });

    const amountMinorUnits = toMinorUnits(body.amount, country.currency_code);
    if (amountMinorUnits === null) {
      return NextResponse.json({ error: "The price exceeds the supported amount." }, { status: 400 });
    }
    currencyCode = country.currency_code;

    if (body.action === "tier_price") {
      if (
        typeof body.tier_code !== "string" ||
        !supportedTiers.includes(body.tier_code as (typeof supportedTiers)[number])
      ) {
        return NextResponse.json({ error: "Choose Tier A, B, or C." }, { status: 400 });
      }
      entityType = "marketplace_activation_prices";
      entityId = `${body.tier_code}:${countryCode}`;
      action = "update_marketplace_activation_tier_price";
      rpcName = "admin_set_marketplace_activation_price";
      rpcArgs = {
        p_tier_code: body.tier_code,
        p_country_code: countryCode,
        p_activation_amount_minor_units: amountMinorUnits,
        p_active: body.active,
      };
      const { data: tier, error: tierError } = await db
        .from("marketplace_activation_tiers")
        .select("id")
        .eq("tier_code", body.tier_code)
        .maybeSingle();
      if (tierError) return NextResponse.json({ error: tierError.message }, { status: 500 });
      if (!tier) return NextResponse.json({ error: "Activation tier not found." }, { status: 404 });
      const { data, error } = await db
        .from("marketplace_activation_prices")
        .select("*")
        .eq("tier_id", tier.id)
        .eq("country_code", countryCode)
        .maybeSingle();
      if (error) return NextResponse.json({ error: error.message }, { status: 500 });
      previous = data;
    } else {
      if (
        typeof body.category_slug !== "string" ||
        !categorySlugs.includes(body.category_slug as (typeof categorySlugs)[number])
      ) {
        return NextResponse.json({ error: "Choose an existing category." }, { status: 400 });
      }
      entityType = "marketplace_activation_category_overrides";
      entityId = `${countryCode}:${body.category_slug}`;
      action = "update_marketplace_category_activation_override";
      rpcName = "admin_set_marketplace_category_activation_override";
      rpcArgs = {
        p_category_slug: body.category_slug,
        p_country_code: countryCode,
        p_activation_amount_minor_units: amountMinorUnits,
        p_active: body.active,
      };
      const { data, error } = await db
        .from("marketplace_activation_category_overrides")
        .select("*")
        .eq("category_slug", body.category_slug)
        .eq("country_code", countryCode)
        .maybeSingle();
      if (error) return NextResponse.json({ error: error.message }, { status: 500 });
      previous = data;
    }
  } else if (body.action === "remove_override") {
    if (
      !supportedCountries.includes(countryCode as (typeof supportedCountries)[number]) ||
      typeof body.category_slug !== "string" ||
      !categorySlugs.includes(body.category_slug as (typeof categorySlugs)[number])
    ) {
      return NextResponse.json({ error: "Choose an existing category and supported market." }, { status: 400 });
    }
    entityType = "marketplace_activation_category_overrides";
    entityId = `${countryCode}:${body.category_slug}`;
    action = "remove_marketplace_category_activation_override";
    rpcName = "admin_remove_marketplace_category_activation_override";
    rpcArgs = {
      p_category_slug: body.category_slug,
      p_country_code: countryCode,
    };
    const { data, error } = await db
      .from("marketplace_activation_category_overrides")
      .select("*")
      .eq("category_slug", body.category_slug)
      .eq("country_code", countryCode)
      .maybeSingle();
    if (error) return NextResponse.json({ error: error.message }, { status: 500 });
    previous = data;
  } else {
    return NextResponse.json({ error: "Unknown pricing update action." }, { status: 400 });
  }

  const { data, error } = await admin.supabase.rpc(rpcName, rpcArgs);
  if (error) {
    const status = error.code === "42501" ? 403 : /not found/i.test(error.message) ? 404 : 400;
    return NextResponse.json({ error: error.message }, { status });
  }

  const { error: auditError } = await db.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: entityType,
    entity_id: null,
    action,
    old_values: previous,
    new_values: { ...rpcArgs, ...(currencyCode ? { currency_code: currencyCode } : {}) },
    metadata: { entity_key: entityId },
  });
  if (auditError) {
    return NextResponse.json({ error: `Pricing was saved but audit logging failed: ${auditError.message}` }, { status: 500 });
  }

  return NextResponse.json({ success: true, data });
}
