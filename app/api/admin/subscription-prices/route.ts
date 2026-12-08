import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

export async function GET(request: Request) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const { searchParams } = new URL(request.url);
  const countryCode = searchParams.get("country");

  const supabaseAdmin = createAdminClient();
  let query = supabaseAdmin
    .from("subscription_prices")
    .select("id, country_code, currency_code, plan, price_amount, price_minor_units, updated_at")
    .order("country_code")
    .order("plan");

  if (countryCode) {
    query = query.eq("country_code", countryCode.toUpperCase());
  }

  const { data, error } = await query;
  if (error) {
    return NextResponse.json({ error: error.message }, { status: 500 });
  }

  return NextResponse.json({ data });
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
  const { country_code, currency_code, plan, price_amount } = body as {
    country_code?: string;
    currency_code?: string;
    plan?: "lender" | "pro";
    price_amount?: number;
  };

  if (
    typeof country_code !== "string" ||
    !country_code.trim() ||
    (currency_code !== undefined && typeof currency_code !== "string") ||
    (plan !== "lender" && plan !== "pro") ||
    typeof price_amount !== "number" ||
    !Number.isSafeInteger(price_amount) ||
    price_amount < 0 ||
    price_amount > 9_999_999_999
  ) {
    return NextResponse.json(
      { error: "A country, a supported plan, and a whole-number price between 0 and 9,999,999,999 are required." },
      { status: 400 }
    );
  }

  const uppercaseCountry = country_code.trim().toUpperCase();
  const supabaseAdmin = createAdminClient();

  const { data: country, error: countryError } = await supabaseAdmin
    .from("countries")
    .select("code, currency_code")
    .eq("code", uppercaseCountry)
    .maybeSingle();
  if (countryError) return NextResponse.json({ error: countryError.message }, { status: 500 });
  if (!country) return NextResponse.json({ error: "Market not found." }, { status: 404 });
  if (currency_code && currency_code.toUpperCase() !== country.currency_code.toUpperCase()) {
    return NextResponse.json({ error: "Currency must match the selected market." }, { status: 400 });
  }

  const payload = {
    country_code: country.code,
    currency_code: country.currency_code,
    plan,
    price_amount,
    price_minor_units: price_amount,
    updated_at: new Date().toISOString(),
  };

  const { data: previous, error: previousError } = await supabaseAdmin
    .from("subscription_prices")
    .select("id, price_amount, currency_code")
    .eq("country_code", country.code)
    .eq("plan", plan)
    .maybeSingle();
  if (previousError) return NextResponse.json({ error: previousError.message }, { status: 500 });

  const { data, error } = await supabaseAdmin
    .from("subscription_prices")
    .upsert(payload, { onConflict: "country_code,plan" })
    .select()
    .single();

  if (error) {
    return NextResponse.json({ error: error.message }, { status: 500 });
  }

  const { error: auditError } = await supabaseAdmin.from("audit_logs").insert({
    user_id: admin.user.id,
    event_type: "admin_action",
    entity_type: "subscription_prices",
    entity_id: data.id,
    action: `dashboard_update_subscription_price:${country.code}:${plan}`,
    old_values: previous ? { price_amount: previous.price_amount, currency_code: previous.currency_code } : null,
    new_values: payload,
  });

  if (auditError) return NextResponse.json({ error: auditError.message }, { status: 500 });
  return NextResponse.json({ ok: true, data });
}
