-- Allow capability owners to view their own inactive/proof-pending
-- provider_capabilities rows (while still enforcing market/plan visibility)
-- so roles awaiting proof approval appear immediately on Provider Services.
-- Safe to rerun in the Supabase SQL editor.

BEGIN;

DO $$
BEGIN
  IF to_regclass('public.provider_capabilities') IS NULL
     OR to_regprocedure('private.is_admin()') IS NULL
     OR to_regprocedure('private.provider_service_is_market_visible(text, uuid, uuid)') IS NULL THEN
    RAISE EXCEPTION 'Apply the provider_capabilities and category market control schemas first.';
  END IF;
END;
$$;

DROP POLICY IF EXISTS "Provider capabilities visible for active market categories" ON public.provider_capabilities;
CREATE POLICY "Provider capabilities visible for active market categories"
  ON public.provider_capabilities FOR SELECT
  USING (
    private.is_admin()
    OR (
      (is_active OR user_id = auth.uid())
      AND private.provider_service_is_market_visible(capability_slug, user_id, auth.uid())
    )
  );

COMMIT;
