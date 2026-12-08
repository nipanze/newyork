import { NextResponse } from "next/server";
import { requireAdmin } from "@/lib/supabase/require-admin";
import { createAdminClient } from "@/lib/supabase/admin";

type Catalog = "loan_category" | "loan_purpose" | "forex_currency";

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
    catalog?: unknown;
    slug?: unknown;
    category_slug?: unknown;
    is_active?: unknown;
  };
  const catalogs: Catalog[] = ["loan_category", "loan_purpose", "forex_currency"];
  if (
    typeof input.catalog !== "string" ||
    !catalogs.includes(input.catalog as Catalog) ||
    typeof input.slug !== "string" ||
    !input.slug.trim() ||
    typeof input.is_active !== "boolean" ||
    (input.catalog === "loan_purpose" &&
      (typeof input.category_slug !== "string" || !input.category_slug.trim()))
  ) {
    return NextResponse.json(
      { error: "Provide a valid catalog, slug, and boolean is_active value." },
      { status: 400 }
    );
  }

  const supabaseAdmin = createAdminClient() as any;
  let query;
  if (input.catalog === "loan_category") {
    query = supabaseAdmin
      .from("loan_product_categories")
      .update({ is_active: input.is_active })
      .eq("slug", input.slug);
  } else if (input.catalog === "loan_purpose") {
    query = supabaseAdmin
      .from("loan_product_purposes")
      .update({ is_active: input.is_active })
      .eq("category_slug", input.category_slug)
      .eq("slug", input.slug);
  } else {
    query = supabaseAdmin
      .from("currencies")
      .update({ forex_trading_enabled: input.is_active })
      .eq("code", input.slug);
  }

  const { data, error } = await query.select().maybeSingle();
  if (error) {
    return NextResponse.json({ error: `Could not update catalog item: ${error.message}` }, { status: 500 });
  }
  if (!data) {
    return NextResponse.json({ error: "Catalog item was not found." }, { status: 404 });
  }

  return NextResponse.json({ success: true });
}
