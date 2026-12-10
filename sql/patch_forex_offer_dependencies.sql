-- Run on existing databases to restore the user-block checks used by Forex offers.
BEGIN;

CREATE SCHEMA IF NOT EXISTS private;

CREATE TABLE IF NOT EXISTS public.user_blocks (
    id         UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    blocker_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    blocked_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_user_blocks_pair UNIQUE (blocker_id, blocked_id),
    CONSTRAINT chk_user_blocks_not_self CHECK (blocker_id <> blocked_id)
);

CREATE INDEX IF NOT EXISTS idx_user_blocks_blocker_id
    ON public.user_blocks (blocker_id);
CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked_id
    ON public.user_blocks (blocked_id);

ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION private.is_blocked_from_future_request(
    p_owner_id UUID,
    p_viewer_id UUID,
    p_listed_at TIMESTAMP
)
RETURNS BOOLEAN
LANGUAGE SQL
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
    SELECT p_owner_id IS NOT NULL
       AND p_viewer_id IS NOT NULL
       AND p_owner_id <> p_viewer_id
       AND EXISTS (
           SELECT 1
           FROM public.user_blocks ub
           WHERE ub.blocker_id = p_owner_id
             AND ub.blocked_id = p_viewer_id
             AND ub.created_at <= COALESCE(p_listed_at, CURRENT_TIMESTAMP)
       );
$$;

GRANT USAGE ON SCHEMA private TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.is_blocked_from_future_request(UUID, UUID, TIMESTAMP)
    TO authenticated, service_role;

DROP POLICY IF EXISTS "user_blocks: blocker manages rows" ON public.user_blocks;
CREATE POLICY "user_blocks: blocker manages rows"
    ON public.user_blocks FOR ALL TO authenticated
    USING (blocker_id = auth.uid() OR private.is_admin())
    WITH CHECK (blocker_id = auth.uid() OR private.is_admin());

DROP POLICY IF EXISTS "forex_offers: offer_maker insert" ON public.forex_offers;
CREATE POLICY "forex_offers: offer_maker insert"
    ON public.forex_offers FOR INSERT TO authenticated
    WITH CHECK (
        offer_maker_id = auth.uid()
        AND EXISTS (
            SELECT 1
            FROM public.forex_requests fr
            WHERE fr.id = forex_offers.request_id
              AND NOT private.is_blocked_from_future_request(
                  fr.requester_id,
                  auth.uid(),
                  fr.listed_at
              )
        )
    );

CREATE OR REPLACE FUNCTION public.trg_fn_validate_forex_offer()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_listing forex_requests%ROWTYPE;
    v_plan subscription_plan_enum;
BEGIN
    SELECT * INTO v_listing
    FROM forex_requests
    WHERE id = NEW.request_id;

    IF v_listing.status != 'active' THEN
        RAISE EXCEPTION 'NIPANZE_FOREX_LISTING_NOT_ACTIVE: This forex request is no longer accepting offers.'
            USING ERRCODE = 'P0010';
    END IF;

    IF v_listing.expires_at < NOW() THEN
        RAISE EXCEPTION 'NIPANZE_FOREX_LISTING_EXPIRED: This forex request has expired.'
            USING ERRCODE = 'P0011';
    END IF;

    IF v_listing.requester_id = NEW.offer_maker_id THEN
        RAISE EXCEPTION 'NIPANZE_SELF_OFFER: You cannot make an offer on your own forex request.'
            USING ERRCODE = 'P0012';
    END IF;

    IF private.is_blocked_from_future_request(
        v_listing.requester_id,
        NEW.offer_maker_id,
        v_listing.listed_at
    ) THEN
        RAISE EXCEPTION 'NIPANZE_BLOCKED: You cannot make an offer on this forex request.'
            USING ERRCODE = 'P0017';
    END IF;

    SELECT plan INTO v_plan
    FROM subscriptions
    WHERE user_id = NEW.offer_maker_id
      AND status = 'active';

    IF v_plan NOT IN ('lender', 'pro') THEN
        RAISE EXCEPTION 'NIPANZE_SUBSCRIPTION_REQUIRED: A Provider or Pro subscription is required to make forex offers.'
            USING ERRCODE = 'P0014';
    END IF;

    NEW.terms_locked_at := COALESCE(NEW.terms_locked_at, NOW());
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_forex_offer ON public.forex_offers;
CREATE TRIGGER trg_validate_forex_offer
    BEFORE INSERT ON public.forex_offers
    FOR EACH ROW EXECUTE FUNCTION public.trg_fn_validate_forex_offer();

COMMIT;
