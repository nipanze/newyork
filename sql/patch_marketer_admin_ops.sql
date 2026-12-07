-- Atomic referral-code rotation for the admin dashboard.
-- The admin API verifies the caller before invoking this service-role-only function.

CREATE OR REPLACE FUNCTION public.admin_regenerate_marketer_referral_code(p_marketer_id UUID)
RETURNS TABLE(old_code TEXT, new_code TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_profile_id UUID;
    v_full_name TEXT;
    v_old_code TEXT;
    v_new_code TEXT;
BEGIN
    SELECT rm.profile_id, p.full_name, rm.referral_code
      INTO v_profile_id, v_full_name, v_old_code
      FROM public.referral_marketers AS rm
      JOIN public.profiles AS p ON p.id = rm.profile_id
     WHERE rm.id = p_marketer_id
     FOR UPDATE OF rm, p;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Marketer not found';
    END IF;

    v_new_code := private.generate_referral_code(v_full_name);

    UPDATE public.profiles
       SET referral_code = v_new_code,
           updated_at = CURRENT_TIMESTAMP
     WHERE id = v_profile_id;

    UPDATE public.referral_marketers
       SET referral_code = v_new_code,
           updated_at = CURRENT_TIMESTAMP
     WHERE id = p_marketer_id;

    RETURN QUERY SELECT v_old_code, v_new_code;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_regenerate_marketer_referral_code(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_regenerate_marketer_referral_code(UUID) TO service_role;
