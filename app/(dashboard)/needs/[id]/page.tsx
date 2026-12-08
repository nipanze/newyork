import Link from "next/link";
import { notFound } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { NeedModerationActions } from "@/components/need-moderation-actions";
import { formatDateTime, formatAmount } from "@/lib/utils";
import { ArrowLeft, User, PhoneCall, Handshake } from "lucide-react";

export const dynamic = "force-dynamic";

const STATUS_VARIANT: Record<string, "confirm" | "signal" | "alert" | "neutral"> = {
  active: "confirm",
  matched: "signal",
  expired: "neutral",
  cancelled: "alert",
  accepted: "confirm",
  pending: "signal",
  rejected: "alert",
  withdrawn: "neutral",
};

export default async function NeedDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const supabase = await createClient();

  const {
    data: { user: currentUser },
  } = await supabase.auth.getUser();

  const { data: adminProfile, error: adminProfileError } = await supabase
    .from("profiles")
    .select("full_name")
    .eq("id", currentUser?.id ?? "")
    .single();
  if (adminProfileError && currentUser) {
    throw new Error(`Could not load admin profile: ${adminProfileError.message}`);
  }

  const { data: need, error: needError } = await supabase
    .from("needs_requests")
    .select("*")
    .eq("request_id", id)
    .maybeSingle();

  if (needError) throw new Error(`Could not load need request: ${needError.message}`);
  if (!need) {
    notFound();
  }

  // Resolve requester profile safely
  const { data: requester, error: requesterError } = need.requester_id
    ? await supabase
        .from("profiles")
        .select("id, full_name, phone, country, district")
        .eq("id", need.requester_id)
        .maybeSingle()
    : { data: null, error: null };
  if (requesterError) throw new Error(`Could not load requester: ${requesterError.message}`);

  // Fetch offers for this need
  const { data: offers, error: offersError } = await supabase
    .from("need_offers")
    .select("*")
    .eq("need_id", id)
    .order("offered_at", { ascending: false });
  if (offersError) throw new Error(`Could not load need offers: ${offersError.message}`);

  const makerIds = [
    ...new Set((offers ?? []).map((o) => o.offer_maker_id).filter(Boolean)),
  ] as string[];

  const { data: makerProfiles, error: makerProfilesError } = makerIds.length
    ? await supabase
        .from("profiles")
        .select("id, full_name, phone, country")
        .in("id", makerIds)
    : { data: [], error: null };
  if (makerProfilesError) throw new Error(`Could not load provider profiles: ${makerProfilesError.message}`);

  const makerById = new Map((makerProfiles ?? []).map((p) => [p.id, p]));

  // Fetch contact reveals for this need
  const { data: reveals, error: revealsError } = await supabase
    .from("need_contact_reveals")
    .select("*")
    .eq("need_id", id)
    .order("unlocked_at", { ascending: false });
  if (revealsError) throw new Error(`Could not load contact reveals: ${revealsError.message}`);

  const partyIds = [
    ...new Set(
      (reveals ?? []).flatMap((r) => [r.provider_id, r.requester_id]).filter(Boolean)
    ),
  ] as string[];

  const { data: partyProfiles, error: partyProfilesError } = partyIds.length
    ? await supabase
        .from("profiles")
        .select("id, full_name, phone")
        .in("id", partyIds)
    : { data: [], error: null };
  if (partyProfilesError) throw new Error(`Could not load reveal participants: ${partyProfilesError.message}`);

  const partyById = new Map((partyProfiles ?? []).map((p) => [p.id, p]));
  const needRecord = need as typeof need & {
    request_type?: string | null;
    details?: Record<string, unknown> | null;
  };
  const details = needRecord.details ?? {};
  const requestType =
    needRecord.request_type ??
    (details.source_table === "loan_requests"
      ? "loan"
      : details.source_table === "forex_requests"
        ? "forex"
        : "general");

  return (
    <div className="flex-1 space-y-6 p-6">
      <div className="flex items-center gap-3">
        <Link
          href="/needs"
          className="inline-flex items-center gap-1 text-xs text-ink-500 hover:text-ink-800"
        >
          <ArrowLeft className="h-3 w-3" /> Back to Requests
        </Link>
      </div>

      <div className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
        <Header
          title={need.title}
          description={`Request ID: ${need.request_id} · Listed: ${formatDateTime(need.listed_at)}`}
          adminName={adminProfile?.full_name}
        />
        <div className="flex flex-wrap items-center gap-2">
          {requestType === "loan" && (
            <Link
              href={`/loans/${need.request_id}`}
              className="rounded-md border border-paper-300 bg-paper-50 px-3 py-1.5 text-xs font-medium text-ink-900 hover:bg-paper-100"
            >
              Open Loan offers &amp; agreements →
            </Link>
          )}
          {requestType === "forex" && (
            <Link
              href={`/forex/${need.request_id}`}
              className="rounded-md border border-paper-300 bg-paper-50 px-3 py-1.5 text-xs font-medium text-ink-900 hover:bg-paper-100"
            >
              Open Forex offers &amp; agreements →
            </Link>
          )}
          <NeedModerationActions needId={need.request_id} currentStatus={need.status} />
        </div>
      </div>

      {/* Overview Cards */}
      <div className="grid gap-4 md:grid-cols-4">
        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Status</span>
            <div className="mt-2">
              <Badge variant={STATUS_VARIANT[need.status] || "neutral"} className="capitalize">
                {need.status}
              </Badge>
            </div>
          </CardContent>
        </Card>

        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Budget</span>
            <p className="mt-2 text-xl font-bold text-ink-950">
              {formatAmount(need.budget, need.currency || "UGX")}
            </p>
          </CardContent>
        </Card>

        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Category & Location</span>
            <p className="mt-2 text-sm font-semibold capitalize text-ink-900">
              {need.category || need.category_slug?.replace(/_/g, " ")}
            </p>
            <p className="text-xs text-ink-500">
              {need.location ? `${need.location}, ` : ""}
              {need.country}
            </p>
          </CardContent>
        </Card>

        <Card>
          <CardContent className="pt-6">
            <span className="text-xs font-medium text-ink-500">Offers & Reveals</span>
            <p className="mt-2 text-xl font-bold text-ink-950">
              {offers?.length ?? 0}
              <span className="text-xs font-normal text-ink-500">
                {" "}offers · {reveals?.length ?? 0} revealed
              </span>
            </p>
          </CardContent>
        </Card>
      </div>

      {/* Requester & Specification Details */}
      <div className="grid gap-6 md:grid-cols-3">
        <Card className="md:col-span-2">
          <CardHeader>
            <CardTitle className="text-sm font-semibold text-ink-900">
              Need Specification & Details
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-4 text-sm text-ink-800">
            <div>
              <span className="text-xs font-medium text-ink-500">Specification</span>
              <p className="mt-1 whitespace-pre-wrap rounded-md bg-paper-100 p-3 text-xs font-mono">
                {need.specification || "No detailed specification provided."}
              </p>
            </div>

            <div className="grid grid-cols-2 gap-4 text-xs">
              <div>
                <span className="text-ink-500">Urgency:</span>
                <span className="ml-2 font-medium capitalize text-ink-900">{need.urgency || "Flexible"}</span>
              </div>
              <div>
                <span className="text-ink-500">Capability Slug:</span>
                <span className="ml-2 font-mono text-ink-900">{need.capability_slug || "None"}</span>
              </div>
              <div>
                <span className="text-ink-500">Views:</span>
                <span className="ml-2 font-medium text-ink-900">{need.views_count ?? 0}</span>
              </div>
              <div>
                <span className="text-ink-500">Expires At:</span>
                <span className="ml-2 text-ink-900">
                  {need.expires_at ? formatDateTime(need.expires_at) : "No expiry"}
                </span>
              </div>
            </div>

            {requestType === "loan" && (
              <div className="rounded-md border border-paper-300 bg-paper-50 p-3 text-xs space-y-2">
                <p className="font-semibold text-ink-900">Loans and Financing Details</p>
                <div className="grid grid-cols-2 gap-2">
                  <div>
                    <span className="text-ink-500">Loan Category:</span>{" "}
                    <span className="font-medium text-ink-900">
                      {String(details.loan_category ?? "—")}
                    </span>
                  </div>
                  <div>
                    <span className="text-ink-500">Duration:</span>{" "}
                    <span className="font-medium text-ink-900">
                      {details.duration_months ? `${details.duration_months} months` : "—"}
                    </span>
                  </div>
                  <div>
                    <span className="text-ink-500">Repayment Plan:</span>{" "}
                    <span className="font-medium capitalize text-ink-900">
                      {String(details.preferred_repayment_plan ?? "—")}
                    </span>
                  </div>
                  <div>
                    <span className="text-ink-500">Collateral:</span>{" "}
                    <span className="font-medium text-ink-900">
                      {details.has_collateral ? "Yes" : "No"}
                    </span>
                  </div>
                </div>
              </div>
            )}

            {requestType === "forex" && (
              <div className="rounded-md border border-paper-300 bg-paper-50 p-3 text-xs space-y-2">
                <p className="font-semibold text-ink-900">Forex and Money Services Details</p>
                <div className="grid grid-cols-2 gap-2">
                  <div>
                    <span className="text-ink-500">Pair:</span>{" "}
                    <span className="font-medium text-ink-900">
                      {String(details.currency_held ?? "—")} → {String(details.currency_needed ?? "—")}
                    </span>
                  </div>
                  <div>
                    <span className="text-ink-500">Preferred Rate:</span>{" "}
                    <span className="font-medium text-ink-900">
                      {details.preferred_rate != null ? String(details.preferred_rate) : "Market / Open"}
                    </span>
                  </div>
                  <div>
                    <span className="text-ink-500">Settlement:</span>{" "}
                    <span className="font-medium text-ink-900">
                      {String(details.settlement_preference ?? "—")}
                    </span>
                  </div>
                  <div>
                    <span className="text-ink-500">Urgent:</span>{" "}
                    <span className="font-medium text-ink-900">
                      {details.is_urgent ? "Yes" : "No"}
                    </span>
                  </div>
                </div>
              </div>
            )}
          </CardContent>
        </Card>

        <Card>
          <CardHeader>
            <CardTitle className="text-sm font-semibold text-ink-900 flex items-center gap-2">
              <User className="h-4 w-4" /> Requester Info
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3 text-xs">
            {requester ? (
              <>
                <div>
                  <span className="text-ink-500">Name:</span>
                  <Link
                    href={`/users/${requester.id}`}
                    className="ml-2 font-medium text-ink-900 hover:underline"
                  >
                    {requester.full_name || "User"}
                  </Link>
                </div>
                <div>
                  <span className="text-ink-500">Phone:</span>
                  <span className="ml-2 text-ink-900">{requester.phone || "—"}</span>
                </div>
                <div>
                  <span className="text-ink-500">Location:</span>
                  <span className="ml-2 text-ink-900">
                    {requester.district ? `${requester.district}, ` : ""}
                    {requester.country}
                  </span>
                </div>
              </>
            ) : (
              <p className="italic text-ink-400">Public / Seeded listing</p>
            )}
          </CardContent>
        </Card>
      </div>

      {/* Competing Offers Table */}
      <Card>
        <CardHeader>
          <CardTitle className="text-sm font-semibold text-ink-900 flex items-center gap-2">
            <Handshake className="h-4 w-4" /> Competing Provider Offers ({offers?.length ?? 0})
          </CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Provider</TableHead>
                <TableHead>Identity</TableHead>
                <TableHead>Price</TableHead>
                <TableHead>Timeline</TableHead>
                <TableHead>Message</TableHead>
                <TableHead>Terms Locked</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Offered</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {!offers?.length ? (
                <TableRow>
                  <TableCell colSpan={8} className="py-6 text-center text-xs text-ink-500">
                    No offers submitted for this need yet.
                  </TableCell>
                </TableRow>
              ) : (
                offers.map((offer) => {
                  const provider = offer.offer_maker_id
                    ? makerById.get(offer.offer_maker_id)
                    : null;
                  return (
                    <TableRow key={offer.id}>
                      <TableCell>
                        {provider ? (
                          <Link
                            href={`/providers/${provider.id}`}
                            className="font-medium text-ink-900 hover:underline"
                          >
                            {offer.provider_display_name || provider.full_name || "Provider"}
                          </Link>
                        ) : (
                          <span className="text-xs text-ink-500">{offer.provider_display_name || "Provider"}</span>
                        )}
                        <p className="text-[11px] text-ink-500">{provider?.phone || ""}</p>
                      </TableCell>
                      <TableCell className="text-xs capitalize text-ink-700">
                        {offer.provider_identity_type || "individual"}
                      </TableCell>
                      <TableCell className="text-xs font-semibold text-ink-900">
                        {formatAmount(offer.price, offer.currency || "UGX")}
                      </TableCell>
                      <TableCell className="text-xs text-ink-700">
                        {offer.timeline_text || "—"}
                      </TableCell>
                      <TableCell className="max-w-[200px] text-xs text-ink-700 truncate" title={offer.message}>
                        {offer.message || "—"}
                      </TableCell>
                      <TableCell className="text-xs text-ink-500">
                        {offer.terms_locked_at ? formatDateTime(offer.terms_locked_at) : "Unlocked"}
                      </TableCell>
                      <TableCell>
                        <Badge variant={STATUS_VARIANT[offer.status] || "neutral"} className="capitalize">
                          {offer.status}
                        </Badge>
                      </TableCell>
                      <TableCell className="text-xs text-ink-500">
                        {formatDateTime(offer.offered_at)}
                      </TableCell>
                    </TableRow>
                  );
                })
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      {/* Contact Reveals Table */}
      {reveals && reveals.length > 0 && (
        <Card>
          <CardHeader>
            <CardTitle className="text-sm font-semibold text-ink-900 flex items-center gap-2">
              <PhoneCall className="h-4 w-4" /> Contact Details Unlocks ({reveals.length})
            </CardTitle>
          </CardHeader>
          <CardContent className="p-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Unlocked By</TableHead>
                  <TableHead>Provider Revealed</TableHead>
                  <TableHead>Requester</TableHead>
                  <TableHead>Unlocked At</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {reveals.map((rev) => {
                  const prov = rev.provider_id ? partyById.get(rev.provider_id) : null;
                  const req = rev.requester_id ? partyById.get(rev.requester_id) : null;
                  return (
                    <TableRow key={rev.id}>
                      <TableCell className="text-xs font-mono text-ink-700">
                        {rev.unlocked_by === rev.requester_id ? "Requester" : "Provider"}
                      </TableCell>
                      <TableCell>
                        {prov ? (
                          <Link href={`/providers/${prov.id}`} className="font-medium text-ink-900 hover:underline">
                            {prov.full_name || "Provider"}
                          </Link>
                        ) : (
                          <span className="text-xs text-ink-500">Provider</span>
                        )}
                        <p className="text-[11px] text-ink-500">{prov?.phone || "—"}</p>
                      </TableCell>
                      <TableCell>
                        {req ? (
                          <Link href={`/users/${req.id}`} className="font-medium text-ink-900 hover:underline">
                            {req.full_name || "Requester"}
                          </Link>
                        ) : (
                          <span className="text-xs text-ink-500">Requester</span>
                        )}
                        <p className="text-[11px] text-ink-500">{req?.phone || "—"}</p>
                      </TableCell>
                      <TableCell className="text-xs text-ink-500">
                        {formatDateTime(rev.unlocked_at)}
                      </TableCell>
                    </TableRow>
                  );
                })}
              </TableBody>
            </Table>
          </CardContent>
        </Card>
      )}
    </div>
  );
}
