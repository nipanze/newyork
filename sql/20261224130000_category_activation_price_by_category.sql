begin;

-- Keep tier pricing as a default, but allow a category to have its own
-- activation price in each country.
create table if not exists public.category_activation_prices_by_category (
  country_code text not null references public.countries(code) on delete cascade,
  category_slug text not null references public.need_categories(slug) on delete cascade,
  currency_code text not null,
  tier text not null check (tier in ('A', 'B', 'C')),
  activation_price_minor_units bigint not null default 0
    check (activation_price_minor_units >= 0),
  enabled boolean not null default false,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id),
  primary key (country_code, category_slug)
);

insert into public.category_activation_prices_by_category (
  country_code,
  category_slug,
  currency_code,
  tier,
  activation_price_minor_units,
  enabled
)
select
  country.code,
  category.slug,
  country.currency_code,
  case upper(trim(coalesce(category.verification_tier, 'B')))
    when 'A' then 'A'
    when 'B' then 'B'
    when 'C' then 'C'
    else 'B'
  end,
  coalesce(tier_price.activation_price_minor_units, 0),
  coalesce(tier_price.enabled, false)
from public.countries country
cross join public.need_categories category
left join public.category_activation_prices tier_price
  on tier_price.country_code = country.code
 and tier_price.tier = case upper(trim(coalesce(category.verification_tier, 'B')))
   when 'A' then 'A'
   when 'B' then 'B'
   when 'C' then 'C'
   else 'B'
 end
on conflict (country_code, category_slug) do nothing;

alter table public.category_activation_prices_by_category enable row level security;
drop policy if exists category_activation_prices_by_category_admin_read
  on public.category_activation_prices_by_category;
create policy category_activation_prices_by_category_admin_read
  on public.category_activation_prices_by_category
  for select to authenticated
  using (private.is_admin());

revoke all on public.category_activation_prices_by_category from anon, authenticated;
grant select on public.category_activation_prices_by_category to authenticated;

create or replace function public.admin_set_category_activation_category_price(
  p_admin_id uuid,
  p_category_slug text,
  p_country_code text,
  p_price_minor_units bigint,
  p_enabled boolean
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_country public.countries%rowtype;
  v_tier text;
begin
  if p_admin_id is distinct from auth.uid() or not private.is_admin() then
    raise exception 'Administrator access is required.'
      using errcode = '42501';
  end if;
  if p_price_minor_units < 0 then
    raise exception 'Activation price cannot be negative.'
      using errcode = '22023';
  end if;
  if p_enabled and p_price_minor_units <= 0 then
    raise exception 'An enabled category activation price must be greater than zero.'
      using errcode = '22023';
  end if;

  select * into v_country
  from public.countries
  where code = upper(p_country_code);
  if not found then
    raise exception 'Country not found.'
      using errcode = 'P0002';
  end if;

  select case upper(trim(coalesce(verification_tier, 'B')))
    when 'A' then 'A'
    when 'B' then 'B'
    when 'C' then 'C'
    else 'B'
  end
  into v_tier
  from public.need_categories
  where slug = p_category_slug;
  if not found then
    raise exception 'Category not found.'
      using errcode = 'P0002';
  end if;

  insert into public.category_activation_prices_by_category (
    country_code,
    category_slug,
    currency_code,
    tier,
    activation_price_minor_units,
    enabled,
    updated_at,
    updated_by
  ) values (
    v_country.code,
    p_category_slug,
    v_country.currency_code,
    v_tier,
    p_price_minor_units,
    p_enabled,
    now(),
    p_admin_id
  )
  on conflict (country_code, category_slug) do update
  set currency_code = excluded.currency_code,
      tier = excluded.tier,
      activation_price_minor_units = excluded.activation_price_minor_units,
      enabled = excluded.enabled,
      updated_at = now(),
      updated_by = excluded.updated_by;

  return jsonb_build_object(
    'country_code', v_country.code,
    'category_slug', p_category_slug,
    'currency_code', v_country.currency_code,
    'tier', v_tier,
    'activation_price_minor_units', p_price_minor_units,
    'enabled', p_enabled,
    'updated_at', now()
  );
end;
$$;
revoke all on function public.admin_set_category_activation_category_price(
  uuid, text, text, bigint, boolean
) from public, anon;
grant execute on function public.admin_set_category_activation_category_price(
  uuid, text, text, bigint, boolean
) to authenticated;

create or replace function public.activate_provider_category(
  p_category_slug text,
  p_identity_type text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_tier text;
  v_allowance integer;
  v_used integer;
  v_cost integer;
  v_activation_exists boolean;
  v_country text;
begin
  if v_user is null then
    raise exception 'Authentication is required.'
      using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company') then
    raise exception 'Invalid provider identity.'
      using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text || ':' || p_category_slug, 846201));

  select upper(coalesce(c.verification_tier, 'B'))
    into v_tier
  from public.need_categories c
  where c.slug = p_category_slug and c.is_active;
  if v_tier is null then
    raise exception 'This category is not available.'
      using errcode = 'P0215';
  end if;

  select exists (
    select 1
    from public.provider_category_activations pca
    where pca.user_id = v_user
      and pca.category_slug = p_category_slug
      and pca.identity_type = p_identity_type
  ) into v_activation_exists;
  if v_activation_exists then
    return jsonb_build_object(
      'status', 'already_activated',
      'charged', false,
      'category_slug', p_category_slug
    );
  end if;

  select coalesce((tier_costs ->> v_tier)::integer, 0)
    into v_cost
  from public.provider_activation_policy
  where singleton;

  v_allowance := case
    when p_identity_type = 'company'
      then (select company_allowance from public.provider_activation_policy where singleton)
    else (select individual_allowance from public.provider_activation_policy where singleton)
  end;

  v_used := private.provider_unlocked_points(v_user, p_identity_type);
  if v_used + v_cost > v_allowance then
    select country into v_country
    from public.profiles
    where id = v_user;

    return jsonb_build_object(
      'status', 'purchase_required',
      'charged', false,
      'category_slug', p_category_slug,
      'tier', v_tier,
      'activation_price_minor_units', (
        select activation_price_minor_units
        from public.category_activation_prices_by_category
        where category_slug = p_category_slug
          and country_code = coalesce(v_country, 'UG')
          and enabled
      )
    );
  end if;

  insert into public.provider_category_activations (
    user_id, category_slug, identity_type, tier, points_cost
  ) values (
    v_user, p_category_slug, p_identity_type, v_tier, v_cost
  )
  on conflict (user_id, category_slug, identity_type) do nothing;

  insert into public.activation_point_transactions (
    user_id, identity_type, category_slug, points,
    transaction_type, source
  ) values (
    v_user, p_identity_type, p_category_slug, v_cost,
    'spend', 'category_activation_points'
  );

  return jsonb_build_object(
    'status', 'activated',
    'charged', false,
    'category_slug', p_category_slug,
    'points_cost', v_cost
  );
end;
$$;
revoke all on function public.activate_provider_category(text, text) from public, anon;
grant execute on function public.activate_provider_category(text, text) to authenticated;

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
  v_price public.category_activation_prices_by_category%rowtype;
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

  perform pg_advisory_xact_lock(hashtextextended('payment-reference:' || p_tx_ref, 846201));

  if exists (
    select 1
    from public.provider_category_activations
    where user_id = v_user
      and category_slug = p_category_slug
      and identity_type = p_identity_type
  ) then
    return jsonb_build_object('status', 'already_activated', 'charged', false);
  end if;

  select * into v_payment
  from public.category_activation_payments
  where provider_tx_ref = p_tx_ref
  for update;
  if found then
    if v_payment.user_id <> v_user
       or v_payment.category_slug <> p_category_slug
       or v_payment.identity_type <> p_identity_type then
      raise exception 'This payment transaction reference is already associated with another payment.'
        using errcode = 'P0001';
    end if;
    if v_payment.status = 'successful' then
      return jsonb_build_object('status', 'already_confirmed', 'charged', true);
    end if;
    if v_payment.status in ('failed', 'cancelled', 'reversed') then
      raise exception 'This payment transaction has already been closed.'
        using errcode = 'P0001';
    end if;
    return jsonb_build_object(
      'status', 'pending',
      'provider_tx_ref', v_payment.provider_tx_ref,
      'amount_minor_units', v_payment.amount_minor_units,
      'currency_code', v_payment.currency_code,
      'tier', v_payment.tier
    );
  end if;

  if exists (
    select 1 from public.provider_plan_payments
    where provider_tx_ref = p_tx_ref
  ) or exists (
    select 1 from public.transactions
    where provider_tx_ref = p_tx_ref
  ) then
    raise exception 'This payment transaction reference is already in use.'
      using errcode = 'P0001';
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
  from public.category_activation_prices_by_category
  where category_slug = p_category_slug
    and country_code = coalesce(v_profile.country, 'UG')
    and enabled;
  if not found then
    raise exception 'Category activation purchase is disabled for this category in your market.'
      using errcode = 'P0215';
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
  );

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

commit;
