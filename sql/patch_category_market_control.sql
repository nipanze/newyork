-- Category tiers, plan access, and per-market category availability.

BEGIN;

DO $$
BEGIN
  IF to_regclass('public.need_categories') IS NULL
     OR to_regclass('public.need_capabilities') IS NULL
     OR to_regclass('public.countries') IS NULL
     OR to_regclass('public.profiles') IS NULL
     OR to_regclass('public.subscriptions') IS NULL
     OR to_regclass('public.verification_requirements') IS NULL
     OR to_regclass('public.audit_logs') IS NULL
     OR to_regclass('public.needs_requests') IS NULL
     OR to_regclass('public.need_offers') IS NULL
     OR to_regclass('public.provider_capabilities') IS NULL
     OR to_regclass('public.trust_aggregates') IS NULL
     OR to_regclass('public.kyc_verifications') IS NULL
     OR to_regclass('public.user_blocks') IS NULL
     OR to_regprocedure('private.is_admin()') IS NULL THEN
    RAISE EXCEPTION 'Apply the core category, marketplace, market, profile, subscription, verification, trust, and audit schemas first.';
  END IF;
END;
$$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'need_categories'
      AND column_name = 'verification_tier'
  ) THEN
    ALTER TABLE public.need_categories
      ADD COLUMN verification_tier TEXT NOT NULL DEFAULT 'B';

    WITH tier_rules(category_slug, verification_tier) AS (
      VALUES
        ('marketing_promotion', 'A'),
        ('photo_video_music_talent', 'A'),
        ('photo_video_talent', 'A'),
        ('music_video', 'A'),
        ('beauty_fashion_styling', 'A'),
        ('beauty_fashion', 'A'),
        ('events_production', 'A'),
        ('events_celebrations', 'A'),
        ('weddings_celebrations', 'A'),
        ('domestic_household', 'A'),
        ('traditional_cultural', 'A'),
        ('education_training', 'A'),
        ('business_professional_services', 'B'),
        ('technology_digital', 'B'),
        ('construction_building', 'B'),
        ('machinery_equipment', 'B'),
        ('transport_logistics', 'B'),
        ('agriculture_agribusiness', 'B'),
        ('energy_utilities', 'B'),
        ('procurement_sourcing', 'B'),
        ('pets_animal_services', 'B'),
        ('financial_services', 'C'),
        ('investment_services', 'C'),
        ('investment_opportunities', 'C'),
        ('forex_money_services', 'C'),
        ('savings_cooperatives', 'C'),
        ('property_real_estate', 'C'),
        ('health_medical', 'C'),
        ('travel_international', 'C'),
        ('business_investment', 'C')
    )
    UPDATE public.need_categories AS category
    SET verification_tier = tier_rules.verification_tier
    FROM tier_rules
    WHERE category.slug = tier_rules.category_slug;
  END IF;
END;
$$;

ALTER TABLE public.need_categories
  DROP CONSTRAINT IF EXISTS chk_need_categories_verification_tier,
  ADD CONSTRAINT chk_need_categories_verification_tier
    CHECK (verification_tier IN ('A', 'B', 'C'));

ALTER TABLE public.need_categories
  ADD COLUMN IF NOT EXISTS allowed_plans TEXT[] NOT NULL
    DEFAULT ARRAY['free', 'lender', 'pro']::TEXT[];

ALTER TABLE public.need_categories
  DROP CONSTRAINT IF EXISTS chk_need_categories_allowed_plans,
  ADD CONSTRAINT chk_need_categories_allowed_plans
    CHECK (allowed_plans <@ ARRAY['free', 'lender', 'pro']::TEXT[]);

CREATE TABLE IF NOT EXISTS public.need_category_country_settings (
  country_code TEXT NOT NULL REFERENCES public.countries(code) ON DELETE CASCADE,
  category_slug TEXT NOT NULL REFERENCES public.need_categories(slug) ON DELETE CASCADE,
  is_enabled BOOLEAN NOT NULL,
  updated_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (country_code, category_slug)
);

ALTER TABLE public.need_category_country_settings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Admins can view category market settings" ON public.need_category_country_settings;
CREATE POLICY "Admins can view category market settings"
  ON public.need_category_country_settings FOR SELECT TO authenticated
  USING (private.is_admin());
GRANT SELECT ON public.need_category_country_settings TO authenticated;

ALTER TABLE public.provider_capabilities
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

CREATE OR REPLACE FUNCTION private.category_is_enabled_for_country(
  p_category_slug TEXT,
  p_country_code TEXT
)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.countries country
    WHERE country.code = UPPER(p_country_code)
      AND country.is_active = TRUE
      AND COALESCE((
        SELECT setting.is_enabled
        FROM public.need_category_country_settings setting
        WHERE setting.country_code = country.code
          AND setting.category_slug = p_category_slug
      ), TRUE)
  );
$$;
GRANT EXECUTE ON FUNCTION private.category_is_enabled_for_country(TEXT, TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION private.category_plan_is_allowed(
  p_category_slug TEXT,
  p_plan TEXT
)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.need_categories category
    WHERE category.slug = p_category_slug
      AND COALESCE(p_plan, 'free') = ANY(category.allowed_plans)
  );
$$;
GRANT EXECUTE ON FUNCTION private.category_plan_is_allowed(TEXT, TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION private.user_subscription_plan(p_user_id UUID)
RETURNS TEXT
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT COALESCE((
    SELECT subscription.plan::TEXT
    FROM public.subscriptions subscription
    WHERE subscription.user_id = p_user_id
      AND subscription.status = 'active'
      AND (subscription.expires_at IS NULL OR subscription.expires_at > NOW())
    ORDER BY subscription.created_at DESC
    LIMIT 1
  ), 'free');
$$;
GRANT EXECUTE ON FUNCTION private.user_subscription_plan(UUID) TO anon, authenticated;

DROP POLICY IF EXISTS "Categories are viewable by everyone" ON public.need_categories;
DROP POLICY IF EXISTS "Categories are viewable by active market users" ON public.need_categories;
CREATE POLICY "Categories are viewable by active market users"
  ON public.need_categories FOR SELECT
  USING (
    private.is_admin()
    OR (
      is_active
      AND private.category_is_enabled_for_country(
        slug,
        (SELECT profile.country FROM public.profiles profile WHERE profile.id = auth.uid())
      )
      AND private.category_plan_is_allowed(
        slug,
        private.user_subscription_plan(auth.uid())
      )
    )
  );

DROP POLICY IF EXISTS "Capabilities are viewable by everyone" ON public.need_capabilities;
DROP POLICY IF EXISTS "Capabilities are viewable by active market users" ON public.need_capabilities;
CREATE POLICY "Capabilities are viewable by active market users"
  ON public.need_capabilities FOR SELECT
  USING (
    private.is_admin()
    OR (
      is_active
      AND EXISTS (
        SELECT 1
        FROM public.need_categories category
        WHERE category.slug = category_slug
          AND category.is_active
          AND private.category_is_enabled_for_country(
            category.slug,
            (SELECT profile.country FROM public.profiles profile WHERE profile.id = auth.uid())
          )
          AND private.category_plan_is_allowed(
            category.slug,
            private.user_subscription_plan(auth.uid())
          )
      )
    )
  );

CREATE OR REPLACE FUNCTION private.provider_service_is_market_visible(
  p_capability_slug TEXT,
  p_provider_id UUID,
  p_viewer_id UUID
)
RETURNS BOOLEAN
LANGUAGE PLPGSQL
STABLE
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_category_slug TEXT;
  v_provider_country TEXT;
  v_provider_plan TEXT;
  v_viewer_country TEXT;
  v_viewer_plan TEXT;
BEGIN
  SELECT capability.category_slug, provider.country,
         private.user_subscription_plan(provider.id)
  INTO v_category_slug, v_provider_country, v_provider_plan
  FROM public.need_capabilities capability
  JOIN public.need_categories category ON category.slug = capability.category_slug
  JOIN public.profiles provider ON provider.id = p_provider_id
  WHERE capability.slug = p_capability_slug
    AND capability.is_active
    AND category.is_active;

  IF NOT FOUND
     OR NOT private.category_is_enabled_for_country(v_category_slug, v_provider_country)
     OR NOT private.category_plan_is_allowed(v_category_slug, v_provider_plan) THEN
    RETURN FALSE;
  END IF;

  IF p_viewer_id IS NULL THEN
    RETURN private.category_plan_is_allowed(v_category_slug, 'free');
  END IF;

  SELECT country, private.user_subscription_plan(id)
  INTO v_viewer_country, v_viewer_plan
  FROM public.profiles
  WHERE id = p_viewer_id;

  RETURN private.category_is_enabled_for_country(v_category_slug, v_viewer_country)
    AND private.category_plan_is_allowed(v_category_slug, v_viewer_plan);
END;
$$;
GRANT EXECUTE ON FUNCTION private.provider_service_is_market_visible(TEXT, UUID, UUID)
  TO anon, authenticated;

DROP POLICY IF EXISTS "Provider capabilities viewable by all" ON public.provider_capabilities;
DROP POLICY IF EXISTS "Provider capabilities visible for active market categories" ON public.provider_capabilities;
CREATE POLICY "Provider capabilities visible for active market categories"
  ON public.provider_capabilities FOR SELECT
  USING (
    private.is_admin()
    OR (
      is_active
      AND private.provider_service_is_market_visible(capability_slug, user_id, auth.uid())
    )
  );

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
  SELECT category.slug, category.name, category.icon, category.sort_order,
         category.verification_tier, category.allowed_plans
  FROM public.need_categories category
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

GRANT EXECUTE ON FUNCTION public.get_public_need_categories(TEXT) TO anon, authenticated;

CREATE OR REPLACE VIEW public.v_needs_listings AS
SELECT
  nr.request_id,
  nr.title,
  nr.specification,
  nr.category_slug,
  nc.name AS category,
  nc.icon AS category_icon,
  nr.capability_slug,
  nr.details,
  nr.budget,
  nr.currency,
  nr.location,
  nr.country,
  nr.urgency,
  nr.status,
  nr.number_of_offers,
  CASE
    WHEN nr.number_of_offers = 0 THEN 'no_offers'
    WHEN nr.number_of_offers BETWEEN 1 AND 2 THEN 'low_coverage'
    WHEN nr.number_of_offers BETWEEN 3 AND 5 THEN 'good_coverage'
    ELSE 'high_coverage'
  END AS offer_coverage_tier,
  nr.expires_at,
  CASE
    WHEN nr.expires_at <= NOW() THEN 'Expired'
    WHEN nr.expires_at - NOW() < INTERVAL '1 day' THEN
      CONCAT(EXTRACT(HOUR FROM (nr.expires_at - NOW()))::INT, 'h left')
    ELSE
      CONCAT(EXTRACT(DAY FROM (nr.expires_at - NOW()))::INT, 'd left')
  END AS time_remaining,
  nr.listed_at,
  nr.created_at,
  COALESCE(k.status = 'approved', nr.trust_is_verified) AS trust_is_verified,
  COALESCE(p.phone_verified_at IS NOT NULL, FALSE) AS trust_phone_verified,
  ta.rating_avg AS trust_rating_avg,
  ta.review_count AS trust_review_count,
  ta.completed_deals_count AS trust_completed_deals_count,
  COALESCE(ta.completed_deals_count > 1, FALSE) AS trust_is_repeat_participant,
  nr.request_type
FROM public.needs_requests nr
LEFT JOIN public.need_categories nc ON nc.slug = nr.category_slug
LEFT JOIN public.profiles p ON p.id = nr.requester_id
LEFT JOIN public.kyc_verifications k ON k.user_id = nr.requester_id
LEFT JOIN public.trust_aggregates ta ON ta.user_id = nr.requester_id
WHERE nr.status = 'active'
  AND (nr.expires_at IS NULL OR nr.expires_at > NOW())
  AND (
    nr.category_slug IS NULL
    OR EXISTS (
      SELECT 1
      FROM public.need_categories category
      WHERE category.slug = nr.category_slug
        AND category.is_active
        AND private.category_is_enabled_for_country(category.slug, nr.country)
        AND private.category_plan_is_allowed(
          category.slug,
          private.user_subscription_plan(p.id)
        )
        AND (
          private.is_admin()
          OR private.category_plan_is_allowed(
            category.slug,
            private.user_subscription_plan(auth.uid())
          )
        )
    )
  )
  AND (
    auth.uid() IS NULL
    OR (
      nr.requester_id IS DISTINCT FROM auth.uid()
      AND NOT EXISTS (
        SELECT 1
        FROM public.user_blocks block
        WHERE (
          (block.blocker_id = auth.uid() AND block.blocked_id = nr.requester_id)
          OR (block.blocker_id = nr.requester_id AND block.blocked_id = auth.uid())
        )
        AND block.created_at <= nr.listed_at::TIMESTAMP
      )
    )
  );

CREATE OR REPLACE VIEW public.v_provider_badges AS
SELECT
  pc.user_id,
  pc.capability_slug,
  nc.name AS capability_name,
  nc.category_slug,
  category.name AS category_name,
  category.icon AS category_icon,
  pc.verification_level,
  COALESCE(k.status = 'approved', FALSE) AS kyc_verified,
  p.phone_verified_at IS NOT NULL AS phone_verified
FROM public.provider_capabilities pc
JOIN public.need_capabilities nc ON nc.slug = pc.capability_slug
JOIN public.need_categories category ON category.slug = nc.category_slug
JOIN public.profiles p ON p.id = pc.user_id
LEFT JOIN public.kyc_verifications k ON k.user_id = pc.user_id
WHERE category.is_active
  AND nc.is_active
  AND pc.is_active
  AND private.category_is_enabled_for_country(category.slug, p.country)
  AND private.category_plan_is_allowed(
    category.slug,
    private.user_subscription_plan(p.id)
  )
  AND (
    private.is_admin()
    OR private.category_plan_is_allowed(
      category.slug,
      private.user_subscription_plan(auth.uid())
    )
  )
  AND (
    auth.uid() IS NULL
    OR private.category_is_enabled_for_country(
      category.slug,
      (SELECT profile.country FROM public.profiles profile WHERE profile.id = auth.uid())
    )
  );

CREATE OR REPLACE FUNCTION private.enforce_need_offer_category_market()
RETURNS TRIGGER
LANGUAGE PLPGSQL
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_category_slug TEXT;
  v_country_code TEXT;
  v_plan TEXT;
BEGIN
  SELECT request.category_slug, request.country,
         private.user_subscription_plan(profile.id)
  INTO v_category_slug, v_country_code, v_plan
  FROM public.needs_requests request
  JOIN public.profiles profile ON profile.id = NEW.offer_maker_id
  WHERE request.request_id = NEW.need_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Need request not found.'
      USING ERRCODE = 'P0201';
  END IF;
  IF v_category_slug IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.need_categories category
    WHERE category.slug = v_category_slug
      AND category.is_active
      AND private.category_is_enabled_for_country(category.slug, v_country_code)
      AND private.category_plan_is_allowed(category.slug, v_plan)
  ) THEN
    RAISE EXCEPTION 'This category is not available for offers in market %.', v_country_code
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS zz_enforce_need_offer_category_market ON public.need_offers;
CREATE TRIGGER zz_enforce_need_offer_category_market
  BEFORE INSERT OR UPDATE OF need_id, offer_maker_id ON public.need_offers
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_need_offer_category_market();

CREATE OR REPLACE FUNCTION private.enforce_need_category_market()
RETURNS TRIGGER
LANGUAGE PLPGSQL
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_plan TEXT;
BEGIN
  IF NEW.category_slug IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT private.user_subscription_plan(profile.id)
  INTO v_plan
  FROM public.profiles profile
  WHERE profile.id = NEW.requester_id;

  IF NOT EXISTS (
    SELECT 1
    FROM public.need_categories category
    WHERE category.slug = NEW.category_slug
      AND category.is_active
      AND private.category_is_enabled_for_country(category.slug, NEW.country)
      AND private.category_plan_is_allowed(category.slug, v_plan)
  ) THEN
    RAISE EXCEPTION 'Category % is not available for posting in market %.',
      NEW.category_slug, NEW.country
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS zz_enforce_need_category_market ON public.needs_requests;
CREATE TRIGGER zz_enforce_need_category_market
  BEFORE INSERT OR UPDATE OF category_slug, country, requester_id ON public.needs_requests
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_need_category_market();

CREATE OR REPLACE FUNCTION private.enforce_provider_service_category_market()
RETURNS TRIGGER
LANGUAGE PLPGSQL
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_category_slug TEXT;
  v_country_code TEXT;
  v_plan TEXT;
BEGIN
  IF NEW.is_active IS FALSE THEN
    RETURN NEW;
  END IF;

  SELECT capability.category_slug, profile.country,
         private.user_subscription_plan(profile.id)
  INTO v_category_slug, v_country_code, v_plan
  FROM public.need_capabilities capability
  JOIN public.need_categories category ON category.slug = capability.category_slug
  JOIN public.profiles profile ON profile.id = NEW.user_id
  WHERE capability.slug = NEW.capability_slug
    AND capability.is_active
    AND category.is_active;

  IF NOT FOUND
     OR NOT private.category_is_enabled_for_country(v_category_slug, v_country_code)
     OR NOT private.category_plan_is_allowed(v_category_slug, v_plan) THEN
    RAISE EXCEPTION 'Provider service category for capability % is not available in the provider market.',
      NEW.capability_slug
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS zz_enforce_provider_service_category_market ON public.provider_capabilities;
CREATE TRIGGER zz_enforce_provider_service_category_market
  BEFORE INSERT OR UPDATE OF capability_slug, user_id, is_active ON public.provider_capabilities
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_provider_service_category_market();

CREATE OR REPLACE FUNCTION private.set_category_verification_requirement(
  p_category_slug TEXT,
  p_identity_required BOOLEAN
)
RETURNS VOID
LANGUAGE PLPGSQL
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_has_provider_type BOOLEAN;
  v_updated_rows INTEGER;
BEGIN
  SELECT EXISTS (
    SELECT 1
    FROM pg_attribute
    WHERE attrelid = 'public.verification_requirements'::REGCLASS
      AND attname = 'provider_type'
      AND NOT attisdropped
  )
  INTO v_has_provider_type;

  IF v_has_provider_type THEN
    EXECUTE $query$
      UPDATE public.verification_requirements
      SET identity_required = $2,
          phone_required = TRUE,
          is_active = TRUE,
          updated_at = NOW()
      WHERE scope_type = 'category'
        AND scope_id = $1
        AND provider_type = 'both'
    $query$
    USING p_category_slug, p_identity_required;
    GET DIAGNOSTICS v_updated_rows = ROW_COUNT;

    IF v_updated_rows = 0 THEN
      EXECUTE $query$
        INSERT INTO public.verification_requirements (
          scope_type, scope_id, provider_type, identity_required, phone_required,
          provider_verification_required, evidence_requirements, is_active
        )
        SELECT 'category', $1, 'both', $2, TRUE, FALSE, '[]'::JSONB, TRUE
        WHERE NOT EXISTS (
          SELECT 1
          FROM public.verification_requirements
          WHERE scope_type = 'category'
            AND scope_id = $1
            AND provider_type = 'both'
        )
      $query$
      USING p_category_slug, p_identity_required;
    END IF;
  ELSE
    UPDATE public.verification_requirements
    SET identity_required = p_identity_required,
        phone_required = TRUE,
        is_active = TRUE,
        updated_at = NOW()
    WHERE scope_type = 'category'
      AND scope_id = p_category_slug;
    GET DIAGNOSTICS v_updated_rows = ROW_COUNT;

    IF v_updated_rows = 0 THEN
      INSERT INTO public.verification_requirements (
        scope_type, scope_id, identity_required, phone_required,
        provider_verification_required, evidence_requirements, is_active
      )
      SELECT 'category', p_category_slug, p_identity_required, TRUE, FALSE, '[]'::JSONB, TRUE
      WHERE NOT EXISTS (
        SELECT 1
        FROM public.verification_requirements
        WHERE scope_type = 'category'
          AND scope_id = p_category_slug
      );
    END IF;
  END IF;
END;
$$;
DO $$
DECLARE
  v_category RECORD;
BEGIN
  FOR v_category IN
    SELECT slug, verification_tier
    FROM public.need_categories
  LOOP
    PERFORM private.set_category_verification_requirement(
      v_category.slug,
      v_category.verification_tier <> 'A'
    );
  END LOOP;
END;
$$;

DROP FUNCTION IF EXISTS public.admin_update_need_category_control(UUID, TEXT, TEXT, BOOLEAN);
CREATE OR REPLACE FUNCTION public.admin_update_need_category_control(
  p_admin_id UUID,
  p_slug TEXT,
  p_verification_tier TEXT DEFAULT NULL,
  p_is_active BOOLEAN DEFAULT NULL,
  p_allowed_plans TEXT[] DEFAULT NULL
)
RETURNS JSONB
LANGUAGE PLPGSQL
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_before public.need_categories%ROWTYPE;
  v_after public.need_categories%ROWTYPE;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = p_admin_id AND is_admin = TRUE
  ) THEN
    RAISE EXCEPTION 'Unauthorized: admin access required' USING ERRCODE = '42501';
  END IF;
  IF p_verification_tier IS NULL AND p_is_active IS NULL AND p_allowed_plans IS NULL THEN
    RAISE EXCEPTION 'Provide a tier, active-state, or plan-access update.';
  END IF;
  IF p_verification_tier IS NOT NULL AND p_verification_tier NOT IN ('A', 'B', 'C') THEN
    RAISE EXCEPTION 'Tier must be A, B, or C.';
  END IF;
  IF p_allowed_plans IS NOT NULL
     AND NOT (p_allowed_plans <@ ARRAY['free', 'lender', 'pro']::TEXT[]) THEN
    RAISE EXCEPTION 'Allowed plans must contain only Free, Provider, and Pro.';
  END IF;

  SELECT * INTO v_before
  FROM public.need_categories
  WHERE slug = p_slug
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Category not found.';
  END IF;

  UPDATE public.need_categories
  SET verification_tier = COALESCE(p_verification_tier, verification_tier),
      is_active = COALESCE(p_is_active, is_active),
      allowed_plans = COALESCE(p_allowed_plans, allowed_plans)
  WHERE slug = p_slug
  RETURNING * INTO v_after;

  IF p_verification_tier IS NOT NULL THEN
    PERFORM private.set_category_verification_requirement(
      p_slug,
      p_verification_tier <> 'A'
    );
  END IF;

  INSERT INTO public.audit_logs (
    user_id, event_type, entity_type, entity_id, action, old_values, new_values
  )
  VALUES (
    p_admin_id,
    'admin_action',
    'need_categories',
    NULL,
    'update_category_control',
    JSONB_BUILD_OBJECT(
      'slug', v_before.slug,
      'verification_tier', v_before.verification_tier,
      'is_active', v_before.is_active,
      'allowed_plans', v_before.allowed_plans
    ),
    JSONB_BUILD_OBJECT(
      'slug', v_after.slug,
      'verification_tier', v_after.verification_tier,
      'is_active', v_after.is_active,
      'allowed_plans', v_after.allowed_plans
    )
  );

  RETURN JSONB_BUILD_OBJECT(
    'slug', v_after.slug,
    'verification_tier', v_after.verification_tier,
    'is_active', v_after.is_active,
    'allowed_plans', v_after.allowed_plans
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_set_need_category_country(
  p_admin_id UUID,
  p_country_code TEXT,
  p_category_slug TEXT,
  p_is_enabled BOOLEAN
)
RETURNS JSONB
LANGUAGE PLPGSQL
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_before BOOLEAN;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = p_admin_id AND is_admin = TRUE
  ) THEN
    RAISE EXCEPTION 'Unauthorized: admin access required' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.countries WHERE code = UPPER(p_country_code)) THEN
    RAISE EXCEPTION 'Country not found.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.need_categories WHERE slug = p_category_slug) THEN
    RAISE EXCEPTION 'Category not found.';
  END IF;

  SELECT is_enabled INTO v_before
  FROM public.need_category_country_settings
  WHERE country_code = UPPER(p_country_code) AND category_slug = p_category_slug;

  IF p_is_enabled IS NULL THEN
    DELETE FROM public.need_category_country_settings
    WHERE country_code = UPPER(p_country_code) AND category_slug = p_category_slug;
  ELSE
    INSERT INTO public.need_category_country_settings (
      country_code, category_slug, is_enabled, updated_by, updated_at
    )
    VALUES (UPPER(p_country_code), p_category_slug, p_is_enabled, p_admin_id, NOW())
    ON CONFLICT (country_code, category_slug) DO UPDATE SET
      is_enabled = EXCLUDED.is_enabled,
      updated_by = EXCLUDED.updated_by,
      updated_at = NOW();
  END IF;

  INSERT INTO public.audit_logs (
    user_id, event_type, entity_type, entity_id, action, old_values, new_values
  )
  VALUES (
    p_admin_id,
    'admin_action',
    'need_category_country_settings',
    NULL,
    'update_category_country_availability',
    JSONB_BUILD_OBJECT(
      'country_code', UPPER(p_country_code),
      'category_slug', p_category_slug,
      'is_enabled', v_before
    ),
    JSONB_BUILD_OBJECT(
      'country_code', UPPER(p_country_code),
      'category_slug', p_category_slug,
      'is_enabled', p_is_enabled
    )
  );

  RETURN JSONB_BUILD_OBJECT(
    'country_code', UPPER(p_country_code),
    'category_slug', p_category_slug,
    'is_enabled', p_is_enabled
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_need_category_control(UUID, TEXT, TEXT, BOOLEAN, TEXT[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_set_need_category_country(UUID, TEXT, TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_need_category_control(UUID, TEXT, TEXT, BOOLEAN, TEXT[]) TO service_role;
GRANT EXECUTE ON FUNCTION public.admin_set_need_category_country(UUID, TEXT, TEXT, BOOLEAN) TO service_role;

COMMIT;
