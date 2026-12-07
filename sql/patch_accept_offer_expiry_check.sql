-- Run after schema.sql on existing databases. Acceptance must recheck the
-- parent listing while holding its row lock, including its expiry deadline.
BEGIN;

CREATE OR REPLACE FUNCTION private.accept_offer_internal(
    p_request_id  UUID,
    p_offer_id    UUID,
    p_borrower_id UUID,
    p_caller_id   UUID
)
RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = '' AS $$
DECLARE
    v_listing public.loan_requests%ROWTYPE;
    v_offer public.loan_offers%ROWTYPE;
    v_borrower public.profiles%ROWTYPE;
    v_lender public.profiles%ROWTYPE;
    v_currency_code TEXT;
    v_agreement_id UUID;
    v_total_repayment BIGINT;
    v_agreement_text TEXT;
    v_snapshot JSONB;
BEGIN
    IF p_caller_id IS NULL OR p_caller_id != p_borrower_id THEN
        RAISE EXCEPTION 'NIPANZE_UNAUTHORIZED: Caller is not the borrower.'
            USING ERRCODE = 'P0021';
    END IF;

    SELECT * INTO v_listing
    FROM public.loan_requests
    WHERE id = p_request_id
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'NIPANZE_LISTING_NOT_FOUND' USING ERRCODE = 'P0020';
    END IF;
    IF v_listing.borrower_id != p_borrower_id THEN
        RAISE EXCEPTION 'NIPANZE_UNAUTHORIZED: Only the listing owner can accept a bid.'
            USING ERRCODE = 'P0021';
    END IF;
    IF v_listing.status IS DISTINCT FROM 'active'
       OR v_listing.expires_at IS NULL
       OR v_listing.expires_at <= clock_timestamp() THEN
        RAISE EXCEPTION 'NIPANZE_LISTING_NOT_ACTIVE_OR_EXPIRED: This listing is no longer accepting offers.'
            USING ERRCODE = 'P0022';
    END IF;

    SELECT * INTO v_offer
    FROM public.loan_offers
    WHERE id = p_offer_id AND request_id = p_request_id
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'NIPANZE_OFFER_NOT_FOUND' USING ERRCODE = 'P0023';
    END IF;
    IF v_offer.status != 'pending' THEN
        RAISE EXCEPTION 'NIPANZE_OFFER_NOT_PENDING: This bid is no longer available.'
            USING ERRCODE = 'P0024';
    END IF;

    SELECT * INTO v_borrower FROM public.profiles WHERE id = p_borrower_id;
    SELECT * INTO v_lender FROM public.profiles WHERE id = v_offer.lender_id;
    SELECT currency_code INTO v_currency_code
    FROM public.countries
    WHERE code = v_listing.country;

    v_total_repayment :=
        ROUND(v_offer.offer_amount * (1 + (v_offer.interest_rate_pct / 100.0)))::BIGINT;

    v_snapshot := JSONB_BUILD_OBJECT(
        'request_id', p_request_id,
        'offer_id', p_offer_id,
        'borrower_id', p_borrower_id,
        'lender_id', v_offer.lender_id,
        'country', v_listing.country,
        'currency_code', v_currency_code,
        'loan_amount', v_offer.offer_amount,
        'interest_rate_pct', v_offer.interest_rate_pct,
        'total_repayment_amount', v_total_repayment,
        'repayment_frequency', v_offer.repayment_frequency,
        'installment_amount', v_offer.installment_amount,
        'repayment_period', v_listing.duration_months,
        'late_fee_pct', v_offer.late_fee_pct,
        'late_fee_rule', 'Late fee applies only to missed installment amount, not total balance.',
        'start_date', CURRENT_DATE,
        'end_date', CURRENT_DATE + (v_listing.duration_months || ' months')::INTERVAL,
        'duration_months', v_listing.duration_months,
        'legal_disclaimer', 'Nipanze provides this agreement for convenience only. The final obligation is solely between borrower and lender. Nipanze does not enforce repayment or hold funds.',
        'locked_at', NOW()
    );

    v_agreement_text := public.fn_generate_locked_contract_text(
        v_borrower.full_name,
        v_lender.full_name,
        v_offer.offer_amount,
        v_offer.interest_rate_pct,
        v_total_repayment,
        v_offer.repayment_frequency,
        v_offer.installment_amount,
        v_listing.duration_months,
        v_offer.late_fee_pct,
        v_currency_code
    );

    UPDATE public.loan_offers
    SET status = 'accepted', accepted_at = NOW()
    WHERE id = p_offer_id;

    UPDATE public.loan_offers
    SET status = 'rejected', updated_at = NOW()
    WHERE request_id = p_request_id
      AND id != p_offer_id
      AND status = 'pending';

    UPDATE public.loan_requests
    SET status = 'contracted', contracted_at = NOW()
    WHERE id = p_request_id;

    INSERT INTO public.agreements (
        offer_id,
        request_id,
        repayment_frequency,
        repayment_amount,
        repayment_period,
        total_repayment_amount,
        late_payment_penalty_pct,
        agreement_text,
        agreement_snapshot,
        status,
        borrower_agreed_at,
        lender_agreed_at,
        locked_at
    )
    VALUES (
        p_offer_id,
        p_request_id,
        v_offer.repayment_frequency::public.repayment_frequency_enum,
        v_offer.installment_amount,
        v_listing.duration_months,
        v_total_repayment,
        v_offer.late_fee_pct,
        v_agreement_text,
        v_snapshot,
        'locked'::public.agreement_status_enum,
        NOW(),
        NOW(),
        NOW()
    )
    ON CONFLICT (offer_id) DO UPDATE
       SET repayment_period = EXCLUDED.repayment_period,
           total_repayment_amount = EXCLUDED.total_repayment_amount,
           agreement_text = EXCLUDED.agreement_text,
           agreement_snapshot = EXCLUDED.agreement_snapshot,
           status = 'locked'::public.agreement_status_enum,
           borrower_agreed_at = COALESCE(public.agreements.borrower_agreed_at, NOW()),
           lender_agreed_at = COALESCE(public.agreements.lender_agreed_at, NOW()),
           locked_at = COALESCE(public.agreements.locked_at, NOW())
    RETURNING id INTO v_agreement_id;

    INSERT INTO public.notifications (user_id, type, title, body, request_id, offer_id)
    VALUES
        (p_borrower_id, 'agreement_locked', 'Contract generated',
         'Your selected bid is locked into a contract. Unlock contact details to connect.',
         p_request_id, p_offer_id),
        (v_offer.lender_id, 'agreement_locked', 'Contract generated',
         'Your bid was accepted and locked into a contract. Contact unlock is now available.',
         p_request_id, p_offer_id);

    INSERT INTO public.audit_logs (user_id, event_type, entity_type, entity_id, action, new_values)
    VALUES
        (p_borrower_id, 'offer_accepted', 'loan_offers', p_offer_id, 'accept_offer', v_snapshot),
        (p_borrower_id, 'agreement_locked', 'agreements', v_agreement_id, 'generate_locked_contract', v_snapshot);

    RETURN v_agreement_id;
END;
$$;

GRANT EXECUTE ON FUNCTION private.accept_offer_internal(uuid, uuid, uuid, uuid)
  TO authenticated, service_role;

COMMIT;
