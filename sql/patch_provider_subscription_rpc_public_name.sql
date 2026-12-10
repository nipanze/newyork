-- Return the public Provider plan name from the subscription RPC while
-- preserving the legacy `lender` value in subscriptions and its enum.
BEGIN;

CREATE OR REPLACE FUNCTION public.get_my_subscription_plan()
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_plan TEXT;
BEGIN
    SELECT CASE plan::TEXT
               WHEN 'lender' THEN 'provider'
               ELSE plan::TEXT
           END
    INTO v_plan
    FROM public.subscriptions
    WHERE user_id = auth.uid()
      AND status = 'active'
    ORDER BY created_at DESC
    LIMIT 1;

    IF v_plan IS NULL THEN
        RETURN 'free';
    END IF;
    RETURN v_plan;
END;
$$;

COMMIT;
