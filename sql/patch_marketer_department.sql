-- Additive, repeatable admin/referral department patch.
-- Requires the base profiles, countries, referrals, and audit_logs tables.

DO $$
BEGIN
    IF to_regclass('public.profiles') IS NULL
       OR to_regclass('public.countries') IS NULL
       OR to_regclass('public.referrals') IS NULL
       OR to_regclass('public.audit_logs') IS NULL THEN
        RAISE EXCEPTION 'Apply the base schema before the Marketer department patch.';
    END IF;
END;
$$;

CREATE SCHEMA IF NOT EXISTS private;

CREATE TABLE IF NOT EXISTS public.referral_campaigns (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL,
    description TEXT,
    country TEXT REFERENCES public.countries(code),
    start_date DATE,
    end_date DATE,
    status TEXT NOT NULL DEFAULT 'draft',
    qualification_event TEXT NOT NULL DEFAULT 'verified_referral',
    reward_type TEXT NOT NULL DEFAULT 'fixed',
    reward_amount BIGINT NOT NULL DEFAULT 0,
    reward_currency TEXT NOT NULL DEFAULT 'UGX',
    max_reward_per_referral BIGINT,
    campaign_budget BIGINT,
    max_referrals INTEGER,
    eligible_plans TEXT[] NOT NULL DEFAULT ARRAY['free','lender','pro']::TEXT[],
    terms TEXT,
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS public.referral_marketers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    profile_id UUID NOT NULL UNIQUE REFERENCES public.profiles(id) ON DELETE CASCADE,
    referral_code TEXT NOT NULL UNIQUE,
    status TEXT NOT NULL DEFAULT 'active',
    default_campaign_id UUID REFERENCES public.referral_campaigns(id) ON DELETE SET NULL,
    joined_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_activity_at TIMESTAMPTZ,
    risk_status TEXT NOT NULL DEFAULT 'clear',
    risk_reason TEXT,
    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE public.referrals
    ADD COLUMN IF NOT EXISTS referral_code TEXT,
    ADD COLUMN IF NOT EXISTS campaign_id UUID REFERENCES public.referral_campaigns(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS source TEXT,
    ADD COLUMN IF NOT EXISTS country TEXT REFERENCES public.countries(code),
    ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'registered',
    ADD COLUMN IF NOT EXISTS registered_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS qualifying_event TEXT,
    ADD COLUMN IF NOT EXISTS qualified_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS reward_amount BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS reward_currency TEXT,
    ADD COLUMN IF NOT EXISTS reward_status TEXT NOT NULL DEFAULT 'none',
    ADD COLUMN IF NOT EXISTS payout_status TEXT NOT NULL DEFAULT 'none',
    ADD COLUMN IF NOT EXISTS fraud_status TEXT NOT NULL DEFAULT 'clear',
    ADD COLUMN IF NOT EXISTS fraud_reason TEXT,
    ADD COLUMN IF NOT EXISTS metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP;

ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS referral_code TEXT,
    ADD COLUMN IF NOT EXISTS referred_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS referral_status TEXT NOT NULL DEFAULT 'none',
    ADD COLUMN IF NOT EXISTS marketing_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS marketing_country TEXT REFERENCES public.countries(code),
    ADD COLUMN IF NOT EXISTS marketing_joined_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS referred_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS public.referral_rewards (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    marketer_id UUID NOT NULL REFERENCES public.referral_marketers(id) ON DELETE CASCADE,
    referral_id UUID REFERENCES public.referrals(id) ON DELETE SET NULL,
    campaign_id UUID REFERENCES public.referral_campaigns(id) ON DELETE SET NULL,
    referred_user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    reward_type TEXT NOT NULL DEFAULT 'fixed',
    amount BIGINT NOT NULL DEFAULT 0,
    currency TEXT NOT NULL DEFAULT 'UGX',
    status TEXT NOT NULL DEFAULT 'pending',
    reason TEXT,
    approved_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    approved_at TIMESTAMPTZ,
    rejected_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    rejected_at TIMESTAMPTZ,
    paid_at TIMESTAMPTZ,
    campaign_reward_snapshot JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS public.referral_payouts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    marketer_id UUID NOT NULL REFERENCES public.referral_marketers(id) ON DELETE CASCADE,
    amount BIGINT NOT NULL DEFAULT 0,
    currency TEXT NOT NULL DEFAULT 'UGX',
    payout_method TEXT,
    payout_destination_ref TEXT,
    status TEXT NOT NULL DEFAULT 'requested',
    failure_reason TEXT,
    requested_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    approved_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    approved_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS public.referral_events (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    marketer_id UUID REFERENCES public.referral_marketers(id) ON DELETE SET NULL,
    referral_id UUID REFERENCES public.referrals(id) ON DELETE SET NULL,
    campaign_id UUID REFERENCES public.referral_campaigns(id) ON DELETE SET NULL,
    event_type TEXT NOT NULL,
    actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE public.referral_campaigns
    DROP CONSTRAINT IF EXISTS chk_referral_campaign_status,
    ADD CONSTRAINT chk_referral_campaign_status
        CHECK (status IN ('draft', 'active', 'paused', 'ended', 'deactivated')),
    DROP CONSTRAINT IF EXISTS chk_referral_campaign_reward_type,
    ADD CONSTRAINT chk_referral_campaign_reward_type
        CHECK (reward_type IN ('fixed', 'tiered', 'manual')),
    DROP CONSTRAINT IF EXISTS chk_referral_campaign_reward_amount,
    ADD CONSTRAINT chk_referral_campaign_reward_amount CHECK (reward_amount >= 0);

ALTER TABLE public.referral_marketers
    DROP CONSTRAINT IF EXISTS chk_referral_marketer_status,
    ADD CONSTRAINT chk_referral_marketer_status
        CHECK (status IN ('new', 'active', 'suspended', 'deactivated', 'under_review')),
    DROP CONSTRAINT IF EXISTS chk_referral_marketer_risk_status,
    ADD CONSTRAINT chk_referral_marketer_risk_status CHECK (risk_status IN ('clear', 'review', 'flagged'));

ALTER TABLE public.referrals
    DROP CONSTRAINT IF EXISTS chk_referrals_status,
    ADD CONSTRAINT chk_referrals_status
        CHECK (status IN ('clicked', 'registered', 'verified', 'qualified', 'reward_pending', 'reward_earned', 'paid', 'rejected', 'fraud_flagged', 'fraud_hold', 'cancelled')),
    DROP CONSTRAINT IF EXISTS chk_referrals_reward_status,
    ADD CONSTRAINT chk_referrals_reward_status
        CHECK (reward_status IN ('none', 'pending', 'earned', 'approved', 'rejected', 'paid', 'cancelled', 'fraud_hold')),
    DROP CONSTRAINT IF EXISTS chk_referrals_payout_status,
    ADD CONSTRAINT chk_referrals_payout_status
        CHECK (payout_status IN ('none', 'requested', 'under_review', 'approved', 'processing', 'paid', 'failed', 'cancelled'));

ALTER TABLE public.profiles
    DROP CONSTRAINT IF EXISTS chk_profiles_referral_status,
    ADD CONSTRAINT chk_profiles_referral_status
        CHECK (referral_status IN ('none', 'registered', 'verified', 'qualified', 'rejected', 'fraud_flagged', 'cancelled'));

ALTER TABLE public.referral_rewards
    DROP CONSTRAINT IF EXISTS chk_referral_reward_amount,
    ADD CONSTRAINT chk_referral_reward_amount CHECK (amount >= 0),
    DROP CONSTRAINT IF EXISTS chk_referral_reward_status,
    ADD CONSTRAINT chk_referral_reward_status
        CHECK (status IN ('pending', 'approved', 'rejected', 'paid', 'cancelled', 'fraud_hold'));

ALTER TABLE public.referral_payouts
    DROP CONSTRAINT IF EXISTS chk_referral_payout_amount,
    ADD CONSTRAINT chk_referral_payout_amount CHECK (amount >= 0),
    DROP CONSTRAINT IF EXISTS chk_referral_payout_status,
    ADD CONSTRAINT chk_referral_payout_status
        CHECK (status IN ('requested', 'under_review', 'approved', 'processing', 'paid', 'failed', 'cancelled'));

CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_referral_code_unique
    ON public.profiles(referral_code) WHERE referral_code IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_referrals_referred_user ON public.referrals(referred_user_id);
CREATE UNIQUE INDEX IF NOT EXISTS uidx_referrals_referred_user_once
    ON public.referrals(referred_user_id) WHERE referred_user_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_referral_marketers_status ON public.referral_marketers(status);
CREATE INDEX IF NOT EXISTS idx_referral_marketers_campaign ON public.referral_marketers(default_campaign_id);
CREATE INDEX IF NOT EXISTS idx_referrals_referrer ON public.referrals(referrer_id);
CREATE INDEX IF NOT EXISTS idx_referrals_campaign ON public.referrals(campaign_id);
CREATE INDEX IF NOT EXISTS idx_referrals_status ON public.referrals(status);
CREATE UNIQUE INDEX IF NOT EXISTS uidx_referral_rewards_once_per_campaign
    ON public.referral_rewards(referral_id, campaign_id)
    WHERE referral_id IS NOT NULL AND campaign_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_referral_rewards_marketer ON public.referral_rewards(marketer_id);
CREATE INDEX IF NOT EXISTS idx_referral_rewards_status ON public.referral_rewards(status);
CREATE INDEX IF NOT EXISTS idx_referral_payouts_marketer ON public.referral_payouts(marketer_id);
CREATE INDEX IF NOT EXISTS idx_referral_payouts_status ON public.referral_payouts(status);
CREATE INDEX IF NOT EXISTS idx_referral_events_referral ON public.referral_events(referral_id);

CREATE OR REPLACE FUNCTION public.set_referral_admin_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;

DO $$
DECLARE
    v_table TEXT;
BEGIN
    FOREACH v_table IN ARRAY ARRAY[
        'referral_campaigns', 'referral_marketers', 'referral_rewards', 'referral_payouts'
    ] LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_%I_updated_at ON public.%I', v_table, v_table);
        EXECUTE format(
            'CREATE TRIGGER trg_%I_updated_at BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.set_referral_admin_updated_at()',
            v_table, v_table
        );
    END LOOP;
END;
$$;

ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referral_campaigns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referral_marketers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referral_rewards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referral_payouts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referral_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "referrals: own participant or admin read" ON public.referrals;
CREATE POLICY "referrals: own participant or admin read" ON public.referrals
    FOR SELECT TO authenticated
    USING (referrer_id = auth.uid() OR referred_user_id = auth.uid() OR private.is_admin());
DROP POLICY IF EXISTS "referrals: admin write" ON public.referrals;
CREATE POLICY "referrals: admin write" ON public.referrals
    FOR ALL TO authenticated USING (private.is_admin()) WITH CHECK (private.is_admin());

DROP POLICY IF EXISTS "referral_campaigns: admin read" ON public.referral_campaigns;
CREATE POLICY "referral_campaigns: admin read" ON public.referral_campaigns
    FOR SELECT TO authenticated USING (private.is_admin());
DROP POLICY IF EXISTS "referral_campaigns: active read" ON public.referral_campaigns;
CREATE POLICY "referral_campaigns: active read" ON public.referral_campaigns
    FOR SELECT TO authenticated USING (status = 'active');
DROP POLICY IF EXISTS "referral_campaigns: admin write" ON public.referral_campaigns;
CREATE POLICY "referral_campaigns: admin write" ON public.referral_campaigns
    FOR ALL TO authenticated USING (private.is_admin()) WITH CHECK (private.is_admin());

DROP POLICY IF EXISTS "referral_marketers: own or admin read" ON public.referral_marketers;
CREATE POLICY "referral_marketers: own or admin read" ON public.referral_marketers
    FOR SELECT TO authenticated USING (profile_id = auth.uid() OR private.is_admin());
DROP POLICY IF EXISTS "referral_marketers: admin write" ON public.referral_marketers;
CREATE POLICY "referral_marketers: admin write" ON public.referral_marketers
    FOR ALL TO authenticated USING (private.is_admin()) WITH CHECK (private.is_admin());

DROP POLICY IF EXISTS "referral_rewards: own or admin read" ON public.referral_rewards;
CREATE POLICY "referral_rewards: own or admin read" ON public.referral_rewards
    FOR SELECT TO authenticated USING (
        private.is_admin()
        OR EXISTS (
            SELECT 1 FROM public.referral_marketers rm
            WHERE rm.id = referral_rewards.marketer_id AND rm.profile_id = auth.uid()
        )
    );
DROP POLICY IF EXISTS "referral_rewards: admin write" ON public.referral_rewards;
CREATE POLICY "referral_rewards: admin write" ON public.referral_rewards
    FOR ALL TO authenticated USING (private.is_admin()) WITH CHECK (private.is_admin());

DROP POLICY IF EXISTS "referral_payouts: own or admin read" ON public.referral_payouts;
CREATE POLICY "referral_payouts: own or admin read" ON public.referral_payouts
    FOR SELECT TO authenticated USING (
        private.is_admin()
        OR EXISTS (
            SELECT 1 FROM public.referral_marketers rm
            WHERE rm.id = referral_payouts.marketer_id AND rm.profile_id = auth.uid()
        )
    );
DROP POLICY IF EXISTS "referral_payouts: admin write" ON public.referral_payouts;
CREATE POLICY "referral_payouts: admin write" ON public.referral_payouts
    FOR ALL TO authenticated USING (private.is_admin()) WITH CHECK (private.is_admin());

DROP POLICY IF EXISTS "referral_events: admin read" ON public.referral_events;
CREATE POLICY "referral_events: admin read" ON public.referral_events
    FOR SELECT TO authenticated USING (private.is_admin());
DROP POLICY IF EXISTS "referral_events: admin insert" ON public.referral_events;
CREATE POLICY "referral_events: admin insert" ON public.referral_events
    FOR INSERT TO authenticated WITH CHECK (private.is_admin());

GRANT SELECT, INSERT, UPDATE, DELETE ON
    public.referral_campaigns,
    public.referral_marketers,
    public.referral_rewards,
    public.referral_payouts,
    public.referral_events,
    public.referrals
TO authenticated, service_role;

CREATE OR REPLACE FUNCTION private.generate_referral_code(p_full_name TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_seed TEXT;
    v_code TEXT;
BEGIN
    v_seed := UPPER(REGEXP_REPLACE(
        COALESCE(NULLIF(SPLIT_PART(TRIM(p_full_name), ' ', 1), ''), 'USER'),
        '[^A-Z0-9]', '', 'g'
    ));
    v_seed := LEFT(COALESCE(NULLIF(v_seed, ''), 'USER'), 5);

    LOOP
        v_code := v_seed || UPPER(SUBSTRING(REPLACE(gen_random_uuid()::TEXT, '-', '') FROM 1 FOR 4));
        EXIT WHEN NOT EXISTS (
            SELECT 1 FROM public.referral_marketers WHERE UPPER(referral_code) = v_code
        ) AND NOT EXISTS (
            SELECT 1 FROM public.profiles WHERE UPPER(referral_code) = v_code
        );
    END LOOP;
    RETURN v_code;
END;
$$;

GRANT EXECUTE ON FUNCTION private.generate_referral_code(TEXT) TO service_role;
REVOKE ALL ON FUNCTION private.generate_referral_code(TEXT) FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO service_role;
