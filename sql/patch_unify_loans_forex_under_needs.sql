-- Unify Loans and Forex under Needs (Requests).
-- Loans fall under "Loans and Financing" (need_categories.slug = 'financial_services').
-- Forex falls under "Forex and Money Services" (need_categories.slug = 'forex_money_services').
-- Idempotent: safe to re-run.

BEGIN;

DO $$
BEGIN
  IF to_regclass('public.needs_requests') IS NULL
     OR to_regclass('public.need_categories') IS NULL
     OR to_regclass('public.need_capabilities') IS NULL
     OR to_regclass('public.loan_requests') IS NULL
     OR to_regclass('public.forex_requests') IS NULL
     OR to_regclass('public.countries') IS NULL
     OR to_regclass('public.profiles') IS NULL THEN
    RAISE EXCEPTION 'Apply core schema (profiles, countries, loan_requests, forex_requests, needs_requests, need_categories, need_capabilities) first.';
  END IF;
END;
$$;

-- 1. Ensure canonical Need categories exist for Loans and Forex
INSERT INTO public.need_categories (
  slug, name, icon, description, sort_order, is_active, provider_verification_required
)
VALUES
  (
    'financial_services',
    'Loans and Financing',
    '💰',
    'Personal, business, asset, agricultural, property, education, and lifestyle loans and financing.',
    1,
    TRUE,
    TRUE
  ),
  (
    'forex_money_services',
    'Forex and Money Services',
    '💱',
    'Peer-to-peer currency exchange, forex services, and money transfer.',
    2,
    TRUE,
    FALSE
  )
ON CONFLICT (slug) DO UPDATE SET
  name = EXCLUDED.name,
  icon = EXCLUDED.icon,
  description = EXCLUDED.description,
  is_active = TRUE;

-- Ensure Tier C verification is preserved if patch_category_market_control.sql is applied
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'need_categories'
      AND column_name = 'verification_tier'
  ) THEN
    UPDATE public.need_categories
    SET verification_tier = 'C'
    WHERE slug IN ('financial_services', 'forex_money_services');
  END IF;
END;
$$;

-- 2. Remove legacy guard that blocked financial categories from Needs
DROP TRIGGER IF EXISTS trg_reject_financial_needs_category ON public.needs_requests;
DROP FUNCTION IF EXISTS public.reject_financial_needs_category();

-- 3. Extend needs_requests to act as the unified parent table for General, Loan, and Forex requests
ALTER TABLE public.needs_requests
  ADD COLUMN IF NOT EXISTS request_type TEXT NOT NULL DEFAULT 'general',
  ADD COLUMN IF NOT EXISTS requester_id UUID REFERENCES public.profiles(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS admin_review_status TEXT NOT NULL DEFAULT 'clear',
  ADD COLUMN IF NOT EXISTS admin_review_note TEXT,
  ADD COLUMN IF NOT EXISTS admin_reviewed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS admin_reviewed_at TIMESTAMPTZ;

ALTER TABLE public.needs_requests
  DROP CONSTRAINT IF EXISTS chk_needs_requests_request_type,
  ADD CONSTRAINT chk_needs_requests_request_type
    CHECK (request_type IN ('general', 'loan', 'forex'));

ALTER TABLE public.needs_requests
  DROP CONSTRAINT IF EXISTS chk_needs_requests_admin_review_status,
  ADD CONSTRAINT chk_needs_requests_admin_review_status
    CHECK (admin_review_status IN ('clear', 'review'));

ALTER TABLE public.needs_requests
  DROP CONSTRAINT IF EXISTS chk_needs_requests_status,
  ADD CONSTRAINT chk_needs_requests_status
    CHECK (status IN ('active', 'matched', 'completed', 'contracted', 'expired', 'cancelled'));

CREATE INDEX IF NOT EXISTS idx_needs_requests_request_type_listed
  ON public.needs_requests (request_type, listed_at DESC);

CREATE INDEX IF NOT EXISTS idx_needs_requests_category_status
  ON public.needs_requests (category_slug, status);

CREATE INDEX IF NOT EXISTS idx_needs_requests_admin_review
  ON public.needs_requests (admin_review_status, listed_at DESC);

-- 3. Link loan_requests and forex_requests to needs_requests
ALTER TABLE public.loan_requests
  ADD COLUMN IF NOT EXISTS need_id UUID REFERENCES public.needs_requests(request_id) ON DELETE CASCADE;

ALTER TABLE public.forex_requests
  ADD COLUMN IF NOT EXISTS need_id UUID REFERENCES public.needs_requests(request_id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS idx_loan_requests_need_id ON public.loan_requests (need_id);
CREATE INDEX IF NOT EXISTS idx_forex_requests_need_id ON public.forex_requests (need_id);

-- 4. Helper to map loan_category / loan_purpose to a financial_services capability_slug
CREATE SCHEMA IF NOT EXISTS private;

CREATE OR REPLACE FUNCTION private.map_loan_capability_slug(
  p_loan_category TEXT,
  p_loan_purpose TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_candidate TEXT;
BEGIN
  v_candidate := CASE LOWER(COALESCE(p_loan_purpose, ''))
    WHEN 'salary_advance' THEN 'salary_loan_services'
    WHEN 'medical_expenses' THEN 'medical_financing'
    WHEN 'business_startup' THEN 'business_startup_financing'
    WHEN 'business_expansion' THEN 'business_expansion_financing'
    WHEN 'working_capital' THEN 'working_capital_financing'
    WHEN 'boda_boda' THEN 'boda_boda_financing'
    WHEN 'car' THEN 'car_financing'
    WHEN 'tuk_tuk' THEN 'tuk_tuk_financing'
    WHEN 'motorcycle' THEN 'motorcycle_financing'
    WHEN 'smartphone' THEN 'smartphone_financing'
    WHEN 'laptop' THEN 'laptop_financing'
    WHEN 'heavy_machinery' THEN 'heavy_machinery_financing'
    WHEN 'agricultural_equipment' THEN 'farm_equipment_financing'
    WHEN 'crop_production' THEN 'crop_financing'
    WHEN 'livestock' THEN 'livestock_financing'
    WHEN 'land_purchase' THEN 'land_financing'
    WHEN 'mortgage_financing' THEN 'mortgage_financing'
    WHEN 'property_development' THEN 'property_development_financing'
    WHEN 'school_fees' THEN 'school_fees_financing'
    WHEN 'university_tuition' THEN 'university_financing'
    WHEN 'wedding_expenses' THEN 'wedding_financing'
    WHEN 'travel_holiday' THEN 'travel_financing'
    ELSE NULL
  END;

  IF v_candidate IS NULL THEN
    v_candidate := CASE LOWER(COALESCE(p_loan_category, ''))
      WHEN 'business' THEN 'working_capital_financing'
      WHEN 'asset_financing' THEN 'equipment_financing'
      WHEN 'agricultural' THEN 'agricultural_loan_services'
      WHEN 'property' THEN 'mortgage_financing'
      WHEN 'education' THEN 'education_loan_services'
      WHEN 'lifestyle' THEN 'other_lifestyle_financing'
      ELSE 'personal_loan_services'
    END;
  END IF;

  IF EXISTS (SELECT 1 FROM public.need_capabilities WHERE slug = v_candidate) THEN
    RETURN v_candidate;
  END IF;

  RETURN NULL;
END;
$$;

-- 5. Sync triggers: loan_requests <-> needs_requests and forex_requests <-> needs_requests
CREATE OR REPLACE FUNCTION private.trg_fn_sync_loan_request_to_need()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_currency TEXT;
  v_status TEXT;
  v_cap_slug TEXT;
BEGIN
  IF TG_OP = 'DELETE' THEN
    DELETE FROM public.needs_requests WHERE request_id = OLD.id;
    RETURN OLD;
  END IF;

  -- Skip if triggered from needs_requests moderation sync
  IF pg_trigger_depth() > 1 AND TG_OP = 'UPDATE' THEN
    RETURN NEW;
  END IF;

  SELECT c.currency_code INTO v_currency
  FROM public.countries c
  WHERE c.code = NEW.country;
  v_currency := COALESCE(v_currency, 'UGX');

  v_status := CASE
    WHEN NEW.status::text = 'contracted' THEN 'matched'
    ELSE NEW.status::text
  END;

  v_cap_slug := private.map_loan_capability_slug(NEW.loan_category, NEW.loan_purpose);

  INSERT INTO public.needs_requests (
    request_id,
    request_type,
    requester_id,
    title,
    specification,
    category,
    category_slug,
    capability_slug,
    budget,
    currency,
    location,
    country,
    urgency,
    status,
    number_of_offers,
    listed_at,
    expires_at,
    terms_locked_at,
    contracted_at,
    cancelled_at,
    views_count,
    admin_review_status,
    admin_review_note,
    admin_reviewed_by,
    admin_reviewed_at,
    details,
    created_at
  )
  VALUES (
    NEW.id,
    'loan',
    NEW.borrower_id,
    NEW.title,
    COALESCE(NULLIF(NEW.description, ''), NEW.purpose),
    'Loans and Financing',
    'financial_services',
    v_cap_slug,
    NEW.requested_amount,
    v_currency,
    NEW.district,
    NEW.country,
    NEW.repayment_timeline,
    v_status,
    NEW.number_of_offers,
    NEW.listed_at,
    NEW.expires_at,
    NEW.terms_locked_at,
    NEW.contracted_at,
    NEW.cancelled_at,
    NEW.views_count,
    COALESCE(NEW.admin_review_status, 'clear'),
    NEW.admin_review_note,
    NEW.admin_reviewed_by,
    NEW.admin_reviewed_at,
    jsonb_build_object(
      'source_table', 'loan_requests',
      'loan_category', NEW.loan_category,
      'loan_purpose', NEW.loan_purpose,
      'purpose', NEW.purpose,
      'requested_amount', NEW.requested_amount,
      'duration_months', NEW.duration_months,
      'preferred_repayment_plan', NEW.preferred_repayment_plan,
      'repayment_amount_per_period', NEW.repayment_amount_per_period,
      'repayment_timeline', NEW.repayment_timeline,
      'has_collateral', NEW.has_collateral,
      'collateral_details', NEW.collateral_details,
      'collateral_estimated_value', NEW.collateral_estimated_value,
      'collateral_location', NEW.collateral_location,
      'suggested_interest_rate_pct', NEW.suggested_interest_rate_pct,
      'suggested_late_fee_pct', NEW.suggested_late_fee_pct,
      'suggested_repayment_frequency', NEW.suggested_repayment_frequency,
      'suggested_installment_amount', NEW.suggested_installment_amount
    ),
    NEW.created_at
  )
  ON CONFLICT (request_id) DO UPDATE SET
    request_type = 'loan',
    requester_id = EXCLUDED.requester_id,
    title = EXCLUDED.title,
    specification = EXCLUDED.specification,
    category = EXCLUDED.category,
    category_slug = EXCLUDED.category_slug,
    capability_slug = EXCLUDED.capability_slug,
    budget = EXCLUDED.budget,
    currency = EXCLUDED.currency,
    location = EXCLUDED.location,
    country = EXCLUDED.country,
    urgency = EXCLUDED.urgency,
    status = EXCLUDED.status,
    number_of_offers = EXCLUDED.number_of_offers,
    listed_at = EXCLUDED.listed_at,
    expires_at = EXCLUDED.expires_at,
    terms_locked_at = EXCLUDED.terms_locked_at,
    contracted_at = EXCLUDED.contracted_at,
    cancelled_at = EXCLUDED.cancelled_at,
    views_count = EXCLUDED.views_count,
    admin_review_status = EXCLUDED.admin_review_status,
    admin_review_note = EXCLUDED.admin_review_note,
    admin_reviewed_by = EXCLUDED.admin_reviewed_by,
    admin_reviewed_at = EXCLUDED.admin_reviewed_at,
    details = EXCLUDED.details;

  NEW.need_id := NEW.id;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_loan_request_to_need ON public.loan_requests;
CREATE TRIGGER trg_sync_loan_request_to_need
  BEFORE INSERT OR UPDATE ON public.loan_requests
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_fn_sync_loan_request_to_need();

DROP TRIGGER IF EXISTS trg_delete_loan_request_need ON public.loan_requests;
CREATE TRIGGER trg_delete_loan_request_need
  AFTER DELETE ON public.loan_requests
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_fn_sync_loan_request_to_need();

CREATE OR REPLACE FUNCTION private.trg_fn_sync_forex_request_to_need()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_status TEXT;
  v_cap_slug TEXT;
BEGIN
  IF TG_OP = 'DELETE' THEN
    DELETE FROM public.needs_requests WHERE request_id = OLD.id;
    RETURN OLD;
  END IF;

  IF pg_trigger_depth() > 1 AND TG_OP = 'UPDATE' THEN
    RETURN NEW;
  END IF;

  v_status := CASE
    WHEN NEW.status::text = 'contracted' THEN 'matched'
    ELSE NEW.status::text
  END;

  SELECT slug INTO v_cap_slug
  FROM public.need_capabilities
  WHERE slug = 'forex_currency_exchange'
  LIMIT 1;

  INSERT INTO public.needs_requests (
    request_id,
    request_type,
    requester_id,
    title,
    specification,
    category,
    category_slug,
    capability_slug,
    budget,
    currency,
    location,
    country,
    urgency,
    status,
    number_of_offers,
    listed_at,
    expires_at,
    terms_locked_at,
    contracted_at,
    cancelled_at,
    views_count,
    admin_review_status,
    admin_review_note,
    admin_reviewed_by,
    admin_reviewed_at,
    details,
    created_at
  )
  VALUES (
    NEW.id,
    'forex',
    NEW.requester_id,
    NEW.currency_held || ' → ' || NEW.currency_needed,
    'Exchange ' || NEW.amount::text || ' ' || NEW.currency_held || ' to ' || NEW.currency_needed || ' via ' || NEW.settlement_preference,
    'Forex and Money Services',
    'forex_money_services',
    v_cap_slug,
    NEW.amount,
    NEW.currency_held,
    NEW.country,
    NEW.country,
    CASE WHEN NEW.is_urgent THEN 'Urgent' ELSE 'Flexible' END,
    v_status,
    NEW.number_of_offers,
    NEW.listed_at,
    NEW.expires_at,
    NEW.terms_locked_at,
    NEW.contracted_at,
    NEW.cancelled_at,
    NEW.views_count,
    COALESCE(NEW.admin_review_status, 'clear'),
    NEW.admin_review_note,
    NEW.admin_reviewed_by,
    NEW.admin_reviewed_at,
    jsonb_build_object(
      'source_table', 'forex_requests',
      'currency_held', NEW.currency_held,
      'currency_needed', NEW.currency_needed,
      'amount', NEW.amount,
      'preferred_rate', NEW.preferred_rate,
      'settlement_preference', NEW.settlement_preference,
      'is_urgent', NEW.is_urgent
    ),
    NEW.created_at
  )
  ON CONFLICT (request_id) DO UPDATE SET
    request_type = 'forex',
    requester_id = EXCLUDED.requester_id,
    title = EXCLUDED.title,
    specification = EXCLUDED.specification,
    category = EXCLUDED.category,
    category_slug = EXCLUDED.category_slug,
    capability_slug = EXCLUDED.capability_slug,
    budget = EXCLUDED.budget,
    currency = EXCLUDED.currency,
    location = EXCLUDED.location,
    country = EXCLUDED.country,
    urgency = EXCLUDED.urgency,
    status = EXCLUDED.status,
    number_of_offers = EXCLUDED.number_of_offers,
    listed_at = EXCLUDED.listed_at,
    expires_at = EXCLUDED.expires_at,
    terms_locked_at = EXCLUDED.terms_locked_at,
    contracted_at = EXCLUDED.contracted_at,
    cancelled_at = EXCLUDED.cancelled_at,
    views_count = EXCLUDED.views_count,
    admin_review_status = EXCLUDED.admin_review_status,
    admin_review_note = EXCLUDED.admin_review_note,
    admin_reviewed_by = EXCLUDED.admin_reviewed_by,
    admin_reviewed_at = EXCLUDED.admin_reviewed_at,
    details = EXCLUDED.details;

  NEW.need_id := NEW.id;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_forex_request_to_need ON public.forex_requests;
CREATE TRIGGER trg_sync_forex_request_to_need
  BEFORE INSERT OR UPDATE ON public.forex_requests
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_fn_sync_forex_request_to_need();

DROP TRIGGER IF EXISTS trg_delete_forex_request_need ON public.forex_requests;
CREATE TRIGGER trg_delete_forex_request_need
  AFTER DELETE ON public.forex_requests
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_fn_sync_forex_request_to_need();

-- Reverse moderation sync: updating status or review fields on needs_requests
-- propagates to loan_requests / forex_requests
CREATE OR REPLACE FUNCTION private.trg_fn_sync_need_moderation_to_child()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_child_status public.loan_status_enum;
BEGIN
  IF pg_trigger_depth() > 1 THEN
    RETURN NEW;
  END IF;

  IF NEW.request_type NOT IN ('loan', 'forex') THEN
    RETURN NEW;
  END IF;

  v_child_status := CASE
    WHEN NEW.status IN ('matched', 'completed', 'contracted') THEN 'contracted'::public.loan_status_enum
    WHEN NEW.status = 'cancelled' THEN 'cancelled'::public.loan_status_enum
    WHEN NEW.status = 'expired' THEN 'expired'::public.loan_status_enum
    ELSE 'active'::public.loan_status_enum
  END;

  IF NEW.request_type = 'loan' THEN
    UPDATE public.loan_requests
    SET
      status = v_child_status,
      cancelled_at = NEW.cancelled_at,
      expires_at = NEW.expires_at,
      admin_review_status = NEW.admin_review_status,
      admin_review_note = NEW.admin_review_note,
      admin_reviewed_by = NEW.admin_reviewed_by,
      admin_reviewed_at = NEW.admin_reviewed_at
    WHERE id = NEW.request_id;
  ELSIF NEW.request_type = 'forex' THEN
    UPDATE public.forex_requests
    SET
      status = v_child_status,
      cancelled_at = NEW.cancelled_at,
      expires_at = NEW.expires_at,
      admin_review_status = NEW.admin_review_status,
      admin_review_note = NEW.admin_review_note,
      admin_reviewed_by = NEW.admin_reviewed_by,
      admin_reviewed_at = NEW.admin_reviewed_at
    WHERE id = NEW.request_id;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_need_moderation_to_child ON public.needs_requests;
CREATE TRIGGER trg_sync_need_moderation_to_child
  AFTER UPDATE OF status, cancelled_at, expires_at, admin_review_status, admin_review_note, admin_reviewed_by, admin_reviewed_at
  ON public.needs_requests
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_fn_sync_need_moderation_to_child();

-- 6. Prevent double-counting active requests in trg_fn_max_concurrent_requests,
--    support Loans/Forex categories in trg_fn_set_listing_expiry,
--    and avoid false positives in trg_guard_listing_acceptance_expiry_v1
CREATE OR REPLACE FUNCTION private.trg_guard_listing_acceptance_expiry_v1()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private
AS $function$
BEGIN
  IF NEW.status::text IS NOT DISTINCT FROM OLD.status::text THEN
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'needs_requests' AND pg_trigger_depth() > 1 THEN
    RETURN NEW;
  END IF;

  IF NEW.status::text IN ('contracted', 'matched')
     AND (OLD.status::text <> 'active'
          OR NEW.expires_at IS NULL
          OR NEW.expires_at <= clock_timestamp()) THEN
    RAISE EXCEPTION 'NIPANZE_LISTING_NOT_ACTIVE_OR_EXPIRED: An inactive or expired listing cannot accept an offer.'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.trg_fn_set_listing_expiry()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $function$
DECLARE
  v_setting_key text;
  v_days integer;
  v_december_deadline constant timestamptz :=
    TIMESTAMPTZ '2027-01-01 00:00:00 Africa/Kampala';
BEGIN
  CASE TG_TABLE_NAME
    WHEN 'loan_requests' THEN
      v_setting_key := 'listing_duration_days';
    WHEN 'forex_requests' THEN
      v_setting_key := 'forex_listing_duration_days';
    WHEN 'needs_requests' THEN
      -- Preserve expiry already computed by loan_requests / forex_requests triggers
      IF COALESCE(NEW.request_type, 'general') IN ('loan', 'forex')
         AND NEW.expires_at IS NOT NULL THEN
        RETURN NEW;
      END IF;

      v_setting_key := CASE NEW.category_slug
        WHEN 'financial_services' THEN 'listing_duration_days'
        WHEN 'forex_money_services' THEN 'forex_listing_duration_days'
        WHEN 'machinery_equipment' THEN 'needs_default_duration_machinery_equipment_days'
        WHEN 'business_professional_services' THEN 'needs_default_duration_business_professional_services_days'
        WHEN 'transport_logistics' THEN 'needs_default_duration_transport_logistics_days'
        WHEN 'procurement_sourcing' THEN 'needs_default_duration_procurement_sourcing_days'
        WHEN 'travel_international' THEN 'needs_default_duration_travel_international_days'
        ELSE 'needs_default_duration_' || COALESCE(NEW.category_slug, 'procurement_sourcing') || '_days'
      END;
    ELSE
      RAISE EXCEPTION 'Unsupported listing table for expiry: %', TG_TABLE_NAME;
  END CASE;

  SELECT setting_value::integer INTO v_days
  FROM public.system_settings
  WHERE setting_key = v_setting_key
    AND (country = NEW.country OR country IS NULL)
  ORDER BY country NULLS LAST
  LIMIT 1;

  IF v_days IS NULL OR v_days <= 0 THEN
    SELECT setting_value::integer INTO v_days
    FROM public.system_settings
    WHERE setting_key IN ('needs_default_duration_procurement_sourcing_days', 'listing_duration_days')
      AND (country = NEW.country OR country IS NULL)
    ORDER BY country NULLS LAST
    LIMIT 1;
  END IF;

  v_days := COALESCE(NULLIF(v_days, 0), 30);

  NEW.expires_at := CASE
    WHEN transaction_timestamp() < v_december_deadline THEN v_december_deadline
    ELSE NEW.listed_at + make_interval(days => v_days)
  END;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.trg_fn_max_concurrent_requests()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_user_id UUID;
  v_country TEXT;
  v_plan public.subscription_plan_enum;
  v_limit INTEGER;
  v_active INTEGER;
BEGIN
  IF TG_TABLE_NAME = 'loan_requests' THEN
    v_user_id := NEW.borrower_id;
  ELSIF TG_TABLE_NAME = 'needs_requests' THEN
    -- Loan and Forex rows are synced from their detail tables; skip to avoid double-counting.
    IF COALESCE(NEW.request_type, 'general') IN ('loan', 'forex') THEN
      RETURN NEW;
    END IF;
    v_user_id := NEW.requester_id;
  ELSE
    RAISE EXCEPTION 'Unsupported request table: %', TG_TABLE_NAME;
  END IF;
  v_country := NEW.country;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

  SELECT COALESCE(s.plan, 'free'::public.subscription_plan_enum)
    INTO v_plan
  FROM public.profiles p
  LEFT JOIN public.subscriptions s
    ON s.user_id = p.id
   AND s.status = 'active'
   AND (s.expires_at IS NULL OR s.expires_at > now())
  WHERE p.id = v_user_id
  ORDER BY s.created_at DESC NULLS LAST
  LIMIT 1;
  v_plan := COALESCE(v_plan, 'free'::public.subscription_plan_enum);

  SELECT setting_value::integer INTO v_limit
  FROM public.system_settings
  WHERE setting_key = 'max_active_requests_' || v_plan::text
    AND (country = v_country OR country IS NULL)
  ORDER BY country NULLS LAST
  LIMIT 1;
  v_limit := COALESCE(v_limit, CASE v_plan
    WHEN 'free' THEN 3 WHEN 'lender' THEN 8 WHEN 'pro' THEN 20 END);

  SELECT
    (SELECT count(*) FROM public.loan_requests lr
      WHERE lr.borrower_id = v_user_id AND lr.status::text = 'active') +
    (SELECT count(*) FROM public.needs_requests nr
      WHERE nr.requester_id = v_user_id
        AND nr.status::text = 'active'
        AND COALESCE(nr.request_type, 'general') = 'general')
    INTO v_active;

  IF TG_OP = 'UPDATE' AND OLD.status::text = 'active'
     AND NEW.status::text = 'active' THEN
    RETURN NEW;
  END IF;

  IF NEW.status::text = 'active' AND v_active >= v_limit THEN
    RAISE EXCEPTION 'NIPANZE_MAX_REQUESTS: You have % of % active requests.', v_active, v_limit
      USING ERRCODE = 'P0002';
  END IF;
  RETURN NEW;
END;
$function$;

-- 7. Backfill all existing loan_requests and forex_requests into needs_requests
ALTER TABLE public.needs_requests DISABLE TRIGGER USER;

INSERT INTO public.needs_requests (
  request_id,
  request_type,
  requester_id,
  title,
  specification,
  category,
  category_slug,
  capability_slug,
  budget,
  currency,
  location,
  country,
  urgency,
  status,
  number_of_offers,
  listed_at,
  expires_at,
  terms_locked_at,
  contracted_at,
  cancelled_at,
  views_count,
  admin_review_status,
  admin_review_note,
  admin_reviewed_by,
  admin_reviewed_at,
  details,
  created_at
)
SELECT
  lr.id,
  'loan',
  lr.borrower_id,
  lr.title,
  COALESCE(NULLIF(lr.description, ''), lr.purpose),
  'Loans and Financing',
  'financial_services',
  private.map_loan_capability_slug(lr.loan_category, lr.loan_purpose),
  lr.requested_amount,
  COALESCE(c.currency_code, 'UGX'),
  lr.district,
  lr.country,
  lr.repayment_timeline,
  CASE WHEN lr.status::text = 'contracted' THEN 'matched' ELSE lr.status::text END,
  lr.number_of_offers,
  lr.listed_at,
  lr.expires_at,
  lr.terms_locked_at,
  lr.contracted_at,
  lr.cancelled_at,
  lr.views_count,
  COALESCE(lr.admin_review_status, 'clear'),
  lr.admin_review_note,
  lr.admin_reviewed_by,
  lr.admin_reviewed_at,
  jsonb_build_object(
    'source_table', 'loan_requests',
    'loan_category', lr.loan_category,
    'loan_purpose', lr.loan_purpose,
    'purpose', lr.purpose,
    'requested_amount', lr.requested_amount,
    'duration_months', lr.duration_months,
    'preferred_repayment_plan', lr.preferred_repayment_plan,
    'repayment_amount_per_period', lr.repayment_amount_per_period,
    'repayment_timeline', lr.repayment_timeline,
    'has_collateral', lr.has_collateral,
    'collateral_details', lr.collateral_details,
    'collateral_estimated_value', lr.collateral_estimated_value,
    'collateral_location', lr.collateral_location,
    'suggested_interest_rate_pct', lr.suggested_interest_rate_pct,
    'suggested_late_fee_pct', lr.suggested_late_fee_pct,
    'suggested_repayment_frequency', lr.suggested_repayment_frequency,
    'suggested_installment_amount', lr.suggested_installment_amount
  ),
  lr.created_at
FROM public.loan_requests lr
LEFT JOIN public.countries c ON c.code = lr.country
ON CONFLICT (request_id) DO UPDATE SET
  request_type = EXCLUDED.request_type,
  requester_id = EXCLUDED.requester_id,
  title = EXCLUDED.title,
  specification = EXCLUDED.specification,
  category = EXCLUDED.category,
  category_slug = EXCLUDED.category_slug,
  capability_slug = EXCLUDED.capability_slug,
  budget = EXCLUDED.budget,
  currency = EXCLUDED.currency,
  location = EXCLUDED.location,
  country = EXCLUDED.country,
  urgency = EXCLUDED.urgency,
  status = EXCLUDED.status,
  number_of_offers = EXCLUDED.number_of_offers,
  listed_at = EXCLUDED.listed_at,
  expires_at = EXCLUDED.expires_at,
  terms_locked_at = EXCLUDED.terms_locked_at,
  contracted_at = EXCLUDED.contracted_at,
  cancelled_at = EXCLUDED.cancelled_at,
  views_count = EXCLUDED.views_count,
  admin_review_status = EXCLUDED.admin_review_status,
  admin_review_note = EXCLUDED.admin_review_note,
  admin_reviewed_by = EXCLUDED.admin_reviewed_by,
  admin_reviewed_at = EXCLUDED.admin_reviewed_at,
  details = EXCLUDED.details;

INSERT INTO public.needs_requests (
  request_id,
  request_type,
  requester_id,
  title,
  specification,
  category,
  category_slug,
  capability_slug,
  budget,
  currency,
  location,
  country,
  urgency,
  status,
  number_of_offers,
  listed_at,
  expires_at,
  terms_locked_at,
  contracted_at,
  cancelled_at,
  views_count,
  admin_review_status,
  admin_review_note,
  admin_reviewed_by,
  admin_reviewed_at,
  details,
  created_at
)
SELECT
  fr.id,
  'forex',
  fr.requester_id,
  fr.currency_held || ' → ' || fr.currency_needed,
  'Exchange ' || fr.amount::text || ' ' || fr.currency_held || ' to ' || fr.currency_needed || ' via ' || fr.settlement_preference,
  'Forex and Money Services',
  'forex_money_services',
  (SELECT slug FROM public.need_capabilities WHERE slug = 'forex_currency_exchange' LIMIT 1),
  fr.amount,
  fr.currency_held,
  fr.country,
  fr.country,
  CASE WHEN fr.is_urgent THEN 'Urgent' ELSE 'Flexible' END,
  CASE WHEN fr.status::text = 'contracted' THEN 'matched' ELSE fr.status::text END,
  fr.number_of_offers,
  fr.listed_at,
  fr.expires_at,
  fr.terms_locked_at,
  fr.contracted_at,
  fr.cancelled_at,
  fr.views_count,
  COALESCE(fr.admin_review_status, 'clear'),
  fr.admin_review_note,
  fr.admin_reviewed_by,
  fr.admin_reviewed_at,
  jsonb_build_object(
    'source_table', 'forex_requests',
    'currency_held', fr.currency_held,
    'currency_needed', fr.currency_needed,
    'amount', fr.amount,
    'preferred_rate', fr.preferred_rate,
    'settlement_preference', fr.settlement_preference,
    'is_urgent', fr.is_urgent
  ),
  fr.created_at
FROM public.forex_requests fr
ON CONFLICT (request_id) DO UPDATE SET
  request_type = EXCLUDED.request_type,
  requester_id = EXCLUDED.requester_id,
  title = EXCLUDED.title,
  specification = EXCLUDED.specification,
  category = EXCLUDED.category,
  category_slug = EXCLUDED.category_slug,
  capability_slug = EXCLUDED.capability_slug,
  budget = EXCLUDED.budget,
  currency = EXCLUDED.currency,
  location = EXCLUDED.location,
  country = EXCLUDED.country,
  urgency = EXCLUDED.urgency,
  status = EXCLUDED.status,
  number_of_offers = EXCLUDED.number_of_offers,
  listed_at = EXCLUDED.listed_at,
  expires_at = EXCLUDED.expires_at,
  terms_locked_at = EXCLUDED.terms_locked_at,
  contracted_at = EXCLUDED.contracted_at,
  cancelled_at = EXCLUDED.cancelled_at,
  views_count = EXCLUDED.views_count,
  admin_review_status = EXCLUDED.admin_review_status,
  admin_review_note = EXCLUDED.admin_review_note,
  admin_reviewed_by = EXCLUDED.admin_reviewed_by,
  admin_reviewed_at = EXCLUDED.admin_reviewed_at,
  details = EXCLUDED.details;

UPDATE public.loan_requests
SET need_id = id
WHERE need_id IS DISTINCT FROM id;

UPDATE public.forex_requests
SET need_id = id
WHERE need_id IS DISTINCT FROM id;

ALTER TABLE public.needs_requests ENABLE TRIGGER USER;

-- 8. Refresh v_needs_listings preserving existing columns and adding request_type at the end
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

GRANT SELECT ON public.v_needs_listings TO anon, authenticated;

COMMIT;
