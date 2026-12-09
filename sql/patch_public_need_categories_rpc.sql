-- Replace the public category RPC with its updated return columns.

DROP FUNCTION IF EXISTS public.get_public_need_categories(TEXT);

CREATE FUNCTION public.get_public_need_categories(p_country_code TEXT)
RETURNS TABLE (
  slug TEXT,
  name TEXT,
  icon TEXT,
  sort_order INTEGER,
  verification_tier TEXT,
  allowed_plans TEXT[]
)
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT
    category.slug,
    category.name,
    category.icon,
    category.sort_order,
    category.verification_tier,
    category.allowed_plans
  FROM public.need_categories AS category
  WHERE category.is_active
    AND private.category_is_enabled_for_country(category.slug, p_country_code)
    AND (
      private.is_admin()
      OR private.category_plan_is_allowed(
        category.slug,
        private.user_subscription_plan(auth.uid())
      )
    )
  ORDER BY category.sort_order, category.name;
$$;

GRANT EXECUTE ON FUNCTION public.get_public_need_categories(TEXT)
  TO anon, authenticated;
