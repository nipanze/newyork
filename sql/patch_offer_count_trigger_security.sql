-- Run after schema.sql on existing databases. Offer-count triggers must update
-- parent listing counters even when the caller cannot update those listings.
BEGIN;

CREATE OR REPLACE FUNCTION public.trg_fn_sync_offer_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request_id uuid;
BEGIN
  v_request_id := COALESCE(NEW.request_id, OLD.request_id);

  UPDATE public.loan_requests lr
  SET number_of_offers = (
    SELECT COUNT(*)::integer
    FROM public.loan_offers lo
    WHERE lo.request_id = v_request_id
      AND lo.status = 'pending'
  )
  WHERE lr.id = v_request_id;

  RETURN COALESCE(NEW, OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION public.trg_fn_sync_forex_offer_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request_id uuid;
BEGIN
  v_request_id := COALESCE(NEW.request_id, OLD.request_id);

  UPDATE public.forex_requests fr
  SET number_of_offers = (
    SELECT COUNT(*)::integer
    FROM public.forex_offers fo
    WHERE fo.request_id = v_request_id
      AND fo.status = 'pending'
  )
  WHERE fr.id = v_request_id;

  RETURN COALESCE(NEW, OLD);
END;
$function$;

REVOKE ALL ON FUNCTION public.trg_fn_sync_offer_count()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_sync_forex_offer_count()
  FROM PUBLIC, anon, authenticated;

COMMIT;
