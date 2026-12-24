begin;

-- Preserve active Pro memberships separately before activating Provider Plans.
insert into public.pro_memberships (
  user_id, status, started_at, expires_at, benefits, payment_tx_ref
)
select distinct on (s.user_id)
  s.user_id,
  'active',
  s.started_at,
  s.expires_at,
  coalesce(
    (select pm.benefits
     from public.pro_membership_options pm
     where pm.country_code = (select p.country from public.profiles p where p.id = s.user_id)
     limit 1),
    '{"priority_visibility":true,"enhanced_tools":true,"additional_activation_points":true}'::jsonb
  ),
  s.payment_tx_ref
from public.subscriptions s
where s.plan = 'pro'
  and s.status = 'active'
  and (s.expires_at is null or s.expires_at > now())
order by s.user_id, s.created_at desc
on conflict (user_id) do update
set status = 'active',
    started_at = coalesce(public.pro_memberships.started_at, excluded.started_at),
    expires_at = case
      when public.pro_memberships.expires_at is null then excluded.expires_at
      when excluded.expires_at is null then public.pro_memberships.expires_at
      else greatest(public.pro_memberships.expires_at, excluded.expires_at)
    end,
    benefits = coalesce(excluded.benefits, public.pro_memberships.benefits),
    updated_at = now();

update public.subscriptions
set status = 'expired',
    updated_at = now()
where plan = 'pro'
  and status = 'active';

-- A Provider Plan grants provider offer entitlements only. Pro is a separate membership
-- and must never satisfy the offer-subscription allowance.
create or replace function private.active_provider_plan(p_user_id uuid)
returns text
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce((
    select s.plan::text
    from public.subscriptions s
    where s.user_id = p_user_id
      and s.status = 'active'
      and s.plan = 'provider'
      and s.expires_at is not null
      and s.expires_at > now()
    order by s.expires_at desc
    limit 1
  ), 'free');
$$;
revoke all on function private.active_provider_plan(uuid)
  from public, anon, authenticated;
grant execute on function private.active_provider_plan(uuid) to authenticated, anon;

create or replace function private.provider_plan_is_active(p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.subscriptions s
    where s.user_id = p_user_id
      and s.status = 'active'
      and s.plan = 'provider'
      and s.expires_at is not null
      and s.expires_at > now()
  );
$$;
revoke all on function private.provider_plan_is_active(uuid)
  from public, anon, authenticated;

-- Do not let payment records reuse an existing reference for another user or
-- another product configuration.
create or replace function public.create_provider_plan_payment(
  p_duration_type text,
  p_tx_ref text
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_option public.provider_plan_options%rowtype;
  v_payment public.provider_plan_payments%rowtype;
begin
  if v_user is null then
    raise exception 'Authentication is required.'
      using errcode = '42501';
  end if;
  if p_duration_type not in ('daily', 'weekly', 'monthly') then
    raise exception 'Invalid Provider Plan duration.'
      using errcode = '22023';
  end if;
  if coalesce(p_tx_ref, '') = '' then
    raise exception 'A payment transaction reference is required.'
      using errcode = '22023';
  end if;

  select * into v_profile
  from public.profiles
  where id = v_user;

  select * into v_option
  from public.provider_plan_options
  where country_code = coalesce(v_profile.country, 'UG')
    and duration_type = p_duration_type
    and enabled
  for update;
  if not found then
    raise exception 'This Provider Plan duration is not available.'
      using errcode = 'P0215';
  end if;
  if v_option.price_minor_units <= 0 then
    raise exception 'This Provider Plan duration has no valid configured price.'
      using errcode = 'P0215';
  end if;

  select * into v_payment
  from public.provider_plan_payments
  where provider_tx_ref = p_tx_ref
  for update;

  if found then
    if v_payment.user_id <> v_user
       or v_payment.duration_type <> p_duration_type
       or v_payment.amount_minor_units <> v_option.price_minor_units
       or v_payment.currency_code <> v_option.currency_code then
      raise exception 'This payment transaction reference is already associated with another payment.'
        using errcode = 'P0001';
    end if;
    if v_payment.status = 'successful' then
      return jsonb_build_object(
        'status', 'already_confirmed',
        'provider_tx_ref', v_payment.provider_tx_ref,
        'amount_minor_units', v_payment.amount_minor_units,
        'currency_code', v_payment.currency_code,
        'duration_type', v_payment.duration_type
      );
    end if;
    if v_payment.status in ('failed', 'cancelled', 'reversed') then
      raise exception 'This payment transaction has already been closed.'
        using errcode = 'P0001';
    end if;

    update public.provider_plan_payments
    set updated_at = now()
    where id = v_payment.id;

    return jsonb_build_object(
      'status', 'pending',
      'provider_tx_ref', v_payment.provider_tx_ref,
      'amount_minor_units', v_payment.amount_minor_units,
      'currency_code', v_payment.currency_code,
      'duration_type', v_payment.duration_type
    );
  end if;

  insert into public.provider_plan_payments (
    user_id, duration_type, amount_minor_units, currency_code, provider_tx_ref
  ) values (
    v_user, p_duration_type, v_option.price_minor_units,
    v_option.currency_code, p_tx_ref
  )
  returning * into v_payment;

  insert into public.transactions (
    user_id, type, amount, currency_code, country, provider,
    provider_tx_ref, status
  ) values (
    v_user, 'provider_plan', v_option.price_minor_units,
    v_option.currency_code, v_profile.country, 'flutterwave',
    p_tx_ref, 'pending'
  )
  on conflict (provider_tx_ref) do nothing;

  return jsonb_build_object(
    'status', 'pending',
    'provider_tx_ref', v_payment.provider_tx_ref,
    'amount_minor_units', v_payment.amount_minor_units,
    'currency_code', v_payment.currency_code,
    'duration_type', v_payment.duration_type
  );
end;
$$;
revoke all on function public.create_provider_plan_payment(text, text)
  from public, anon;
grant execute on function public.create_provider_plan_payment(text, text)
  to authenticated;

create or replace function public.create_category_activation_payment(
  p_category_slug text,
  p_identity_type text,
  p_tx_ref text
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_tier text;
  v_price public.category_activation_prices%rowtype;
  v_activation_exists boolean;
  v_payment public.category_activation_payments%rowtype;
begin
  if v_user is null then
    raise exception 'Authentication is required.'
      using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company') then
    raise exception 'Invalid provider identity.'
      using errcode = '22023';
  end if;
  if coalesce(p_tx_ref, '') = '' then
    raise exception 'A payment transaction reference is required.'
      using errcode = '22023';
  end if;

  select exists (
    select 1
    from public.provider_category_activations
    where user_id = v_user
      and category_slug = p_category_slug
      and identity_type = p_identity_type
  ) into v_activation_exists;
  if v_activation_exists then
    return jsonb_build_object(
      'status', 'already_activated',
      'charged', false
    );
  end if;

  select upper(coalesce(c.verification_tier, 'B'))
    into v_tier
  from public.need_categories c
  where c.slug = p_category_slug and c.is_active;
  if v_tier is null then
    raise exception 'This category is not available.'
      using errcode = 'P0215';
  end if;

  select * into v_profile
  from public.profiles
  where id = v_user;

  select * into v_price
  from public.category_activation_prices
  where tier = v_tier
    and country_code = coalesce(v_profile.country, 'UG')
    and enabled;
  if not found then
    raise exception 'Category activation purchase is disabled.'
      using errcode = 'P0215';
  end if;
  if v_price.activation_price_minor_units <= 0 then
    raise exception 'Category activation has no valid configured price.'
      using errcode = 'P0215';
  end if;

  select * into v_payment
  from public.category_activation_payments
  where provider_tx_ref = p_tx_ref
  for update;

  if found then
    if v_payment.user_id <> v_user
       or v_payment.category_slug <> p_category_slug
       or v_payment.identity_type <> p_identity_type
       or v_payment.amount_minor_units <> v_price.activation_price_minor_units
       or v_payment.currency_code <> v_price.currency_code
       or v_payment.tier <> v_tier then
      raise exception 'This payment transaction reference is already associated with another payment.'
        using errcode = 'P0001';
    end if;
    if v_payment.status = 'successful' then
      return jsonb_build_object(
        'status', 'already_confirmed',
        'charged', true,
        'category_slug', p_category_slug
      );
    end if;
    if v_payment.status in ('failed', 'cancelled', 'reversed') then
      raise exception 'This payment transaction has already been closed.'
        using errcode = 'P0001';
    end if;

    update public.category_activation_payments
    set updated_at = now()
    where id = v_payment.id;

    return jsonb_build_object(
      'status', 'pending',
      'provider_tx_ref', v_payment.provider_tx_ref,
      'amount_minor_units', v_payment.amount_minor_units,
      'currency_code', v_payment.currency_code,
      'tier', v_tier
    );
  end if;

  insert into public.category_activation_payments (
    user_id, category_slug, identity_type, tier,
    amount_minor_units, currency_code, provider_tx_ref
  ) values (
    v_user, p_category_slug, p_identity_type, v_tier,
    v_price.activation_price_minor_units, v_price.currency_code, p_tx_ref
  )
  returning * into v_payment;

  insert into public.transactions (
    user_id, type, amount, currency_code, country, provider,
    provider_tx_ref, status
  ) values (
    v_user, 'category_activation', v_price.activation_price_minor_units,
    v_price.currency_code, coalesce(v_profile.country, 'UG'),
    'flutterwave', p_tx_ref, 'pending'
  )
  on conflict (provider_tx_ref) do nothing;

  return jsonb_build_object(
    'status', 'pending',
    'provider_tx_ref', v_payment.provider_tx_ref,
    'amount_minor_units', v_payment.amount_minor_units,
    'currency_code', v_payment.currency_code,
    'tier', v_tier
  );
end;
$$;
revoke all on function public.create_category_activation_payment(text, text, text)
  from public, anon;
grant execute on function public.create_category_activation_payment(text, text, text)
  to authenticated;

create or replace function public.confirm_category_activation_payment(
  p_tx_ref text,
  p_provider_tx_id text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_payment public.category_activation_payments%rowtype;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'Only a verified payment callback may confirm activation.'
      using errcode = '42501';
  end if;
  if coalesce(p_tx_ref, '') = '' then
    raise exception 'A payment transaction reference is required.'
      using errcode = '22023';
  end if;

  select * into v_payment
  from public.category_activation_payments
  where provider_tx_ref = p_tx_ref
  for update;
  if not found then
    raise exception 'Payment record not found.'
      using errcode = 'P0002';
  end if;
  if v_payment.status = 'successful' then
    return jsonb_build_object(
      'status', 'already_confirmed',
      'category_slug', v_payment.category_slug
    );
  end if;
  if v_payment.status in ('failed', 'cancelled', 'reversed') then
    raise exception 'Cannot confirm a failed, cancelled, or reversed payment.'
      using errcode = 'P0001';
  end if;

  insert into public.provider_category_activations (
    user_id, category_slug, identity_type, tier, points_cost
  ) values (
    v_payment.user_id, v_payment.category_slug,
    v_payment.identity_type, v_payment.tier, 0
  )
  on conflict (user_id, category_slug, identity_type) do nothing;

  update public.category_activation_payments
  set status = 'successful',
      provider_tx_id = p_provider_tx_id,
      webhook_verified_at = now(),
      updated_at = now()
  where id = v_payment.id;

  update public.transactions
  set status = 'successful',
      provider_tx_id = p_provider_tx_id,
      webhook_verified_at = now(),
      updated_at = now()
  where provider_tx_ref = p_tx_ref;

  return jsonb_build_object(
    'status', 'confirmed',
    'category_slug', v_payment.category_slug
  );
end;
$$;
revoke all on function public.confirm_category_activation_payment(text, text)
  from public, anon, authenticated;
grant execute on function public.confirm_category_activation_payment(text, text)
  to service_role;

create or replace function public.confirm_provider_plan_payment(
  p_tx_ref text,
  p_provider_tx_id text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_payment public.provider_plan_payments%rowtype;
  v_subscription public.subscriptions%rowtype;
  v_free_or_legacy public.subscriptions%rowtype;
  v_days integer;
  v_start timestamptz := now();
  v_expires timestamptz;
  v_renewal boolean := false;
  v_history jsonb;
  v_event jsonb;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'Only a verified payment callback may confirm Provider Plan payment.'
      using errcode = '42501';
  end if;
  if coalesce(p_tx_ref, '') = '' then
    raise exception 'A payment transaction reference is required.'
      using errcode = '22023';
  end if;

  select * into v_payment
  from public.provider_plan_payments
  where provider_tx_ref = p_tx_ref
  for update;
  if not found then
    raise exception 'Payment record not found.'
      using errcode = 'P0002';
  end if;
  if v_payment.status = 'successful' then
    return jsonb_build_object(
      'status', 'already_confirmed',
      'duration_type', v_payment.duration_type
    );
  end if;
  if v_payment.status in ('failed', 'cancelled', 'reversed') then
    raise exception 'Cannot confirm a failed, cancelled, or reversed payment.'
      using errcode = 'P0001';
  end if;

  v_days := case v_payment.duration_type
    when 'daily' then 1
    when 'weekly' then 7
    when 'monthly' then 30
  end;

  select * into v_subscription
  from public.subscriptions
  where user_id = v_payment.user_id
    and status = 'active'
    and plan = 'provider'
  order by expires_at desc nulls last
  for update;

  if found then
    if v_subscription.expires_at is not null and v_subscription.expires_at > v_start then
      v_renewal := true;
      v_start := v_subscription.started_at;
      v_expires := v_subscription.expires_at + make_interval(days => v_days);
    else
      v_start := now();
      v_expires := v_start + make_interval(days => v_days);
    end if;
  else
    select * into v_free_or_legacy
    from public.subscriptions
    where user_id = v_payment.user_id
      and status = 'active'
    order by created_at desc
    limit 1
    for update;

    if found and v_free_or_legacy.plan = 'pro' then
      insert into public.pro_memberships (
        user_id, status, started_at, expires_at, payment_tx_ref
      ) values (
        v_free_or_legacy.user_id,
        'active',
        v_free_or_legacy.started_at,
        v_free_or_legacy.expires_at,
        v_free_or_legacy.payment_tx_ref
      )
      on conflict (user_id) do update
      set status = 'active',
          started_at = coalesce(public.pro_memberships.started_at, excluded.started_at),
          expires_at = case
            when public.pro_memberships.expires_at is null then excluded.expires_at
            when excluded.expires_at is null then public.pro_memberships.expires_at
            else greatest(public.pro_memberships.expires_at, excluded.expires_at)
          end,
          payment_tx_ref = coalesce(excluded.payment_tx_ref, public.pro_memberships.payment_tx_ref),
          updated_at = now();

      update public.subscriptions
      set status = 'expired',
          updated_at = now()
      where id = v_free_or_legacy.id;
    elsif found then
      v_subscription := v_free_or_legacy;
    end if;

    v_start := now();
    v_expires := v_start + make_interval(days => v_days);
  end if;

  v_event := jsonb_build_object(
    'event', case when v_renewal then 'renewal' else 'purchase' end,
    'duration_type', v_payment.duration_type,
    'payment_tx_ref', p_tx_ref,
    'payment_tx_id', p_provider_tx_id,
    'started_at', v_start,
    'expires_at', v_expires,
    'recorded_at', now()
  );

  if v_subscription.id is not null then
    v_history := coalesce(v_subscription.renewal_history, '[]'::jsonb);
    update public.subscriptions
    set plan = 'provider',
        status = 'active',
        duration_type = v_payment.duration_type,
        started_at = v_start,
        expires_at = v_expires,
        amount_minor_units = v_payment.amount_minor_units,
        payment_tx_ref = p_tx_ref,
        renewal_history = v_history || v_event,
        updated_at = now()
    where id = v_subscription.id
    returning * into v_subscription;
  else
    insert into public.subscriptions (
      user_id, plan, status, duration_type, started_at, expires_at,
      amount_minor_units, payment_tx_ref, renewal_history
    ) values (
      v_payment.user_id, 'provider', 'active', v_payment.duration_type,
      v_start, v_expires, v_payment.amount_minor_units, p_tx_ref,
      jsonb_build_array(v_event)
    )
    returning * into v_subscription;
  end if;

  update public.provider_plan_payments
  set status = 'successful',
      provider_tx_id = p_provider_tx_id,
      subscription_id = v_subscription.id,
      webhook_verified_at = now(),
      updated_at = now()
  where id = v_payment.id;

  update public.transactions
  set status = 'successful',
      provider_tx_id = p_provider_tx_id,
      related_subscription_id = v_subscription.id,
      webhook_verified_at = now(),
      updated_at = now()
  where provider_tx_ref = p_tx_ref;

  return jsonb_build_object(
    'status', 'confirmed',
    'started_at', v_start,
    'expires_at', v_expires,
    'duration_type', v_payment.duration_type
  );
end;
$$;
revoke all on function public.confirm_provider_plan_payment(text, text)
  from public, anon, authenticated;
grant execute on function public.confirm_provider_plan_payment(text, text)
  to service_role;

-- Admins can manage the configuration through RPCs.
create or replace function public.admin_set_category_activation_price(
  p_country_code text,
  p_tier text,
  p_price_minor_units bigint,
  p_enabled boolean
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.'
      using errcode = '42501';
  end if;
  if p_tier not in ('A', 'B', 'C') then
    raise exception 'Invalid activation tier.'
      using errcode = '22023';
  end if;
  if p_price_minor_units < 0 then
    raise exception 'Activation price cannot be negative.'
      using errcode = '22023';
  end if;
  if p_enabled and p_price_minor_units <= 0 then
    raise exception 'Enabled activation prices must be greater than zero.'
      using errcode = '22023';
  end if;

  insert into public.category_activation_prices (
    country_code, currency_code, tier,
    activation_price_minor_units, enabled, updated_at, updated_by
  )
  select
    c.code, c.currency_code, p_tier,
    p_price_minor_units, p_enabled, now(), auth.uid()
  from public.countries c
  where c.code = p_country_code
  on conflict (country_code, tier) do update
  set activation_price_minor_units = excluded.activation_price_minor_units,
      enabled = excluded.enabled,
      currency_code = excluded.currency_code,
      updated_at = now(),
      updated_by = auth.uid();

  if not found then
    raise exception 'Country not found.'
      using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'country_code', p_country_code,
    'tier', p_tier,
    'activation_price_minor_units', p_price_minor_units,
    'enabled', p_enabled
  );
end;
$$;
revoke all on function public.admin_set_category_activation_price(text, text, bigint, boolean)
  from public, anon;
grant execute on function public.admin_set_category_activation_price(text, text, bigint, boolean)
  to authenticated;

create or replace function public.admin_set_provider_plan_option(
  p_country_code text,
  p_duration_type text,
  p_price_minor_units bigint,
  p_enabled boolean
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_days integer;
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.'
      using errcode = '42501';
  end if;
  v_days := case p_duration_type
    when 'daily' then 1
    when 'weekly' then 7
    when 'monthly' then 30
  end;
  if v_days is null then
    raise exception 'Invalid Provider Plan duration.'
      using errcode = '22023';
  end if;
  if p_price_minor_units < 0 then
    raise exception 'Provider Plan price cannot be negative.'
      using errcode = '22023';
  end if;
  if p_enabled and p_price_minor_units <= 0 then
    raise exception 'Enabled Provider Plan options must have a positive price.'
      using errcode = '22023';
  end if;

  insert into public.provider_plan_options (
    country_code, currency_code, duration_type, duration_days,
    price_minor_units, enabled, updated_at, updated_by
  )
  select c.code, c.currency_code, p_duration_type, v_days,
         p_price_minor_units, p_enabled, now(), auth.uid()
  from public.countries c
  where c.code = p_country_code
  on conflict (country_code, duration_type) do update
  set duration_days = excluded.duration_days,
      price_minor_units = excluded.price_minor_units,
      enabled = excluded.enabled,
      currency_code = excluded.currency_code,
      updated_at = now(),
      updated_by = auth.uid();

  if not found then
    raise exception 'Country not found.'
      using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'country_code', p_country_code,
    'duration_type', p_duration_type,
    'duration_days', v_days,
    'price_minor_units', p_price_minor_units,
    'enabled', p_enabled
  );
end;
$$;
revoke all on function public.admin_set_provider_plan_option(text, text, bigint, boolean)
  from public, anon;
grant execute on function public.admin_set_provider_plan_option(text, text, bigint, boolean)
  to authenticated;

create or replace function public.admin_set_pro_membership_option(
  p_country_code text,
  p_price_minor_units bigint,
  p_enabled boolean,
  p_benefits jsonb
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.'
      using errcode = '42501';
  end if;
  if p_price_minor_units < 0 then
    raise exception 'Pro membership price cannot be negative.'
      using errcode = '22023';
  end if;
  if p_enabled and p_price_minor_units <= 0 then
    raise exception 'Enabled Pro membership options must have a positive price.'
      using errcode = '22023';
  end if;

  insert into public.pro_membership_options (
    country_code, currency_code, duration_months,
    price_minor_units, enabled, benefits, updated_at, updated_by
  )
  select c.code, c.currency_code, 1,
         p_price_minor_units, p_enabled,
         coalesce(p_benefits, '{}'::jsonb), now(), auth.uid()
  from public.countries c
  where c.code = p_country_code
  on conflict (country_code) do update
  set price_minor_units = excluded.price_minor_units,
      enabled = excluded.enabled,
      benefits = excluded.benefits,
      currency_code = excluded.currency_code,
      updated_at = now(),
      updated_by = auth.uid();

  if not found then
    raise exception 'Country not found.'
      using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'country_code', p_country_code,
    'price_minor_units', p_price_minor_units,
    'enabled', p_enabled,
    'benefits', coalesce(p_benefits, '{}'::jsonb)
  );
end;
$$;
revoke all on function public.admin_set_pro_membership_option(text, bigint, boolean, jsonb)
  from public, anon;
grant execute on function public.admin_set_pro_membership_option(text, bigint, boolean, jsonb)
  to authenticated;

create or replace function public.mark_category_activation_payment_closed(
  p_tx_ref text,
  p_status text,
  p_provider_tx_id text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_payment public.category_activation_payments%rowtype;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'Only a verified payment callback may update payment status.'
      using errcode = '42501';
  end if;
  if p_status not in ('failed', 'cancelled', 'reversed') then
    raise exception 'Only failed, cancelled, or reversed statuses may be recorded here.'
      using errcode = '22023';
  end if;

  select * into v_payment
  from public.category_activation_payments
  where provider_tx_ref = p_tx_ref
  for update;
  if not found then
    raise exception 'Payment record not found.'
      using errcode = 'P0002';
  end if;
  if v_payment.status = 'successful' then
    raise exception 'A successful category activation payment cannot be closed.'
      using errcode = 'P0001';
  end if;

  update public.category_activation_payments
  set status = p_status,
      provider_tx_id = coalesce(p_provider_tx_id, provider_tx_id),
      updated_at = now()
  where id = v_payment.id;

  update public.transactions
  set status = case when p_status = 'cancelled' then 'failed' else p_status end,
      provider_tx_id = coalesce(p_provider_tx_id, provider_tx_id),
      updated_at = now()
  where provider_tx_ref = p_tx_ref;

  return jsonb_build_object(
    'status', p_status,
    'provider_tx_ref', p_tx_ref
  );
end;
$$;
revoke all on function public.mark_category_activation_payment_closed(text, text, text)
  from public, anon, authenticated;
grant execute on function public.mark_category_activation_payment_closed(text, text, text)
  to service_role;

create or replace function public.mark_provider_plan_payment_closed(
  p_tx_ref text,
  p_status text,
  p_provider_tx_id text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_payment public.provider_plan_payments%rowtype;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'Only a verified payment callback may update payment status.'
      using errcode = '42501';
  end if;
  if p_status not in ('failed', 'cancelled', 'reversed') then
    raise exception 'Only failed, cancelled, or reversed statuses may be recorded here.'
      using errcode = '22023';
  end if;

  select * into v_payment
  from public.provider_plan_payments
  where provider_tx_ref = p_tx_ref
  for update;
  if not found then
    raise exception 'Payment record not found.'
      using errcode = 'P0002';
  end if;
  if v_payment.status = 'successful' then
    raise exception 'A successful Provider Plan payment cannot be closed.'
      using errcode = 'P0001';
  end if;

  update public.provider_plan_payments
  set status = p_status,
      provider_tx_id = coalesce(p_provider_tx_id, provider_tx_id),
      updated_at = now()
  where id = v_payment.id;

  update public.transactions
  set status = case when p_status = 'cancelled' then 'failed' else p_status end,
      provider_tx_id = coalesce(p_provider_tx_id, provider_tx_id),
      updated_at = now()
  where provider_tx_ref = p_tx_ref;

  return jsonb_build_object(
    'status', p_status,
    'provider_tx_ref', p_tx_ref
  );
end;
$$;
revoke all on function public.mark_provider_plan_payment_closed(text, text, text)
  from public, anon, authenticated;
grant execute on function public.mark_provider_plan_payment_closed(text, text, text)
  to service_role;

commit;
