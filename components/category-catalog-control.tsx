"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";

type LoanCategory = { slug: string; name: string; is_active: boolean };
type LoanPurpose = {
  category_slug: string;
  slug: string;
  name: string;
  is_active: boolean;
};
type Currency = {
  code: string;
  name: string;
  is_market_currency: boolean;
  market_country: string | null;
  forex_trading_enabled: boolean;
};
type CatalogType = "loan_category" | "loan_purpose" | "forex_currency";

export function CategoryCatalogControl({
  loanCategories,
  loanPurposes,
  currencies,
  loanError,
  forexError,
  section = "all",
}: {
  loanCategories: LoanCategory[];
  loanPurposes: LoanPurpose[];
  currencies: Currency[];
  loanError: { message: string; code?: string } | null;
  forexError: { message: string; code?: string } | null;
  section?: "all" | "loans" | "forex";
}) {
  const router = useRouter();
  const [loadingKey, setLoadingKey] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function setActive(
    catalog: CatalogType,
    slug: string,
    active: boolean,
    categorySlug?: string
  ) {
    const key = `${catalog}:${categorySlug ?? ""}:${slug}`;
    setLoadingKey(key);
    setError(null);
    try {
      const response = await fetch("/api/admin/category-catalog", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          catalog,
          slug,
          is_active: active,
          ...(categorySlug ? { category_slug: categorySlug } : {}),
        }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update catalog item.");
      router.refresh();
    } catch (saveError) {
      setError(saveError instanceof Error ? saveError.message : "Could not update catalog item.");
    } finally {
      setLoadingKey(null);
    }
  }

  const missingLoanCatalog =
    loanError?.code === "42P01" ||
    loanError?.code === "PGRST205" ||
    /loan_product_categories|loan_product_purposes/i.test(loanError?.message ?? "");
  const missingForexCatalog =
    forexError?.code === "42P01" ||
    forexError?.code === "PGRST205" ||
    /currencies/i.test(forexError?.message ?? "");

  return (
    <div className="space-y-6">
      {error ? (
        <p role="alert" className="rounded-md border border-clay-alert/30 bg-clay-alert/5 p-3 text-sm text-clay-alert">
          {error}
        </p>
      ) : null}

      {section !== "forex" ? (
      <section className="space-y-3">
        <div>
          <h2 className="text-sm font-semibold text-ink-900">Loan categories and purposes</h2>
          <p className="mt-1 text-xs text-ink-500">
            Enable or disable the categories and purposes available in loan product listings.
          </p>
        </div>
        {loanError ? (
          <CatalogMessage
            message={
              missingLoanCatalog
                ? "Loan category catalog is not installed. Apply the loan product catalog SQL updates."
                : `Could not load loan categories: ${loanError.message}`
            }
          />
        ) : (
          <div className="rounded-md border border-paper-300 bg-white">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Category / purpose</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead />
                </TableRow>
              </TableHeader>
              <TableBody>
                {loanCategories.map((category) => (
                  <TableRow key={category.slug}>
                    <TableCell className="font-medium text-ink-900">{category.name}</TableCell>
                    <TableCell>
                      <StatusBadge active={category.is_active} />
                    </TableCell>
                    <TableCell className="text-right">
                      <ToggleButton
                        active={category.is_active}
                        loading={loadingKey === `loan_category::${category.slug}`}
                        disabled={loadingKey !== null}
                        onClick={() =>
                          setActive("loan_category", category.slug, !category.is_active)
                        }
                      />
                    </TableCell>
                  </TableRow>
                ))}
                {loanPurposes.map((purpose) => (
                  <TableRow key={`${purpose.category_slug}:${purpose.slug}`}>
                    <TableCell className="pl-8 text-ink-700">
                      {purpose.name}
                      <span className="ml-2 text-[10px] text-ink-400">
                        {purpose.category_slug.replace(/_/g, " ")}
                      </span>
                    </TableCell>
                    <TableCell>
                      <StatusBadge active={purpose.is_active} />
                    </TableCell>
                    <TableCell className="text-right">
                      <ToggleButton
                        active={purpose.is_active}
                        loading={
                          loadingKey ===
                          `loan_purpose:${purpose.category_slug}:${purpose.slug}`
                        }
                        disabled={loadingKey !== null}
                        onClick={() =>
                          setActive(
                            "loan_purpose",
                            purpose.slug,
                            !purpose.is_active,
                            purpose.category_slug
                          )
                        }
                      />
                    </TableCell>
                  </TableRow>
                ))}
                {!loanCategories.length && !loanPurposes.length ? (
                  <TableRow>
                    <TableCell colSpan={3} className="py-6 text-center text-xs text-ink-500">
                      No loan categories found.
                    </TableCell>
                  </TableRow>
                ) : null}
              </TableBody>
            </Table>
          </div>
        )}
      </section>
      ) : null}

      {section !== "loans" ? (
      <section className="space-y-3">
        <div>
          <h2 className="text-sm font-semibold text-ink-900">Forex currencies</h2>
          <p className="mt-1 text-xs text-ink-500">
            Only enabled currencies can be used to create Forex requests and offers.
          </p>
        </div>
        {forexError ? (
          <CatalogMessage
            message={
              missingForexCatalog
                ? "Forex currency catalog is not installed. Apply the Forex schema updates."
                : `Could not load Forex currencies: ${forexError.message}`
            }
          />
        ) : (
          <div className="rounded-md border border-paper-300 bg-white">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Currency</TableHead>
                  <TableHead>Market</TableHead>
                  <TableHead>Status</TableHead>
                  <TableHead />
                </TableRow>
              </TableHeader>
              <TableBody>
                {currencies.map((currency) => (
                  <TableRow key={currency.code}>
                    <TableCell>
                      <p className="font-medium text-ink-900">
                        {currency.code} — {currency.name}
                      </p>
                    </TableCell>
                    <TableCell className="text-xs text-ink-600">
                      {currency.is_market_currency
                        ? currency.market_country ?? "Market currency"
                        : "Other"}
                    </TableCell>
                    <TableCell>
                      <StatusBadge active={currency.forex_trading_enabled} />
                    </TableCell>
                    <TableCell className="text-right">
                      <ToggleButton
                        active={currency.forex_trading_enabled}
                        loading={loadingKey === `forex_currency::${currency.code}`}
                        disabled={loadingKey !== null}
                        onClick={() =>
                          setActive(
                            "forex_currency",
                            currency.code,
                            !currency.forex_trading_enabled
                          )
                        }
                      />
                    </TableCell>
                  </TableRow>
                ))}
                {!currencies.length ? (
                  <TableRow>
                    <TableCell colSpan={4} className="py-6 text-center text-xs text-ink-500">
                      No Forex currencies found.
                    </TableCell>
                  </TableRow>
                ) : null}
              </TableBody>
            </Table>
          </div>
        )}
      </section>
      ) : null}
    </div>
  );
}

function StatusBadge({ active }: { active: boolean }) {
  return <Badge variant={active ? "confirm" : "neutral"}>{active ? "On" : "Off"}</Badge>;
}

function ToggleButton({
  active,
  loading,
  disabled,
  onClick,
}: {
  active: boolean;
  loading: boolean;
  disabled: boolean;
  onClick: () => void;
}) {
  return (
    <Button
      size="sm"
      variant={active ? "outline" : "confirm"}
      disabled={disabled}
      onClick={onClick}
    >
      {loading ? "Saving…" : active ? "Turn off" : "Turn on"}
    </Button>
  );
}

function CatalogMessage({ message }: { message: string }) {
  return (
    <p role="alert" className="rounded-md border border-clay-alert/30 bg-clay-alert/5 p-3 text-sm text-clay-alert">
      {message}
    </p>
  );
}
