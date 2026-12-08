-- Persistent admin-review flags for loan and forex requests.

DO $$
BEGIN
    IF to_regclass('public.loan_requests') IS NULL
       OR to_regclass('public.forex_requests') IS NULL THEN
        RAISE EXCEPTION 'Apply the loan and forex schema before the admin moderation patch.';
    END IF;
END;
$$;

ALTER TABLE public.loan_requests
    ADD COLUMN IF NOT EXISTS admin_review_status TEXT NOT NULL DEFAULT 'clear',
    ADD COLUMN IF NOT EXISTS admin_review_note TEXT,
    ADD COLUMN IF NOT EXISTS admin_reviewed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS admin_reviewed_at TIMESTAMPTZ;

ALTER TABLE public.forex_requests
    ADD COLUMN IF NOT EXISTS admin_review_status TEXT NOT NULL DEFAULT 'clear',
    ADD COLUMN IF NOT EXISTS admin_review_note TEXT,
    ADD COLUMN IF NOT EXISTS admin_reviewed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS admin_reviewed_at TIMESTAMPTZ;

ALTER TABLE public.loan_requests
    DROP CONSTRAINT IF EXISTS chk_loan_requests_admin_review_status,
    ADD CONSTRAINT chk_loan_requests_admin_review_status
        CHECK (admin_review_status IN ('clear', 'review'));

ALTER TABLE public.forex_requests
    DROP CONSTRAINT IF EXISTS chk_forex_requests_admin_review_status,
    ADD CONSTRAINT chk_forex_requests_admin_review_status
        CHECK (admin_review_status IN ('clear', 'review'));

CREATE INDEX IF NOT EXISTS idx_loan_requests_admin_review
    ON public.loan_requests(admin_review_status, listed_at DESC);
CREATE INDEX IF NOT EXISTS idx_forex_requests_admin_review
    ON public.forex_requests(admin_review_status, listed_at DESC);
