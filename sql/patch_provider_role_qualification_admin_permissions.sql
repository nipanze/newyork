-- Allow the admin API's server-only fallback to review submitted role claims.
BEGIN;

DO $$
BEGIN
  IF to_regclass('public.provider_role_qualification_claims') IS NULL
     OR to_regclass('public.audit_logs') IS NULL THEN
    RAISE EXCEPTION 'Apply the provider role qualification and audit schemas first.';
  END IF;
END;
$$;

GRANT SELECT (id, status)
  ON public.provider_role_qualification_claims TO service_role;
GRANT UPDATE (status, reject_reason, expires_at, reviewed_by, reviewed_at, updated_at)
  ON public.provider_role_qualification_claims TO service_role;
GRANT INSERT ON public.audit_logs TO service_role;

COMMIT;
