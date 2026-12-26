"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";

type Requirement = {
  id: string;
  identity_required: boolean;
  phone_required: boolean;
  provider_verification_required: boolean;
  required_evidence: string[] | null;
  expires_after_days: number | null;
  is_active: boolean;
};

type Draft = {
  identity_required: boolean;
  phone_required: boolean;
  provider_verification_required: boolean;
  required_evidence: string;
  expires_after_days: string;
  is_active: boolean;
};

function draftFrom(requirement: Requirement): Draft {
  return {
    identity_required: requirement.identity_required,
    phone_required: requirement.phone_required,
    provider_verification_required: requirement.provider_verification_required,
    required_evidence: (requirement.required_evidence ?? []).join(", "),
    expires_after_days: requirement.expires_after_days?.toString() ?? "",
    is_active: requirement.is_active,
  };
}

export function VerificationRequirementEditor({
  requirement,
}: {
  requirement: Requirement;
}) {
  const router = useRouter();
  const [draft, setDraft] = useState(() => draftFrom(requirement));
  const [savedDraft, setSavedDraft] = useState(() => draftFrom(requirement));
  const [loading, setLoading] = useState(false);
  const [message, setMessage] = useState<{ text: string; error: boolean } | null>(null);

  const parsedExpiry = draft.expires_after_days.trim()
    ? Number(draft.expires_after_days)
    : null;
  const expiryError =
    parsedExpiry !== null &&
    (!Number.isSafeInteger(parsedExpiry) || parsedExpiry <= 0)
      ? "Expiry must be a positive whole number of days."
      : null;
  const dirty = JSON.stringify(draft) !== JSON.stringify(savedDraft);

  async function save() {
    if (expiryError) {
      setMessage({ text: expiryError, error: true });
      return;
    }

    const requiredEvidence = draft.required_evidence
      .split(",")
      .map((key) => key.trim())
      .filter(Boolean);

    setLoading(true);
    setMessage(null);
    try {
      const response = await fetch(`/api/admin/verification-requirements/${requirement.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          identity_required: draft.identity_required,
          phone_required: draft.phone_required,
          provider_verification_required: draft.provider_verification_required,
          required_evidence: requiredEvidence,
          expires_after_days: parsedExpiry,
          is_active: draft.is_active,
        }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not save verification requirements.");
      setSavedDraft(draft);
      setMessage({ text: "Verification requirements saved.", error: false });
      router.refresh();
    } catch (error) {
      setMessage({
        text: error instanceof Error ? error.message : "Could not save verification requirements.",
        error: true,
      });
    } finally {
      setLoading(false);
    }
  }

  return (
    <details className="min-w-52">
      <summary className="cursor-pointer text-xs font-medium text-ink-800 underline">
        Configure client requirements
      </summary>
      <div className="mt-2 min-w-72 space-y-3 rounded-md border border-paper-300 bg-paper-50 p-3">
        <div className="grid gap-2 sm:grid-cols-2">
          {([
            ["identity_required", "Require approved identity verification"],
            ["phone_required", "Require verified phone"],
            ["provider_verification_required", "Require provider verification"],
            ["is_active", "Enforce this rule"],
          ] as const).map(([field, label]) => (
            <label key={field} className="flex items-start gap-2 text-xs text-ink-700">
              <input
                type="checkbox"
                checked={draft[field]}
                disabled={loading}
                onChange={(event) =>
                  setDraft((current) => ({ ...current, [field]: event.target.checked }))
                }
                className="mt-0.5 accent-ink-900"
              />
              {label}
            </label>
          ))}
        </div>
        <label className="block text-xs font-medium text-ink-700">
          Required provider evidence keys
          <Input
            value={draft.required_evidence}
            disabled={loading}
            onChange={(event) =>
              setDraft((current) => ({ ...current, required_evidence: event.target.value }))
            }
            placeholder="key_one, key_two"
            className="mt-1 h-8 text-xs"
          />
          <span className="mt-1 block font-normal text-ink-500">
            Comma-separated keys recognized by the provider app.
          </span>
        </label>
        <label className="block text-xs font-medium text-ink-700">
          Evidence expiry (days; blank means no expiry)
          <Input
            type="number"
            min="1"
            step="1"
            value={draft.expires_after_days}
            disabled={loading}
            onChange={(event) =>
              setDraft((current) => ({ ...current, expires_after_days: event.target.value }))
            }
            className="mt-1 h-8 max-w-40 text-xs"
          />
        </label>
        <div className="flex items-center gap-2">
          <Button size="sm" disabled={!dirty || loading || Boolean(expiryError)} onClick={save}>
            {loading ? "Saving…" : "Save requirements"}
          </Button>
          {message ? (
            <span role={message.error ? "alert" : "status"} className={`text-xs ${message.error ? "text-clay-alert" : "text-teal-confirm"}`}>
              {message.text}
            </span>
          ) : null}
        </div>
      </div>
    </details>
  );
}
