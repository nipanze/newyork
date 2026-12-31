"use client";

import { useCallback, useEffect, useState } from "react";
import Link from "next/link";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { getCountryFlag } from "@/lib/country-flags";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { formatDateTime } from "@/lib/utils";

type Registration = {
  id: string;
  user_id: string;
  category_slug: string;
  identity_type: "individual" | "company";
  service_slugs: string[];
  registration_reference: string;
  status: string;
  verification_status: string;
  activation_status: string;
  verification_reason: string | null;
  submitted_at: string | null;
  provider: { id: string; full_name: string | null; phone: string | null; country: string | null } | null;
  category: { slug: string; name: string } | null;
  latest_payment: {
    amount_minor_units: number | string;
    currency_code: string;
    provider_tx_ref: string;
    status: string;
    webhook_verified_at: string | null;
    created_at: string;
  } | null;
};

type RegistrationResponse = {
  rows: Registration[];
  page: number;
  pageSize: number;
  total: number;
};

const VERIFICATION_LABELS: Record<string, string> = {
  pending: "Pending review",
  approved: "Approved",
  changes_required: "Changes required",
  rejected: "Rejected",
  not_submitted: "Not submitted",
};

const STATUS_VARIANTS: Record<string, "confirm" | "signal" | "alert" | "neutral"> = {
  active: "confirm",
  approved: "confirm",
  successful: "confirm",
  payment_confirmed: "confirm",
  suspended: "alert",
  rejected: "alert",
  failed: "alert",
  reversed: "alert",
  pending: "signal",
  payment_pending: "signal",
  cancelled: "neutral",
};

export function ProviderCategoryRegistrationManager() {
  const [rows, setRows] = useState<Registration[]>([]);
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(50);
  const [total, setTotal] = useState(0);
  const [status, setStatus] = useState("pending");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [reasonDrafts, setReasonDrafts] = useState<Record<string, string>>({});
  const [actionErrors, setActionErrors] = useState<Record<string, string>>({});

  const loadRows = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const query = new URLSearchParams({ page: String(page), status });
      const response = await fetch(`/api/admin/provider-category-registrations?${query}`);
      const body = await response.json();
      if (!response.ok) throw new Error(body.error || "Could not load category registrations.");
      const result = body as RegistrationResponse;
      setRows(result.rows);
      setPageSize(result.pageSize);
      setTotal(result.total);
    } catch (loadError) {
      setError(
        loadError instanceof Error ? loadError.message : "Could not load category registrations."
      );
    } finally {
      setLoading(false);
    }
  }, [page, status]);

  useEffect(() => {
    void loadRows();
  }, [loadRows]);

  async function submitAction(registration: Registration, action: string) {
    const reason = reasonDrafts[registration.id]?.trim() ?? "";
    if (["request_changes", "reject", "suspend"].includes(action) && !reason) {
      setActionErrors((current) => ({
        ...current,
        [registration.id]: "Enter a reason before submitting this action.",
      }));
      return;
    }
    if (
      ["reject", "suspend"].includes(action) &&
      !window.confirm(
        action === "reject"
          ? "Reject this provider category registration?"
          : "Suspend this provider category activation?"
      )
    ) {
      return;
    }

    setBusyId(registration.id);
    setActionErrors((current) => ({ ...current, [registration.id]: "" }));
    try {
      const response = await fetch("/api/admin/provider-category-registrations", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          registration_id: registration.id,
          action,
          reason: reason || undefined,
        }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error || "Could not update this registration.");
      setReasonDrafts((current) => ({ ...current, [registration.id]: "" }));
      await loadRows();
    } catch (actionError) {
      setActionErrors((current) => ({
        ...current,
        [registration.id]:
          actionError instanceof Error ? actionError.message : "Could not update this registration.",
      }));
    } finally {
      setBusyId(null);
    }
  }

  const pageCount = Math.max(1, Math.ceil(total / pageSize));

  return (
    <div className="space-y-4">
      <Card>
        <CardHeader className="gap-3 sm:flex-row sm:items-center sm:justify-between">
          <div>
            <CardTitle className="text-lg">Provider Category Activations</CardTitle>
            <CardDescription className="mt-1">
              Review provider registrations, monitor confirmed purchase status, and suspend or restore active category access.
            </CardDescription>
          </div>
          <label className="flex items-center gap-2 text-xs text-ink-600">
            Verification
            <select
              aria-label="Filter by verification status"
              value={status}
              onChange={(event) => {
                setStatus(event.target.value);
                setPage(1);
              }}
              className="h-9 rounded-md border border-paper-300 bg-white px-2 text-xs text-ink-800"
            >
              <option value="pending">Pending review</option>
              <option value="approved">Approved</option>
              <option value="changes_required">Changes required</option>
              <option value="rejected">Rejected</option>
              <option value="all">All registrations</option>
            </select>
          </label>
        </CardHeader>
        <CardContent className="border-t border-paper-200 p-4 text-xs text-ink-600">
          Payment status is read-only here: only server-verified payment results can confirm a purchase.
          Review provider documents in{" "}
          <Link href="/verifications?tab=company" className="font-medium underline">
            Verifications
          </Link>
          .
        </CardContent>
      </Card>

      {error && (
        <Card className="border-clay-alert/40">
          <CardContent className="p-4">
            <p role="alert" className="text-sm text-clay-alert">{error}</p>
            <Button size="sm" variant="outline" className="mt-3" onClick={() => void loadRows()}>
              Retry
            </Button>
          </CardContent>
        </Card>
      )}

      <Card>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Provider / category</TableHead>
                <TableHead>Verification</TableHead>
                <TableHead>Purchase / activation</TableHead>
                <TableHead>Submitted</TableHead>
                <TableHead>Admin action</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {loading ? (
                <TableRow>
                  <TableCell colSpan={5} className="py-8 text-center text-sm text-ink-500">
                    Loading category registrations…
                  </TableCell>
                </TableRow>
              ) : rows.length ? (
                rows.map((registration) => {
                  const verificationStatus = registration.verification_status || "not_submitted";
                  const activationStatus = registration.activation_status || "inactive";
                  const canReview = ["pending", "changes_required"].includes(verificationStatus);
                  const reasonRequired = canReview || activationStatus === "active";
                  const actionError = actionErrors[registration.id];
                  const busy = busyId === registration.id;
                  const payment = registration.latest_payment;

                  return (
                    <TableRow key={registration.id} className="align-top">
                      <TableCell className="min-w-52">
                        <Link
                          href={`/providers/${registration.user_id}`}
                          className="font-medium text-ink-900 hover:underline"
                        >
                          {registration.provider?.full_name || "Provider"}
                        </Link>
                        <p className="mt-0.5 text-[11px] text-ink-500">
                          {registration.provider?.country ? (
                            <>
                              {getCountryFlag(registration.provider.country)} {registration.provider.country}
                            </>
                          ) : "—"}
                          {registration.provider?.phone ? ` · ${registration.provider.phone}` : ""}
                        </p>
                        <Link
                          href={`/categories/${registration.category_slug}`}
                          className="mt-2 block text-xs text-ink-700 hover:underline"
                        >
                          {registration.category?.name || registration.category_slug}
                          {" · "}
                          {registration.identity_type === "company" ? "Business / Organization" : "Individual"}
                        </Link>
                        <p className="mt-1 font-mono text-[10px] text-ink-400">
                          {registration.registration_reference}
                        </p>
                      </TableCell>
                      <TableCell className="min-w-40">
                        <Badge variant={STATUS_VARIANTS[verificationStatus] ?? "neutral"}>
                          {VERIFICATION_LABELS[verificationStatus] ?? verificationStatus.replace(/_/g, " ")}
                        </Badge>
                        {registration.verification_reason && (
                          <p className="mt-2 max-w-56 text-[11px] text-ink-600">
                            {registration.verification_reason}
                          </p>
                        )}
                      </TableCell>
                      <TableCell className="min-w-48">
                        {payment ? (
                          <>
                            <Badge variant={STATUS_VARIANTS[payment.status] ?? "neutral"}>
                              Payment {payment.status}
                            </Badge>
                            <p className="mt-1 text-[11px] text-ink-700">
                              {payment.amount_minor_units} {payment.currency_code} minor units
                            </p>
                            <p className="max-w-48 truncate font-mono text-[10px] text-ink-500" title={payment.provider_tx_ref}>
                              Ref: {payment.provider_tx_ref}
                            </p>
                            {payment.webhook_verified_at && (
                              <p className="mt-1 text-[10px] text-ink-500">
                                Verified {formatDateTime(payment.webhook_verified_at)}
                              </p>
                            )}
                          </>
                        ) : (
                          <span className="text-xs text-ink-400">No payment recorded</span>
                        )}
                        <p className="mt-2">
                          <Badge variant={STATUS_VARIANTS[activationStatus] ?? "neutral"}>
                            Access {activationStatus.replace(/_/g, " ")}
                          </Badge>
                        </p>
                      </TableCell>
                      <TableCell className="whitespace-nowrap text-xs text-ink-600">
                        {registration.submitted_at ? formatDateTime(registration.submitted_at) : "—"}
                      </TableCell>
                      <TableCell className="min-w-64">
                        <div className="space-y-2">
                          {canReview && (
                            <div className="flex flex-wrap gap-1.5">
                              <Button
                                size="sm"
                                variant="confirm"
                                disabled={busy}
                                onClick={() => void submitAction(registration, "approve")}
                              >
                                {busy ? "Saving…" : "Approve"}
                              </Button>
                              <Button
                                size="sm"
                                variant="outline"
                                disabled={busy}
                                onClick={() => void submitAction(registration, "request_changes")}
                              >
                                Request changes
                              </Button>
                              <Button
                                size="sm"
                                variant="destructive"
                                disabled={busy}
                                onClick={() => void submitAction(registration, "reject")}
                              >
                                Reject
                              </Button>
                            </div>
                          )}
                          {activationStatus === "active" && (
                            <Button
                              size="sm"
                              variant="destructive"
                              disabled={busy}
                              onClick={() => void submitAction(registration, "suspend")}
                            >
                              Suspend category access
                            </Button>
                          )}
                          {activationStatus === "suspended" && (
                            <Button
                              size="sm"
                              variant="confirm"
                              disabled={busy}
                              onClick={() => void submitAction(registration, "restore")}
                            >
                              Restore category access
                            </Button>
                          )}
                          {reasonRequired && (
                            <Input
                              aria-label={`Reason for ${registration.registration_reference}`}
                              value={reasonDrafts[registration.id] ?? ""}
                              maxLength={500}
                              onChange={(event) =>
                                setReasonDrafts((current) => ({
                                  ...current,
                                  [registration.id]: event.target.value,
                                }))
                              }
                              placeholder={
                                activationStatus === "active"
                                  ? "Reason for suspension"
                                  : "Reason for changes or rejection"
                              }
                              className="h-8 text-xs"
                            />
                          )}
                          {actionError && (
                            <p role="alert" className="text-[11px] text-clay-alert">{actionError}</p>
                          )}
                          {!canReview && activationStatus !== "active" && activationStatus !== "suspended" && (
                            <span className="text-xs text-ink-400">No action available.</span>
                          )}
                        </div>
                      </TableCell>
                    </TableRow>
                  );
                })
              ) : (
                <TableRow>
                  <TableCell colSpan={5} className="py-8 text-center text-sm text-ink-500">
                    No registrations match this filter.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      <div className="flex items-center justify-between text-xs text-ink-500">
        <span>
          {total === 0 ? "0 registrations" : `${(page - 1) * pageSize + 1}–${Math.min(page * pageSize, total)} of ${total}`}
        </span>
        <div className="flex gap-2">
          <Button
            size="sm"
            variant="outline"
            disabled={page <= 1 || loading}
            onClick={() => setPage((current) => current - 1)}
          >
            Previous
          </Button>
          <Button
            size="sm"
            variant="outline"
            disabled={page >= pageCount || loading}
            onClick={() => setPage((current) => current + 1)}
          >
            Next
          </Button>
        </div>
      </div>
    </div>
  );
}
