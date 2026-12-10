-- Keep the legacy subscription enum and setting keys unchanged while removing
-- "Lender" from existing Provider-plan error messages and admin descriptions.
BEGIN;

DO $$
DECLARE
    v_function RECORD;
BEGIN
    FOR v_function IN
        SELECT pg_get_functiondef(p.oid) AS definition
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND p.proname IN ('trg_fn_validate_offer', 'trg_fn_validate_forex_offer')
          AND p.prosrc LIKE '%A Lender or Pro subscription is required%'
    LOOP
        EXECUTE replace(
            v_function.definition,
            'A Lender or Pro subscription is required',
            'A Provider or Pro subscription is required'
        );
    END LOOP;
END;
$$;

DO $$
DECLARE
    v_function RECORD;
BEGIN
    FOR v_function IN
        SELECT pg_get_functiondef(p.oid) AS definition
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND p.proname = 'admin_update_need_category_control'
          AND p.prosrc LIKE '%Allowed plans must contain only free, lender, and pro.%'
    LOOP
        EXECUTE replace(
            v_function.definition,
            'Allowed plans must contain only free, lender, and pro.',
            'Allowed plans must contain only Free, Provider, and Pro.'
        );
    END LOOP;
END;
$$;

UPDATE public.system_settings
SET description = CASE setting_key
    WHEN 'max_active_requests_lender'
        THEN 'Maximum active requests across Loans and Needs for Provider subscribers (legacy lender setting key)'
    WHEN 'max_active_needs_lender'
        THEN 'Max active Needs for Provider plan (legacy lender setting key)'
    WHEN 'max_active_responses_lender'
        THEN 'Maximum active Needs responses for Provider subscribers (legacy lender setting key)'
    WHEN 'loan_products_max_active_lender'
        THEN 'Maximum active loan products for Provider plan (legacy lender setting key)'
    WHEN 'loan_products_max_featured_lender'
        THEN 'Maximum featured loan products for Provider plan (legacy lender setting key)'
END
WHERE setting_key IN (
    'max_active_requests_lender',
    'max_active_needs_lender',
    'max_active_responses_lender',
    'loan_products_max_active_lender',
    'loan_products_max_featured_lender'
);

COMMIT;
