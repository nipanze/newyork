import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

/** Formats a minor-unit-free integer amount with its currency code, e.g. formatAmount(5000000, "UGX") -> "UGX 5,000,000" */
export function formatAmount(amount: number | null | undefined, currencyCode: string | null | undefined) {
  if (amount === null || amount === undefined) return "—";
  const formatted = new Intl.NumberFormat("en-US").format(amount);
  return currencyCode ? `${currencyCode} ${formatted}` : formatted;
}

export function formatTransactionAmount(
  amountMinorUnits: number | null | undefined,
  currencyCode: string | null | undefined,
  currencySymbol?: string | null
) {
  if (amountMinorUnits === null || amountMinorUnits === undefined) return "—";
  const code = currencyCode?.toUpperCase();
  const exponent = code && ["UGX", "RWF"].includes(code) ? 0 : 2;
  const amount = amountMinorUnits / 10 ** exponent;
  const formatted = new Intl.NumberFormat("en-US", {
    maximumFractionDigits: exponent,
  }).format(amount);
  const symbol = currencySymbol?.trim();
  const symbolSuffix = symbol && symbol !== code ? ` (${symbol})` : "";
  return code ? `${code} ${formatted}${symbolSuffix}` : formatted;
}

export const formatCurrency = formatAmount;

export function formatDate(value: string | null | undefined) {
  if (!value) return "—";
  return new Date(value).toLocaleDateString("en-GB", {
    day: "2-digit",
    month: "short",
    year: "numeric",
  });
}

export function formatDateTime(value: string | null | undefined) {
  if (!value) return "—";
  return new Date(value).toLocaleString("en-GB", {
    day: "2-digit",
    month: "short",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
}

export function initials(name: string | null | undefined) {
  if (!name) return "?";
  return name
    .split(" ")
    .filter(Boolean)
    .slice(0, 2)
    .map((p) => p[0]?.toUpperCase())
    .join("");
}
