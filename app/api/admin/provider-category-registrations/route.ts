import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

const PAGE_SIZE = 50;
const VERIFICATION_STATUSES = ["pending", "approved", "changes_required", "rejected"] as const;
const REVIEW_ACTIONS = ["approve", "request_changes", "reject"] as const;

type LatestPayment = {
  registration_id: string | null;
  amount_minor_units: number;
  currency_code: string;
  provider_tx_ref: string;
  status: string;
  webhook_verified_at: string | null;
  created_at: string;
};

function isUuid(value: unknown): value is string {
  return (
    typeof value === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
  );
}

export async function GET(request: Request) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const url = new URL(request.url);
  const requestedPage = Number(url.searchParams.get("page") ?? "1");
  const page = Number.isSafeInteger(requestedPage) && requestedPage > 0 ? requestedPage : 1;
  const status = url.searchParams.get("status") ?? "all";
  if (
    status !== "all" &&
    !VERIFICATION_STATUSES.includes(status as (typeof VERIFICATION_STATUSES)[number])
  ) {
    return NextResponse.json({ error: "Unknown verification status." }, { status: 400 });
  }

  const supabase = createAdminClient();
  let registrationsQuery = supabase
    .from("provider_category_registrations")
    .select(
      "id, user_id, category_slug, identity_type, service_slugs, registration_reference, status, verification_status, activation_status, verification_reason, submitted_at, reviewed_at, created_at",
      { count: "exact" }
    )
    .neq("status", "draft")
    .order("submitted_at", { ascending: false, nullsFirst: false })
    .range((page - 1) * PAGE_SIZE, page * PAGE_SIZE - 1);
  if (status !== "all") {
    registrationsQuery = registrationsQuery.eq("verification_status", status);
  }

  const { data: registrations, count, error: registrationsError } = await registrationsQuery;
  if (registrationsError) {
    return NextResponse.json(
      { error: `Could not load category registrations: ${registrationsError.message}` },
      { status: 500 }
    );
  }

  const rows = registrations ?? [];
  const userIds = [...new Set(rows.map((registration) => registration.user_id))];
  const categorySlugs = [...new Set(rows.map((registration) => registration.category_slug))];
  const registrationIds = rows.map((registration) => registration.id);
  const [profilesResult, categoriesResult, paymentsResult] = await Promise.all([
    userIds.length
      ? supabase.from("profiles").select("id, full_name, phone, country").in("id", userIds)
      : Promise.resolve({ data: [], error: null }),
    categorySlugs.length
      ? supabase.from("need_categories").select("slug, name").in("slug", categorySlugs)
      : Promise.resolve({ data: [], error: null }),
    registrationIds.length
      ? supabase
          .from("category_activation_payments")
          .select(
            "registration_id, amount_minor_units, currency_code, provider_tx_ref, status, webhook_verified_at, created_at"
          )
          .in("registration_id", registrationIds)
          .order("created_at", { ascending: false })
      : Promise.resolve({ data: [], error: null }),
  ]);
  const relatedError =
    profilesResult.error ?? categoriesResult.error ?? paymentsResult.error;
  if (relatedError) {
    return NextResponse.json(
      { error: `Could not load registration details: ${relatedError.message}` },
      { status: 500 }
    );
  }

  const profilesById = new Map((profilesResult.data ?? []).map((profile) => [profile.id, profile]));
  const categoriesBySlug = new Map(
    (categoriesResult.data ?? []).map((category) => [category.slug, category])
  );
  const latestPaymentByRegistration = new Map<string, LatestPayment>();
  for (const payment of paymentsResult.data ?? []) {
    if (payment.registration_id && !latestPaymentByRegistration.has(payment.registration_id)) {
      latestPaymentByRegistration.set(payment.registration_id, payment);
    }
  }

  return NextResponse.json({
    rows: rows.map((registration) => ({
      ...registration,
      provider: profilesById.get(registration.user_id) ?? null,
      category: categoriesBySlug.get(registration.category_slug) ?? null,
      latest_payment: latestPaymentByRegistration.get(registration.id) ?? null,
    })),
    page,
    pageSize: PAGE_SIZE,
    total: count ?? 0,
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
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json({ error: "Request body must be a JSON object." }, { status: 400 });
  }

  const input = body as {
    registration_id?: unknown;
    action?: unknown;
    reason?: unknown;
  };
  if (!isUuid(input.registration_id) || typeof input.action !== "string") {
    return NextResponse.json(
      { error: "A valid registration ID and action are required." },
      { status: 400 }
    );
  }

  const reason = typeof input.reason === "string" ? input.reason.trim() : "";
  if (reason.length > 500) {
    return NextResponse.json({ error: "Reason must be 500 characters or fewer." }, { status: 400 });
  }

  if (REVIEW_ACTIONS.includes(input.action as (typeof REVIEW_ACTIONS)[number])) {
    if (["request_changes", "reject"].includes(input.action) && !reason) {
      return NextResponse.json(
        { error: "A reason is required for this review action." },
        { status: 400 }
      );
    }
    const { data, error } = await admin.supabase.rpc(
      "admin_review_provider_category_registration",
      {
        p_registration_id: input.registration_id,
        p_action: input.action,
        p_reason: reason || null,
      }
    );
    if (error) return rpcError(error);
    return NextResponse.json({ ok: true, data });
  }

  if (input.action !== "suspend" && input.action !== "restore") {
    return NextResponse.json({ error: "Unknown registration action." }, { status: 400 });
  }
  if (input.action === "suspend" && !reason) {
    return NextResponse.json(
      { error: "A reason is required to suspend category access." },
      { status: 400 }
    );
  }

  const supabaseAdmin = createAdminClient();
  const { data: registration, error: registrationError } = await supabaseAdmin
    .from("provider_category_registrations")
    .select("user_id, category_slug, identity_type, activation_status")
    .eq("id", input.registration_id)
    .maybeSingle();
  if (registrationError) {
    return NextResponse.json({ error: registrationError.message }, { status: 500 });
  }
  if (!registration) {
    return NextResponse.json({ error: "Category registration not found." }, { status: 404 });
  }
  if (
    (input.action === "suspend" && registration.activation_status !== "active") ||
    (input.action === "restore" && registration.activation_status !== "suspended")
  ) {
    return NextResponse.json(
      { error: "Category activation status changed. Refresh and try again." },
      { status: 409 }
    );
  }

  const { data, error } = await admin.supabase.rpc(
    "admin_set_provider_category_activation_status",
    {
      p_user_id: registration.user_id,
      p_category_slug: registration.category_slug,
      p_identity_type: registration.identity_type,
      p_status: input.action === "suspend" ? "suspended" : "active",
      p_reason: reason || null,
    }
  );
  if (error) return rpcError(error);
  return NextResponse.json({ ok: true, data });
}

function rpcError(error: { code?: string; message: string }) {
  const status =
    error.code === "42501"
      ? 403
      : error.code === "P0002"
        ? 404
        : error.code === "P0001"
          ? 409
          : error.code === "22023"
            ? 400
            : 500;
  return NextResponse.json({ error: error.message }, { status });
}
