"use client";

import { Fragment, useMemo, useState } from "react";
import Link from "next/link";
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

type Category = {
  slug: string;
  name: string;
  icon: string;
  sort_order: number;
  verification_tier: string;
  is_active: boolean;
  allowed_plans: string[];
};

type Country = {
  code: string;
  name: string;
  is_active: boolean;
};

type CountryOverride = {
  category_slug: string;
  country_code: string;
  is_enabled: boolean;
};

const legacyCategorySlugs = new Set([
  "events_celebrations",
  "music_video",
  "weddings_celebrations",
]);

export function CategoryMarketControl({
  categories,
  countries,
  countryOverrides,
  requestedPostsBySlug,
}: {
  categories: Category[];
  countries: Country[];
  countryOverrides: CountryOverride[];
  requestedPostsBySlug: Record<string, number>;
}) {
  const router = useRouter();
  const [categoryRows, setCategoryRows] = useState(categories);
  const [loadingSlug, setLoadingSlug] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const arrangedCategoryRows = useMemo(() => {
    const tierRank: Record<string, number> = { A: 0, B: 1, C: 2 };

    return categoryRows
      .filter((category) => !legacyCategorySlugs.has(category.slug))
      .sort((first, second) => {
        const tierDifference =
          (tierRank[first.verification_tier] ?? 3) -
          (tierRank[second.verification_tier] ?? 3);
        if (tierDifference !== 0) return tierDifference;
        const requestedPostsDifference =
          (requestedPostsBySlug[second.slug] ?? 0) -
          (requestedPostsBySlug[first.slug] ?? 0);
        if (requestedPostsDifference !== 0) return requestedPostsDifference;
        if (first.is_active !== second.is_active) {
          return Number(second.is_active) - Number(first.is_active);
        }
        if (first.sort_order !== second.sort_order) {
          return first.sort_order - second.sort_order;
        }
        return first.name.localeCompare(second.name);
      });
  }, [categoryRows, requestedPostsBySlug]);

  const tierRows = useMemo(
    () =>
      ["A", "B", "C"].map((tier) => {
        const rows = arrangedCategoryRows.filter(
          (category) => category.verification_tier === tier
        );
        const requestedPosts = rows.reduce(
          (total, category) => total + (requestedPostsBySlug[category.slug] ?? 0),
          0
        );
        return { tier, rows, requestedPosts };
      }),
    [arrangedCategoryRows, requestedPostsBySlug]
  );

  const disabledCountriesBySlug = new Map<string, string[]>();
  for (const override of countryOverrides) {
    if (!override.is_enabled) {
      const list = disabledCountriesBySlug.get(override.category_slug) ?? [];
      list.push(override.country_code);
      disabledCountriesBySlug.set(override.category_slug, list);
    }
  }
  const launchedCount = countries.filter((c) => c.is_active).length;

  async function toggleCategory(category: Category) {
    const isActive = !category.is_active;
    setLoadingSlug(category.slug);
    setError(null);
    try {
      const response = await fetch(`/api/admin/settings/categories/${category.slug}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ is_active: isActive }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error ?? "Could not update category.");
      setCategoryRows((rows) =>
        rows.map((row) => (row.slug === category.slug ? { ...row, is_active: isActive } : row))
      );
      router.refresh();
    } catch (saveError) {
      setError(saveError instanceof Error ? saveError.message : "Could not update category.");
    } finally {
      setLoadingSlug(null);
    }
  }

  return (
    <div className="space-y-4">
      {error ? (
        <p role="alert" className="rounded-md border border-clay-alert/30 bg-clay-alert/5 p-3 text-sm text-clay-alert">
          {error}
        </p>
      ) : null}

      <p className="text-xs text-ink-500">
        Overview of marketplace categories. Toggle a category globally here, or click any category
        to configure verification tier, plan access, per-country availability, and capabilities.
      </p>

      <div className="rounded-md border border-paper-300 bg-white">
        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>Category</TableHead>
              <TableHead>Tier</TableHead>
              <TableHead>Plans</TableHead>
              <TableHead>Markets</TableHead>
              <TableHead>Requested Posts</TableHead>
              <TableHead>Status</TableHead>
              <TableHead className="text-right">Controls</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {tierRows.map(({ tier, rows, requestedPosts }) => (
              <Fragment key={`tier-${tier}`}>
                <TableRow className="bg-paper-100">
                  <TableCell colSpan={7} className="py-2 font-semibold text-ink-900">
                    Tier {tier}
                    <span className="ml-2 text-xs font-normal text-ink-500">
                      {rows.length} categories · {requestedPosts} active requested posts
                    </span>
                  </TableCell>
                </TableRow>
                {rows.map((category) => {
                  const disabledCountries =
                    disabledCountriesBySlug.get(category.slug) ?? [];
                  const planSummary =
                    category.allowed_plans.length === 3
                      ? "All plans"
                      : category.allowed_plans.length === 0
                        ? "None"
                        : category.allowed_plans.join(", ");

                  return (
                    <TableRow key={category.slug}>
                      <TableCell>
                        <Link
                          href={`/categories/${category.slug}`}
                          className="font-medium text-ink-900 hover:underline"
                        >
                          {category.icon} {category.name}
                        </Link>
                        <p className="font-mono text-[10px] text-ink-500">{category.slug}</p>
                      </TableCell>
                      <TableCell>
                        <Badge variant="neutral">Tier {category.verification_tier}</Badge>
                      </TableCell>
                      <TableCell className="text-xs capitalize text-ink-700">
                        {planSummary}
                      </TableCell>
                      <TableCell className="text-xs text-ink-600">
                        {!category.is_active ? (
                          <span className="text-ink-400">Hidden globally</span>
                        ) : disabledCountries.length > 0 ? (
                          <span>Off in {disabledCountries.join(", ")}</span>
                        ) : (
                          <span>All {launchedCount} launched</span>
                        )}
                      </TableCell>
                      <TableCell className="text-xs font-medium text-ink-700">
                        {requestedPostsBySlug[category.slug] ?? 0}
                      </TableCell>
                      <TableCell>
                        <Badge variant={category.is_active ? "confirm" : "neutral"}>
                          {category.is_active ? "On" : "Off"}
                        </Badge>
                      </TableCell>
                      <TableCell className="text-right">
                        <div className="flex items-center justify-end gap-2">
                          <Button
                            size="sm"
                            variant={category.is_active ? "outline" : "confirm"}
                            disabled={loadingSlug !== null}
                            onClick={() => toggleCategory(category)}
                          >
                            {loadingSlug === category.slug
                              ? "Saving…"
                              : category.is_active
                                ? "Turn off"
                                : "Turn on"}
                          </Button>
                          <Link
                            href={`/categories/${category.slug}`}
                            className="rounded-md border border-paper-300 px-2.5 py-1 text-xs font-medium text-ink-800 hover:bg-paper-100"
                          >
                            Configure →
                          </Link>
                        </div>
                      </TableCell>
                    </TableRow>
                  );
                })}
              </Fragment>
            ))}
            {!categoryRows.length ? (
              <TableRow>
                <TableCell colSpan={7} className="py-6 text-center text-xs text-ink-500">
                  No categories found.
                </TableCell>
              </TableRow>
            ) : null}
          </TableBody>
        </Table>
      </div>
    </div>
  );
}
