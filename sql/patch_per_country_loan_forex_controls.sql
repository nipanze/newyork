-- Enforce per-country and global category availability (from need_categories and
-- need_category_country_settings) on Loan and Forex listings and request posting.
-- Needs listings, Needs posting, and Provider Services already enforce these rules
-- via sql/patch_category_market_control.sql.
-- Idempotent: safe to re-run.

BEGIN;

DO $$
BEGIN
  IF to_regclass('public.need_categories') IS NULL
     OR to_regclass('public.need_category_country_settings') IS NULL
     OR to_regclass('public.loan_requests') IS NULL
     OR to_regclass('public.forex_requests') IS NULL
     OR to_regprocedure('private.category_is_enabled_for_country(text,text)') IS NULL
     OR to_regprocedure('private.category_plan_is_allowed(text,text)') IS NULL THEN
    RAISE EXCEPTION 'Apply sql/patch_category_market_control.sql and sql/patch_unify_loans_forex_under_needs.sql first.';
  END IF;
END;
$$;

-- 1. Enforce market/category availability on loan_requests posting
CREATE OR REPLACE FUNCTION private.trg_fn_enforce_loan_category_market()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_category_active BOOLEAN;
  v_user_plan TEXT;
BEGIN
  SELECT c.is_active INTO v_category_active
  FROM public.need_categories c
  WHERE c.slug = 'financial_services';

  IF COALESCE(v_category_active, FALSE) = FALSE
     OR NOT private.category_is_enabled_for_country('financial_services', NEW.country) THEN
    RAISE EXCEPTION 'Loans and Financing is currently disabled in %.', NEW.country
      USING ERRCODE = 'P0001';
  END IF;

  v_user_plan := private.user_subscription_plan(NEW.borrower_id);
  IF NOT private.category_plan_is_allowed('financial_services', v_user_plan) THEN
    RAISE EXCEPTION 'Loans and Financing is not available on your current plan.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_loan_category_market ON public.loan_requests;
CREATE TRIGGER trg_enforce_loan_category_market
  BEFORE INSERT ON public.loan_requests
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_fn_enforce_loan_category_market();

-- 2. Enforce market/category availability on forex_requests posting
CREATE OR REPLACE FUNCTION private.trg_fn_enforce_forex_category_market()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private, pg_temp
AS $$
DECLARE
  v_category_active BOOLEAN;
  v_user_plan TEXT;
BEGIN
  SELECT c.is_active INTO v_category_active
  FROM public.need_categories c
  WHERE c.slug = 'forex_money_services';

  IF COALESCE(v_category_active, FALSE) = FALSE
     OR NOT private.category_is_enabled_for_country('forex_money_services', NEW.country) THEN
    RAISE EXCEPTION 'Forex and Money Services is currently disabled in %.', NEW.country
      USING ERRCODE = 'P0001';
  END IF;

  v_user_plan := private.user_subscription_plan(NEW.requester_id);
  IF NOT private.category_plan_is_allowed('forex_money_services', v_user_plan) THEN
    RAISE EXCEPTION 'Forex and Money Services is not available on your current plan.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_forex_category_market ON public.forex_requests;
CREATE TRIGGER trg_enforce_forex_category_market
  BEFORE INSERT ON public.forex_requests
  FOR EACH ROW
  EXECUTE FUNCTION private.trg_fn_enforce_forex_category_market();

-- 3. Filter v_loan_listings by need_categories ('financial_services') and country availability
--    Preserve the exact live column list via pg_get_viewdef to avoid 42P16 column-mismatch errors.
DO $$
DECLARE
  v_def TEXT;
  v_filter TEXT := $f$
  AND EXISTS (
    SELECT 1
    FROM public.need_categories category
    WHERE category.slug = 'financial_services'
      AND category.is_active
      AND private.category_is_enabled_for_country('financial_services', lr.country)
      AND private.category_plan_is_allowed('financial_services', private.user_subscription_plan(p.id))
      AND (
        private.is_admin()
        OR private.category_plan_is_allowed('financial_services', private.user_subscription_plan(auth.uid()))
      )
  )$f$;
BEGIN
  IF to_regclass('public.v_loan_listings') IS NOT NULL THEN
    v_def := pg_get_viewdef('public.v_loan_listings'::regclass, true);
    IF v_def NOT ILIKE '%category_is_enabled_for_country%' THEN
      v_def := regexp_replace(v_def, ';\s*$', '');
      EXECUTE 'CREATE OR REPLACE VIEW public.v_loan_listings AS ' || v_def || v_filter;
    END IF;
  END IF;
END;
$$;

-- 4. Filter v_forex_listings by need_categories ('forex_money_services') and country availability
DO $$
DECLARE
  v_def TEXT;
  v_filter TEXT := $f$
  AND EXISTS (
    SELECT 1
    FROM public.need_categories category
    WHERE category.slug = 'forex_money_services'
      AND category.is_active
      AND private.category_is_enabled_for_country('forex_money_services', fr.country)
      AND private.category_plan_is_allowed('forex_money_services', private.user_subscription_plan(p.id))
      AND (
        private.is_admin()
        OR private.category_plan_is_allowed('forex_money_services', private.user_subscription_plan(auth.uid()))
      )
  )$f$;
BEGIN
  IF to_regclass('public.v_forex_listings') IS NOT NULL THEN
    v_def := pg_get_viewdef('public.v_forex_listings'::regclass, true);
    IF v_def NOT ILIKE '%category_is_enabled_for_country%' THEN
      v_def := regexp_replace(v_def, ';\s*$', '');
      EXECUTE 'CREATE OR REPLACE VIEW public.v_forex_listings AS ' || v_def || v_filter;
    END IF;
  END IF;
END;
$$;

COMMIT;
