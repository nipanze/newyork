-- Apply the category market guard to remaining market-facing surfaces. Apply after
-- patch_category_market_control.sql and patch_per_country_loan_forex_controls.sql.

BEGIN;

DO $$
BEGIN
  IF to_regprocedure('private.category_is_enabled_for_country(text,text)') IS NULL
     OR to_regclass('public.loan_requests') IS NULL
     OR to_regclass('public.loan_offers') IS NULL
     OR to_regclass('public.v_lender_offers') IS NULL
     OR to_regclass('public.v_user_marketplace_activity') IS NULL THEN
    RAISE EXCEPTION 'Apply the category market control and core loan activity schemas first.';
  END IF;
  IF to_regclass('public.provider_capabilities') IS NULL
     OR to_regclass('public.need_capabilities') IS NULL
     OR to_regclass('public.needs_requests') IS NULL
     OR to_regclass('public.need_offers') IS NULL
     OR to_regclass('public.profiles') IS NULL THEN
    RAISE EXCEPTION 'Apply the provider and Needs schemas before installing the filtered opportunities RPC.';
  END IF;
END;
$$;

-- Keep the established projection and grants while adding the market guard.
DO $$
DECLARE
  v_def TEXT;
BEGIN
  v_def := pg_get_viewdef('public.v_lender_offers'::regclass, true);
  IF v_def NOT ILIKE '%category_is_enabled_for_country%' THEN
    v_def := regexp_replace(v_def, ';\s*$', '');
    EXECUTE 'CREATE OR REPLACE VIEW public.v_lender_offers '
      || 'WITH (security_invoker = true) AS '
      || v_def
      || $filter$ WHERE EXISTS (
           SELECT 1 FROM public.need_categories category
           WHERE category.slug = 'financial_services'
             AND category.is_active
         )
         AND private.category_is_enabled_for_country(
           'financial_services', lr.country
         )$filter$;
  END IF;
END;
$$;

-- The dashboard still returns the user's row, but category activity counters
-- become zero when Loans & Financing is unavailable in that user's market.
CREATE OR REPLACE VIEW public.v_user_marketplace_activity
  WITH (security_invoker = true) AS
SELECT
  p.id AS user_id,
  p.full_name,
  p.country,
  p.account_status,
  COUNT(DISTINCT lr.id) FILTER (
    WHERE lr.borrower_id = p.id AND lr.status = 'active'
      AND EXISTS (SELECT 1 FROM public.need_categories c
                  WHERE c.slug = 'financial_services' AND c.is_active)
      AND private.category_is_enabled_for_country('financial_services', lr.country)
  ) AS active_requests,
  COUNT(DISTINCT lr.id) FILTER (
    WHERE lr.borrower_id = p.id AND lr.status = 'contracted'
      AND EXISTS (SELECT 1 FROM public.need_categories c
                  WHERE c.slug = 'financial_services' AND c.is_active)
      AND private.category_is_enabled_for_country('financial_services', lr.country)
  ) AS contracted_as_borrower,
  COUNT(DISTINCT lr.id) FILTER (
    WHERE lr.borrower_id = p.id AND lr.status = 'expired'
      AND EXISTS (SELECT 1 FROM public.need_categories c
                  WHERE c.slug = 'financial_services' AND c.is_active)
      AND private.category_is_enabled_for_country('financial_services', lr.country)
  ) AS expired_requests,
  COUNT(DISTINCT lo.id) FILTER (
    WHERE lo.lender_id = p.id AND lo.status = 'pending'
      AND EXISTS (SELECT 1 FROM public.need_categories c
                  WHERE c.slug = 'financial_services' AND c.is_active)
      AND private.category_is_enabled_for_country('financial_services', lr.country)
  ) AS pending_offers,
  COUNT(DISTINCT lo.id) FILTER (
    WHERE lo.lender_id = p.id AND lo.status = 'accepted'
      AND EXISTS (SELECT 1 FROM public.need_categories c
                  WHERE c.slug = 'financial_services' AND c.is_active)
      AND private.category_is_enabled_for_country('financial_services', lr.country)
  ) AS accepted_offers,
  s.plan AS subscription_plan,
  s.status AS subscription_status,
  s.expires_at AS subscription_expires_at,
  k.status AS kyc_status
FROM public.profiles p
LEFT JOIN public.subscriptions s ON s.user_id = p.id AND s.status = 'active'
LEFT JOIN public.kyc_verifications k ON k.user_id = p.id
LEFT JOIN public.loan_requests lr ON lr.borrower_id = p.id
LEFT JOIN public.loan_offers lo ON lo.lender_id = p.id
GROUP BY p.id, s.plan, s.status, s.expires_at, k.status;

-- This RPC reads Needs and provider capabilities directly, so it must apply
-- the same market guard instead of relying on v_needs_listings or RLS.
CREATE OR REPLACE FUNCTION public.get_provider_opportunities(
  p_user_id UUID DEFAULT NULL,
  p_limit INT DEFAULT 20
)
RETURNS TABLE (
  capability_slug TEXT,
  capability_name TEXT,
  category_slug TEXT,
  category_name TEXT,
  category_icon TEXT,
  open_needs_count BIGINT,
  latest_need_id UUID,
  latest_need_title TEXT,
  latest_need_budget BIGINT,
  latest_need_currency TEXT,
  latest_need_location TEXT,
  latest_need_created_at TIMESTAMPTZ
)
LANGUAGE PLPGSQL
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_caller UUID := COALESCE(p_user_id, auth.uid());
  v_viewer_country TEXT;
BEGIN
  IF v_caller IS NULL THEN
    RETURN;
  END IF;

  SELECT profile.country INTO v_viewer_country
  FROM public.profiles profile
  WHERE profile.id = v_caller;

  RETURN QUERY
  WITH user_caps AS (
    SELECT pc.capability_slug, nc.name AS capability_name,
           nc.category_slug, cat.name AS category_name,
           cat.icon AS category_icon
    FROM public.provider_capabilities pc
    JOIN public.need_capabilities nc ON nc.slug = pc.capability_slug
    JOIN public.need_categories cat ON cat.slug = nc.category_slug
    JOIN public.profiles provider ON provider.id = pc.user_id
    WHERE pc.user_id = v_caller
      AND pc.is_active
      AND nc.is_active
      AND cat.is_active
      AND private.category_is_enabled_for_country(cat.slug, provider.country)
      AND private.category_is_enabled_for_country(cat.slug, v_viewer_country)
  ),
  matching_needs AS (
    SELECT uc.capability_slug, nr.request_id, nr.title, nr.budget,
           nr.currency, nr.location, nr.listed_at
    FROM user_caps uc
    JOIN public.needs_requests nr
      ON (nr.capability_slug = uc.capability_slug
          OR (nr.capability_slug IS NULL AND nr.category_slug = uc.category_slug))
    WHERE nr.status = 'active'
      AND nr.requester_id IS DISTINCT FROM v_caller
      AND (nr.expires_at IS NULL OR nr.expires_at > NOW())
      AND private.category_is_enabled_for_country(uc.category_slug, nr.country)
      AND NOT EXISTS (
        SELECT 1 FROM public.need_offers nof
        WHERE nof.need_id = nr.request_id AND nof.offer_maker_id = v_caller
      )
  ),
  capability_counts AS (
    SELECT mn.capability_slug, COUNT(*) AS cnt, MAX(mn.listed_at) AS max_listed
    FROM matching_needs mn
    GROUP BY mn.capability_slug
  )
  SELECT uc.capability_slug, uc.capability_name, uc.category_slug,
         uc.category_name, uc.category_icon, cc.cnt,
         latest.request_id, latest.title, latest.budget, latest.currency,
         latest.location, latest.listed_at
  FROM capability_counts cc
  JOIN user_caps uc ON uc.capability_slug = cc.capability_slug
  CROSS JOIN LATERAL (
    SELECT mn.request_id, mn.title, mn.budget, mn.currency, mn.location, mn.listed_at
    FROM matching_needs mn
    WHERE mn.capability_slug = cc.capability_slug
    ORDER BY mn.listed_at DESC
    LIMIT 1
  ) latest
  ORDER BY cc.cnt DESC, latest.listed_at DESC
  LIMIT p_limit;
END;
$$;

COMMIT;
