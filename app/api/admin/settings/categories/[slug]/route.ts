import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";
import { SUBSCRIPTION_PLANS } from "@/lib/types";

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
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }

  const input = body as {
    verification_tier?: unknown;
    is_active?: unknown;
    allowed_plans?: unknown;
    country_code?: unknown;
    is_enabled?: unknown;
  };
  const supabaseAdmin = createAdminClient();

  if (input.country_code !== undefined) {
    if (
      typeof input.country_code !== "string" ||
      !/^[A-Za-z]{2}$/.test(input.country_code) ||
      !(input.is_enabled === null || typeof input.is_enabled === "boolean") ||
      input.verification_tier !== undefined ||
      input.is_active !== undefined ||
      input.allowed_plans !== undefined
    ) {
      return NextResponse.json(
        { error: "Country updates require a two-letter country_code and boolean or null is_enabled." },
        { status: 400 }
      );
    }

    const { data, error } = await supabaseAdmin.rpc("admin_set_need_category_country", {
      p_admin_id: admin.user.id,
      p_country_code: input.country_code.toUpperCase(),
      p_category_slug: slug,
      p_is_enabled: input.is_enabled,
    });
    if (error) return rpcError(error);
    return NextResponse.json({ success: true, data });
  }

  const tier = input.verification_tier;
  if (tier !== undefined && (typeof tier !== "string" || !["A", "B", "C"].includes(tier))) {
    return NextResponse.json({ error: "verification_tier must be A, B, or C." }, { status: 400 });
  }
  if (input.is_active !== undefined && typeof input.is_active !== "boolean") {
    return NextResponse.json({ error: "is_active must be a boolean." }, { status: 400 });
  }
  const validPlans = SUBSCRIPTION_PLANS;
  if (
    input.allowed_plans !== undefined &&
    (!Array.isArray(input.allowed_plans) ||
      input.allowed_plans.some(
        (plan) =>
          typeof plan !== "string" ||
          !validPlans.some((validPlan) => validPlan === plan)
      ))
  ) {
    return NextResponse.json(
      { error: "allowed_plans must contain only Free, Provider, and Pro." },
      { status: 400 }
    );
  }
  if (tier === undefined && input.is_active === undefined && input.allowed_plans === undefined) {
    return NextResponse.json(
      { error: "Provide a tier, active-state, or plan-access update." },
      { status: 400 }
    );
  }

  const { data, error } = await supabaseAdmin.rpc("admin_update_need_category_control", {
    p_admin_id: admin.user.id,
    p_slug: slug,
    p_verification_tier: tier ?? null,
    p_is_active: input.is_active ?? null,
    p_allowed_plans: input.allowed_plans ?? null,
  });
  if (error) return rpcError(error);
  return NextResponse.json({ success: true, data });
}

function rpcError(error: { code?: string; message: string }) {
  const status =
    error.code === "42501"
      ? 403
      : /category not found|country not found/i.test(error.message)
        ? 404
        : 500;
  return NextResponse.json({ error: error.message }, { status });
}
