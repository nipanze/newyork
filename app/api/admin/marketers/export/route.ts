import { NextResponse } from "next/server";
import { fetchAllPages } from "@/lib/admin/fetch-all-pages";
import { createAdminClient } from "@/lib/supabase/admin";
import { requireAdmin } from "@/lib/supabase/require-admin";

export async function GET(request: Request) {
  const admin = await requireAdmin();
  if ("error" in admin) return admin.error;

  const params = new URL(request.url).searchParams;
  const type = params.get("type");
  if (type !== "referrals" && type !== "rewards") {
    return NextResponse.json({ error: "Choose referrals or rewards for export." }, { status: 400 });
  }

  const supabase = createAdminClient();
  let query =
    type === "referrals"
      ? supabase
          .from("referrals")
          .select("id, referrer_id, referred_user_id, referred_email, code, campaign_id, source, country, status, created_at")
          .order("created_at", { ascending: true })
      : supabase
          .from("referral_rewards")
          .select("id, marketer_id, referral_id, campaign_id, referred_user_id, reward_type, amount, currency, status, reason, created_at")
          .order("created_at", { ascending: true });

  const country = params.get("country");
  const campaign = params.get("campaign");
  const status = params.get("status");
  const from = params.get("from");
  const to = params.get("to");
  if (type === "referrals" && country) query = query.eq("country", country);
  if (campaign) query = query.eq("campaign_id", campaign);
  if (status) query = query.eq("status", status);
  if (from) query = query.gte("created_at", `${from}T00:00:00.000Z`);
  if (to) query = query.lte("created_at", `${to}T23:59:59.999Z`);

  let rows: Record<string, unknown>[];
  try {
    rows = await fetchAllPages<Record<string, unknown>>((start, end) => query.range(start, end));
  } catch (error) {
    return NextResponse.json(
      { error: error instanceof Error ? error.message : "Could not export marketer data." },
      { status: 500 }
    );
  }

  const columns = type === "referrals"
    ? ["id", "referrer_id", "referred_user_id", "referred_email", "code", "campaign_id", "source", "country", "status", "created_at"]
    : ["id", "marketer_id", "referral_id", "campaign_id", "referred_user_id", "reward_type", "amount", "currency", "status", "reason", "created_at"];
  const csv = [
    columns.map(csvCell).join(","),
    ...rows.map((row) => columns.map((column) => csvCell(row[column])).join(",")),
  ].join("\r\n");

  return new Response(`\uFEFF${csv}`, {
    headers: {
      "Content-Type": "text/csv; charset=utf-8",
      "Content-Disposition": `attachment; filename="marketer-${type}-${new Date().toISOString().slice(0, 10)}.csv"`,
      "Cache-Control": "no-store",
    },
  });
}

function csvCell(value: unknown) {
  const text = value === null || value === undefined ? "" : String(value);
  const safeText = /^[\s]*[=+\-@]/.test(text) ? `'${text}` : text;
  return `"${safeText.replaceAll('"', '""')}"`;
}
