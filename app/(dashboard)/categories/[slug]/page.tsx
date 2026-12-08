import Link from "next/link";
import { notFound } from "next/navigation";
import { ArrowLeft } from "lucide-react";
import { createClient } from "@/lib/supabase/server";
import { Header } from "@/components/header";
import { CategoryDetailControl } from "@/components/category-detail-control";

export const dynamic = "force-dynamic";

export default async function CategoryDetailPage({
  params,
}: {
  params: Promise<{ slug: string }>;
}) {
  const { slug } = await params;
  const supabase = await createClient();

  const [
    { data: category, error: categoryError },
    { data: countries, error: countriesError },
    { data: countryOverrides, error: overridesError },
    { data: capabilities, error: capabilitiesError },
  ] = await Promise.all([
    supabase
      .from("need_categories")
      .select("slug, name, icon, description, verification_tier, is_active, allowed_plans")
      .eq("slug", slug)
      .maybeSingle(),
    supabase.from("countries").select("code, name, is_active").order("name"),
    (supabase as any)
      .from("need_category_country_settings")
      .select("country_code, is_enabled")
      .eq("category_slug", slug),
    supabase
      .from("need_capabilities")
      .select("slug, name, verification_policy, is_active")
      .eq("category_slug", slug)
      .order("name"),
  ]);

  if (categoryError) throw new Error(`Could not load category: ${categoryError.message}`);
  if (!category) notFound();
  if (countriesError) throw new Error(`Could not load markets: ${countriesError.message}`);
  if (overridesError) throw new Error(`Could not load market settings: ${overridesError.message}`);
  if (capabilitiesError) throw new Error(`Could not load capabilities: ${capabilitiesError.message}`);

  return (
    <div className="flex-1 space-y-6 p-6">
      <div>
        <Link
          href="/categories"
          className="inline-flex items-center gap-1 text-xs text-ink-500 hover:text-ink-900"
        >
          <ArrowLeft className="h-3 w-3" /> Back to Categories
        </Link>
      </div>

      <Header
        title={`${category.icon ? `${category.icon} ` : ""}${category.name}`}
        description={
          category.description ||
          `Control global status, verification tier, plan access, per-country availability, and capabilities for ${category.slug}.`
        }
      />

      <CategoryDetailControl
        category={category as any}
        countries={countries ?? []}
        countryOverrides={countryOverrides ?? []}
        capabilities={(capabilities ?? []) as any}
      />
    </div>
  );
}
