-- Unified One-Time Category Activation System
-- Enforces account-level category activation entitlement across Individual and
-- Company / Organisation registrations: one account, one category, one payment.
-- Also enforces that Step 3 verification must be approved before Step 4
-- category activation payment can be initiated.

create index if not exists idx_provider_category_activations_user_category
  on public.provider_category_activations (user_id, category_slug);

create index if not exists idx_category_activation_payments_user_category_status
  on public.category_activation_payments (user_id, category_slug, status);

-- 1. Account-level registration & pricing lookup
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
        when registration.activation_status = 'active' then 'activation_active'
        when exists (
          select 1 from public.provider_category_activations activation
          where activation.user_id = registration.user_id
            and activation.category_slug = registration.category_slug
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
        when registration.activation_status = 'active' or exists (
          select 1 from public.provider_category_activations activation
          where activation.user_id = registration.user_id
            and activation.category_slug = registration.category_slug
        ) then 'active'
        else registration.activation_status
      end,
      'verification_reason', registration.verification_reason,
      'submitted_at', registration.submitted_at,
      'updated_at', registration.updated_at,
      'tier', price.tier,
      'activation_price_minor_units', case
        when registration.status <> 'draft'
          and registration.activation_status not in ('active', 'suspended')
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
          )
          and price.enabled and price.activation_price_minor_units > 0
          then price.activation_price_minor_units
        else null
      end,
      'currency_code', case
        when registration.status <> 'draft'
          and registration.activation_status not in ('active', 'suspended')
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
          )
          and price.enabled and price.activation_price_minor_units > 0
          then price.currency_code
        else null
      end,
      'payment_status', payment.status,
      'payment_reference', payment.provider_tx_ref,
      'activation_active', registration.activation_status in ('active', 'suspended')
        or exists (
          select 1 from public.provider_category_activations activation
          where activation.user_id = registration.user_id
            and activation.category_slug = registration.category_slug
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

-- 2. Activate registration when verification is approved and account already
--    owns the category entitlement or has a confirmed payment for that category.
create or replace function private.activate_provider_category_registration_if_ready(
  p_registration_id uuid
) returns boolean
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_registration public.provider_category_registrations%rowtype;
  v_payment public.category_activation_payments%rowtype;
  v_existing_tier text;
  v_tier text;
begin
  select * into v_registration
  from public.provider_category_registrations
  where id = p_registration_id
  for update;
  if not found then
    raise exception 'Provider registration was not found.' using errcode = 'P0002';
  end if;

  if v_registration.activation_status in ('active', 'suspended') then
    return true;
  end if;
  if v_registration.verification_status <> 'approved' then
    return false;
  end if;

  -- Check existing account-level activation across ANY identity type.
  select activation.tier into v_existing_tier
  from public.provider_category_activations activation
  where activation.user_id = v_registration.user_id
    and activation.category_slug = v_registration.category_slug
  order by activation.activated_at asc nulls last
  limit 1;

  if v_existing_tier is not null then
    insert into public.provider_category_activations (
      user_id, category_slug, identity_type, tier, points_cost, activated_at
    ) values (
      v_registration.user_id, v_registration.category_slug,
      v_registration.identity_type, v_existing_tier, 0, now()
    )
    on conflict (user_id, category_slug, identity_type) do nothing;

    update public.provider_category_registrations
    set status = 'activation_active',
        activation_status = 'active',
        payment_confirmed_at = coalesce(payment_confirmed_at, now()),
        activation_active_at = coalesce(activation_active_at, now()),
        updated_at = now()
    where id = v_registration.id;
    return true;
  end if;

  select * into v_payment
  from public.category_activation_payments
  where user_id = v_registration.user_id
    and category_slug = v_registration.category_slug
    and status = 'successful'
  order by created_at desc
  limit 1;
  if not found then
    return false;
  end if;

  v_tier := v_payment.tier;

  insert into public.provider_category_activations (
    user_id, category_slug, identity_type, tier, points_cost, activated_at
  ) values (
    v_registration.user_id, v_registration.category_slug,
    v_registration.identity_type, v_tier, 0, now()
  )
  on conflict (user_id, category_slug, identity_type) do nothing;

  update public.provider_category_registrations
  set status = 'activation_active',
      activation_status = 'active',
      payment_confirmed_at = coalesce(payment_confirmed_at, v_payment.webhook_verified_at, now()),
      activation_active_at = coalesce(activation_active_at, now()),
      updated_at = now()
  where id = v_registration.id;
  return true;
end;
$$;
revoke all on function private.activate_provider_category_registration_if_ready(uuid)
  from public, anon, authenticated;

-- 3. Enforce account-level one-time payment & Step 3 approval gate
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

  -- Check account-level activation entitlement across ALL identities.
  if exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_user
      and activation.category_slug = p_category_slug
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

  -- Prevent duplicate payments across identities for the same account + category.
  select * into v_payment
  from public.category_activation_payments
  where user_id = v_user
    and category_slug = p_category_slug
    and status in ('pending', 'successful')
  order by created_at desc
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

-- 4. Account-level check in activate_provider_category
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
revoke all on function public.activate_provider_category(text, text) from public, anon;
grant execute on function public.activate_provider_category(text, text) to authenticated;

-- 5. Account-level check in activate_provider_capability
create or replace function public.activate_provider_capability(p_capability_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_capability public.provider_capabilities%rowtype;
  v_category text;
  v_capability_type text;
begin
  if v_user is null then
    raise exception 'Authentication is required to activate a provider service.'
      using errcode = '42501';
  end if;
  select * into v_capability
  from public.provider_capabilities
  where id = p_capability_id and user_id = v_user
  for update;
  if not found then
    raise exception 'Registered provider service was not found.' using errcode = 'P0002';
  end if;

  select selected.category_slug, selected.capability_type
  into v_category, v_capability_type
  from public.need_capabilities selected
  join public.need_categories category on category.slug = selected.category_slug
  where selected.slug = v_capability.capability_slug
    and selected.is_active and category.is_active;
  if v_category is null then
    raise exception 'This provider service is not available for activation.'
      using errcode = 'P0215';
  end if;

  if v_capability_type = 'service' and not exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_user
      and activation.category_slug = v_category
  ) then
    raise exception 'Complete the category registration and activation purchase first.'
      using errcode = 'P0215';
  end if;
  if v_capability.activation_status = 'suspended'
     or coalesce(v_capability.metadata->>'is_suspended', 'false') = 'true'
     or coalesce(v_capability.metadata->>'is_paused', 'false') = 'true'
     or exists (
       select 1 from public.provider_activation_restrictions restriction
       where restriction.category_slug = v_category and restriction.restricted
     ) then
    raise exception 'This provider service is suspended or restricted.'
      using errcode = 'P0215';
  end if;

  update public.provider_capabilities
  set is_active = true,
      activation_status = 'active',
      activated_at = coalesce(activated_at, now()),
      deactivated_at = null,
      updated_at = now()
  where id = v_capability.id;
  return jsonb_build_object(
    'status', 'activated',
    'capability_id', v_capability.id,
    'category_slug', v_category
  );
end;
$$;
revoke all on function public.activate_provider_capability(uuid) from public, anon;
grant execute on function public.activate_provider_capability(uuid) to authenticated;

-- 6. Account-level check in private.provider_activation_missing
create or replace function private.provider_activation_missing(p_capability_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_capability public.provider_capabilities%rowtype;
  v_category text;
  v_identity text;
  v_missing text[] := '{}';
begin
  select * into v_capability
  from public.provider_capabilities
  where id = p_capability_id;
  if not found then
    return jsonb_build_object('status', 'missing', 'missing', jsonb_build_array('capability'));
  end if;

  select selected.category_slug into v_category
  from public.need_capabilities selected
  where selected.slug = v_capability.capability_slug
    and selected.is_active;
  if v_category is null then
    return jsonb_build_object(
      'status', 'missing',
      'missing', jsonb_build_array('capability_unavailable')
    );
  end if;

  select coalesce(
    v_capability.identity_type,
    profile.provider_type,
    'individual'
  ) into v_identity
  from public.provider_category_profiles profile
  where profile.user_id = v_capability.user_id
    and profile.category_slug = v_category;
  v_identity := coalesce(v_identity, v_capability.identity_type, 'individual');

  if v_capability.activation_status = 'suspended'
     or coalesce(v_capability.metadata->>'is_suspended', 'false') = 'true'
     or coalesce(v_capability.metadata->>'is_paused', 'false') = 'true'
     or exists (
       select 1 from public.provider_activation_restrictions restriction
       where restriction.category_slug = v_category and restriction.restricted
     )
     or exists (
       select 1 from public.provider_category_registrations registration
       where registration.user_id = v_capability.user_id
         and registration.category_slug = v_category
         and registration.identity_type = v_identity
         and registration.activation_status = 'suspended'
     ) then
    v_missing := array_append(v_missing, 'suspended');
  end if;

  if exists (
    select 1 from public.need_capabilities selected
    where selected.slug = v_capability.capability_slug
      and selected.capability_type = 'service'
  ) and not exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_capability.user_id
      and activation.category_slug = v_category
  ) then
    v_missing := array_append(v_missing, 'category_activation_required');
  end if;

  return jsonb_build_object(
    'status', case when cardinality(v_missing) = 0 then 'ready' else 'ineligible' end,
    'missing', to_jsonb(v_missing)
  );
end;
$$;
revoke all on function private.provider_activation_missing(uuid)
  from public, anon, authenticated;
