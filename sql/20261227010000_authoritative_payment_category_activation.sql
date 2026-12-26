-- ============================================================================
-- Nipanze – Authoritative Payment-Based Category Activation Entitlements
-- ============================================================================
-- Fixes RPCs that previously treated the mere existence of a row in
-- public.provider_category_activations (even with activation_status = 'inactive'
-- after a reset) as an active entitlement.
--
-- Single rule:
--   A category is ACTIVE if and only if public.provider_category_activations
--   has a row with activation_status = 'active'.
--   Verification status, historical activations, capability timestamps, and
--   pre-reset payments never grant activation.
-- ============================================================================

begin;

-- 1. Return only ACTIVE entitlements from get_provider_category_activations()
create or replace function public.get_provider_category_activations()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', activation.id,
      'category_slug', activation.category_slug,
      'identity_type', activation.identity_type,
      'activated_at', activation.activated_at
    ) order by activation.activated_at, activation.category_slug
  ), '[]'::jsonb)
  from public.provider_category_activations activation
  where activation.user_id = auth.uid()
    and activation.activation_status = 'active';
$$;
revoke all on function public.get_provider_category_activations()
  from public, anon;
grant execute on function public.get_provider_category_activations()
  to authenticated;

-- 2. Only report activation_active = true when an ACTIVE ledger row exists
create or replace function public.get_my_provider_category_registrations()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', registration.id,
      'category_slug', registration.category_slug,
      'identity_type', registration.identity_type,
      'service_slugs', to_jsonb(registration.service_slugs),
      'registration_reference', registration.registration_reference,
      'status', case
        when registration.activation_status = 'suspended' then 'activation_suspended'
        when exists (
          select 1 from public.provider_category_activations activation
          where activation.user_id = registration.user_id
            and activation.category_slug = registration.category_slug
            and activation.activation_status = 'active'
        ) then 'activation_active'
        when registration.verification_status = 'rejected' then 'verification_rejected'
        when registration.verification_status = 'changes_required'
          then 'verification_changes_required'
        when registration.activation_status = 'payment_pending' then 'payment_pending'
        when registration.activation_status = 'payment_confirmed' then 'payment_confirmed'
        when registration.verification_status = 'approved' then 'verification_approved'
        when registration.verification_status = 'pending' then 'verification_pending'
        else registration.status
      end,
      'verification_status', registration.verification_status,
      'activation_status', case
        when registration.activation_status = 'suspended' then 'suspended'
        when exists (
          select 1 from public.provider_category_activations activation
          where activation.user_id = registration.user_id
            and activation.category_slug = registration.category_slug
            and activation.activation_status = 'active'
        ) then 'active'
        else registration.activation_status
      end,
      'verification_reason', registration.verification_reason,
      'submitted_at', registration.submitted_at,
      'updated_at', registration.updated_at,
      'tier', price.tier,
      'activation_price_minor_units', case
        when registration.status <> 'draft'
          and registration.activation_status <> 'suspended'
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
              and activation.activation_status = 'active'
          )
          and price.enabled and price.activation_price_minor_units > 0
          then price.activation_price_minor_units
        else null
      end,
      'currency_code', case
        when registration.status <> 'draft'
          and registration.activation_status <> 'suspended'
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
              and activation.activation_status = 'active'
          )
          and price.enabled and price.activation_price_minor_units > 0
          then price.currency_code
        else null
      end,
      'payment_status', payment.status,
      'payment_reference', payment.provider_tx_ref,
      'activation_active', registration.activation_status <> 'suspended'
        and exists (
          select 1 from public.provider_category_activations activation
          where activation.user_id = registration.user_id
            and activation.category_slug = registration.category_slug
            and activation.activation_status = 'active'
        )
    ) order by registration.submitted_at desc nulls last, registration.created_at desc
  ), '[]'::jsonb)
  from public.provider_category_registrations registration
  left join public.profiles profile on profile.id = registration.user_id
  left join public.category_activation_prices_by_category price
    on price.category_slug = registration.category_slug
   and price.country_code = coalesce(profile.country, 'UG')
  left join lateral (
    select activation_payment.status, activation_payment.provider_tx_ref
    from public.category_activation_payments activation_payment
    where activation_payment.user_id = registration.user_id
      and activation_payment.category_slug = registration.category_slug
      and (
        not exists (
          select 1 from public.provider_category_activations reset_row
          where reset_row.user_id = registration.user_id
            and reset_row.category_slug = registration.category_slug
            and reset_row.reset_at is not null
        )
        or coalesce(
          activation_payment.webhook_verified_at,
          activation_payment.updated_at,
          activation_payment.created_at
        ) > (
          select max(reset_row.reset_at)
          from public.provider_category_activations reset_row
          where reset_row.user_id = registration.user_id
            and reset_row.category_slug = registration.category_slug
        )
      )
    order by activation_payment.created_at desc
    limit 1
  ) payment on true
  where registration.user_id = auth.uid()
    and registration.status <> 'draft';
$$;
revoke all on function public.get_my_provider_category_registrations()
  from public, anon;
grant execute on function public.get_my_provider_category_registrations()
  to authenticated;

-- 3. Only treat an ACTIVE ledger row as already_activated, and ignore
--    pre-reset successful payments when starting a new payment.
create or replace function public.create_category_activation_payment(
  p_category_slug text,
  p_identity_type text,
  p_tx_ref text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_registration public.provider_category_registrations%rowtype;
  v_price public.category_activation_prices_by_category%rowtype;
  v_payment public.category_activation_payments%rowtype;
  v_existing_reset_at timestamptz;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company')
     or coalesce(p_tx_ref, '') = '' then
    raise exception 'A valid provider identity and payment reference are required.'
      using errcode = '22023';
  end if;

  -- Lock at account + category scope so Individual and Company cannot double-pay.
  perform pg_advisory_xact_lock(hashtextextended(
    v_user::text || ':' || p_category_slug, 846201
  ));

  select * into v_registration
  from public.provider_category_registrations
  where user_id = v_user
    and category_slug = p_category_slug
    and identity_type = p_identity_type
  for update;

  -- Check account-level ACTIVE activation entitlement across ALL identities.
  if exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_user
      and activation.category_slug = p_category_slug
      and activation.activation_status = 'active'
  ) then
    if found and v_registration.verification_status = 'approved'
       and v_registration.activation_status not in ('active', 'suspended') then
      perform private.activate_provider_category_registration_if_ready(v_registration.id);
    end if;
    return jsonb_build_object(
      'status', 'already_activated', 'charged', false,
      'category_slug', p_category_slug
    );
  end if;

  if v_registration.id is null or v_registration.status = 'draft'
     or v_registration.verification_status <> 'approved' then
    raise exception 'Your verification must be approved before paying to activate this category.'
      using errcode = 'P0215';
  end if;

  -- Universal pricing rule: determined solely by category + country.
  select * into v_profile from public.profiles where id = v_user;
  select * into v_price
  from public.category_activation_prices_by_category
  where category_slug = p_category_slug
    and country_code = coalesce(v_profile.country, 'UG')
    and enabled
    and activation_price_minor_units > 0;
  if not found then
    raise exception 'Category activation pricing is not configured for your market.'
      using errcode = 'P0215';
  end if;

  -- Ignore pre-reset payments so reset categories require a fresh payment.
  select max(activation.reset_at) into v_existing_reset_at
  from public.provider_category_activations activation
  where activation.user_id = v_user
    and activation.category_slug = p_category_slug;

  select * into v_payment
  from public.category_activation_payments payment
  where payment.user_id = v_user
    and payment.category_slug = p_category_slug
    and payment.status in ('pending', 'successful')
    and (
      v_existing_reset_at is null
      or coalesce(payment.webhook_verified_at, payment.updated_at, payment.created_at)
         > v_existing_reset_at
    )
  order by payment.created_at desc
  limit 1
  for update;
  if found then
    if v_payment.status = 'successful' then
      perform private.activate_provider_category_registration_if_ready(v_registration.id);
      return jsonb_build_object(
        'status', 'payment_confirmed',
        'charged', false,
        'provider_tx_ref', v_payment.provider_tx_ref,
        'amount_minor_units', v_payment.amount_minor_units,
        'currency_code', v_payment.currency_code
      );
    end if;
    update public.provider_category_registrations
    set status = 'payment_pending',
        activation_status = 'payment_pending',
        updated_at = now()
    where id = v_registration.id
      and activation_status not in ('active', 'suspended');
    return jsonb_build_object(
      'status', 'pending',
      'provider_tx_ref', v_payment.provider_tx_ref,
      'amount_minor_units', v_payment.amount_minor_units,
      'currency_code', v_payment.currency_code
    );
  end if;

  perform pg_advisory_xact_lock(hashtextextended('payment-reference:' || p_tx_ref, 846201));
  if exists (
    select 1 from public.category_activation_payments
    where provider_tx_ref = p_tx_ref
  ) or exists (
    select 1 from public.provider_plan_payments
    where provider_tx_ref = p_tx_ref
  ) or exists (
    select 1 from public.transactions
    where provider_tx_ref = p_tx_ref
  ) then
    raise exception 'This payment reference is already in use.' using errcode = 'P0001';
  end if;

  insert into public.category_activation_payments (
    user_id, category_slug, identity_type, tier, amount_minor_units,
    currency_code, provider_tx_ref, registration_id
  ) values (
    v_user, p_category_slug, p_identity_type, v_price.tier,
    v_price.activation_price_minor_units, v_price.currency_code,
    p_tx_ref, v_registration.id
  ) returning * into v_payment;

  insert into public.transactions (
    user_id, type, amount, currency_code, country, provider, provider_tx_ref, status
  ) values (
    v_user, 'category_activation', v_price.activation_price_minor_units,
    v_price.currency_code, coalesce(v_profile.country, 'UG'),
    'flutterwave', p_tx_ref, 'pending'
  );
  update public.provider_category_registrations
  set status = 'payment_pending',
      activation_status = 'payment_pending',
      updated_at = now()
  where id = v_registration.id;

  return jsonb_build_object(
    'status', 'pending',
    'provider_tx_ref', v_payment.provider_tx_ref,
    'amount_minor_units', v_payment.amount_minor_units,
    'currency_code', v_payment.currency_code
  );
end;
$$;
revoke all on function public.create_category_activation_payment(text, text, text)
  from public, anon;
grant execute on function public.create_category_activation_payment(text, text, text)
  to authenticated;

-- 4. Require activation_status = 'active' in activate_provider_category()
create or replace function public.activate_provider_category(
  p_category_slug text,
  p_identity_type text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company') then
    raise exception 'Invalid provider identity.' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = auth.uid()
      and activation.category_slug = p_category_slug
      and activation.activation_status = 'active'
  ) then
    return jsonb_build_object(
      'status', 'already_activated', 'charged', false,
      'category_slug', p_category_slug
    );
  end if;
  raise exception 'Category activation requires a confirmed purchase and verification approval.'
    using errcode = 'P0215';
end;
$$;
revoke all on function public.activate_provider_category(text, text)
  from public, anon;
grant execute on function public.activate_provider_category(text, text)
  to authenticated;

commit;
