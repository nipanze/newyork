begin;

-- Provider monetisation restructuring:
-- 1. Category activation is permanent and independent of subscriptions.
-- 2. Provider Plan is one entitlement with daily/weekly/monthly durations.
-- 3. Pro membership remains independent.
-- 4. Existing payment and subscription records are preserved.

alter table public.transactions
  drop constraint if exists chk_tx_type;

alter table public.transactions
  add constraint chk_tx_type
  check (type in (
    'subscription',
    'contact_unlock',
    'category_activation',
    'provider_plan',
    'pro_membership'
  ));

alter table public.subscriptions
  add column if not exists duration_type text,
  add column if not exists renewal_history jsonb not null default '[]'::jsonb,
  add column if not exists payment_tx_ref text;

alter table public.subscriptions
  drop constraint if exists subscriptions_duration_type_check;

alter table public.subscriptions
  add constraint subscriptions_duration_type_check
  check (duration_type is null or duration_type in ('daily', 'weekly', 'monthly'));

create table if not exists public.category_activation_prices (
  country_code text not null references public.countries(code) on delete cascade,
  currency_code text not null,
  tier text not null check (tier in ('A', 'B', 'C')),
  activation_price_minor_units bigint not null default 0 check (activation_price_minor_units >= 0),
  enabled boolean not null default false,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

-- Upgrade the earlier tier-only pricing table in place if it already exists.
alter table public.category_activation_prices
  add column if not exists country_code text,
  add column if not exists currency_code text,
  add column if not exists activation_price_minor_units bigint not null default 0,
  add column if not exists enabled boolean not null default false,
  add column if not exists updated_at timestamptz not null default now(),
  add column if not exists updated_by uuid references auth.users(id);

do $$
declare
  v_constraint record;
begin
  -- The old table may have used tier as its primary key. Country-specific rows
  -- need a composite unique key instead.
  for v_constraint in
    select conname
    from pg_constraint
    where conrelid = 'public.category_activation_prices'::regclass
      and contype in ('p', 'u')
      and pg_get_constraintdef(oid) in ('PRIMARY KEY (tier)', 'UNIQUE (tier)')
  loop
    execute format(
      'alter table public.category_activation_prices drop constraint %I',
      v_constraint.conname
    );
  end loop;

  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'category_activation_prices'
      and column_name = 'price_minor_units'
  ) then
    execute $copy$
      update public.category_activation_prices
      set activation_price_minor_units = price_minor_units
      where activation_price_minor_units = 0
        and price_minor_units is not null
    $copy$;
  elsif exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'category_activation_prices'
      and column_name = 'price_amount'
  ) then
    execute $copy$
      update public.category_activation_prices
      set activation_price_minor_units = price_amount::bigint
      where activation_price_minor_units = 0
        and price_amount is not null
    $copy$;
  end if;

  update public.category_activation_prices p
  set country_code = coalesce(p.country_code, 'UG'),
      currency_code = coalesce(
        p.currency_code,
        (select c.currency_code from public.countries c where c.code = coalesce(p.country_code, 'UG')),
        'UGX'
      );
end;
$$;

alter table public.category_activation_prices
  alter column country_code set not null,
  alter column currency_code set not null;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.category_activation_prices'::regclass
      and conname = 'category_activation_prices_country_code_fkey'
  ) then
    alter table public.category_activation_prices
      add constraint category_activation_prices_country_code_fkey
      foreign key (country_code) references public.countries(code) on delete cascade;
  end if;

  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.category_activation_prices'::regclass
      and conname = 'category_activation_prices_activation_price_nonnegative'
  ) then
    alter table public.category_activation_prices
      add constraint category_activation_prices_activation_price_nonnegative
      check (activation_price_minor_units >= 0);
  end if;
end;
$$;

create unique index if not exists uidx_category_activation_prices_country_tier
  on public.category_activation_prices(country_code, tier);

insert into public.category_activation_prices (
  country_code, currency_code, tier, activation_price_minor_units, enabled
)
select code, currency_code, tier, 0, false
from public.countries
cross join (values ('A'), ('B'), ('C')) as tiers(tier)
on conflict (country_code, tier) do nothing;

create table if not exists public.category_activation_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category_slug text not null references public.need_categories(slug) on delete cascade,
  identity_type text not null check (identity_type in ('individual', 'company')),
  tier text not null check (tier in ('A', 'B', 'C')),
  amount_minor_units bigint not null check (amount_minor_units >= 0),
  currency_code text not null,
  provider_tx_ref text not null unique,
  provider_tx_id text,
  status text not null default 'pending'
    check (status in ('pending', 'successful', 'failed', 'cancelled', 'reversed')),
  webhook_verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_category_activation_payments_user
  on public.category_activation_payments(user_id, created_at desc);

create table if not exists public.activation_point_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  identity_type text not null check (identity_type in ('individual', 'company')),
  category_slug text references public.need_categories(slug) on delete set null,
  points integer not null,
  transaction_type text not null
    check (transaction_type in ('grant', 'spend', 'restore', 'adjustment')),
  source text not null,
  reference_id uuid,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id)
);

create index if not exists idx_activation_point_transactions_user
  on public.activation_point_transactions(user_id, identity_type, created_at desc);

create table if not exists public.provider_plan_options (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries(code) on delete cascade,
  currency_code text not null,
  duration_type text not null check (duration_type in ('daily', 'weekly', 'monthly')),
  duration_days integer not null check (duration_days in (1, 7, 30)),
  price_minor_units bigint not null check (price_minor_units >= 0),
  enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id),
  unique(country_code, duration_type)
);

create table if not exists public.provider_plan_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subscription_id uuid references public.subscriptions(id),
  duration_type text not null check (duration_type in ('daily', 'weekly', 'monthly')),
  amount_minor_units bigint not null check (amount_minor_units >= 0),
  currency_code text not null,
  provider_tx_ref text not null unique,
  provider_tx_id text,
  status text not null default 'pending'
    check (status in ('pending', 'successful', 'failed', 'cancelled', 'reversed')),
  webhook_verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_provider_plan_payments_user
  on public.provider_plan_payments(user_id, created_at desc);

create table if not exists public.pro_membership_options (
  country_code text not null references public.countries(code) on delete cascade,
  currency_code text not null,
  duration_months integer not null default 1 check (duration_months = 1),
  price_minor_units bigint not null default 0 check (price_minor_units >= 0),
  enabled boolean not null default false,
  benefits jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id),
  unique(country_code)
);

create table if not exists public.pro_memberships (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'inactive'
    check (status in ('active', 'inactive', 'expired', 'cancelled')),
  started_at timestamptz,
  expires_at timestamptz,
  benefits jsonb not null default '{}'::jsonb,
  payment_tx_ref text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(user_id)
);

-- Preserve existing Pro subscribers as a separate membership entitlement.
insert into public.pro_memberships (
  user_id, status, started_at, expires_at, payment_tx_ref
)
select distinct on (s.user_id)
  s.user_id,
  case
    when s.status = 'active' and (s.expires_at is null or s.expires_at > now())
      then 'active'
    else 'expired'
  end,
  s.started_at,
  s.expires_at,
  s.payment_tx_ref
from public.subscriptions s
where s.plan = 'pro'
order by s.user_id, s.created_at desc
on conflict (user_id) do nothing;

alter table public.category_activation_prices enable row level security;
alter table public.category_activation_payments enable row level security;
alter table public.activation_point_transactions enable row level security;
alter table public.provider_plan_options enable row level security;
alter table public.provider_plan_payments enable row level security;
alter table public.pro_membership_options enable row level security;
alter table public.pro_memberships enable row level security;

drop policy if exists category_activation_prices_read on public.category_activation_prices;
create policy category_activation_prices_read
  on public.category_activation_prices for select to authenticated, anon
  using (enabled);

drop policy if exists category_activation_payments_owner on public.category_activation_payments;
create policy category_activation_payments_owner
  on public.category_activation_payments for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

drop policy if exists activation_point_transactions_owner on public.activation_point_transactions;
create policy activation_point_transactions_owner
  on public.activation_point_transactions for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

drop policy if exists provider_plan_options_read on public.provider_plan_options;
create policy provider_plan_options_read
  on public.provider_plan_options for select to authenticated, anon
  using (enabled);

drop policy if exists provider_plan_payments_owner on public.provider_plan_payments;
create policy provider_plan_payments_owner
  on public.provider_plan_payments for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

drop policy if exists pro_membership_options_read on public.pro_membership_options;
create policy pro_membership_options_read
  on public.pro_membership_options for select to authenticated, anon
  using (enabled);

drop policy if exists pro_memberships_owner on public.pro_memberships;
create policy pro_memberships_owner
  on public.pro_memberships for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

revoke all on
  public.category_activation_prices,
  public.category_activation_payments,
  public.activation_point_transactions,
  public.provider_plan_options,
  public.provider_plan_payments,
  public.pro_membership_options,
  public.pro_memberships
from anon, authenticated;

grant select on public.category_activation_prices to anon, authenticated;
grant select on public.provider_plan_options to anon, authenticated;
grant select on public.pro_membership_options to anon, authenticated;
grant select on public.category_activation_payments to authenticated;
grant select on public.activation_point_transactions to authenticated;
grant select on public.provider_plan_payments to authenticated;
grant select on public.pro_memberships to authenticated;

insert into public.provider_plan_options (
  country_code, currency_code, duration_type, duration_days, price_minor_units, enabled
)
select code, currency_code, 'daily', 1, 0, false
from public.countries
on conflict (country_code, duration_type) do nothing;

insert into public.provider_plan_options (
  country_code, currency_code, duration_type, duration_days, price_minor_units, enabled
)
select code, currency_code, 'weekly', 7, 0, false
from public.countries
on conflict (country_code, duration_type) do nothing;

insert into public.provider_plan_options (
  country_code, currency_code, duration_type, duration_days, price_minor_units, enabled
)
select code, currency_code, 'monthly', 30, 0, false
from public.countries
on conflict (country_code, duration_type) do nothing;

insert into public.pro_membership_options (
  country_code, currency_code, duration_months, price_minor_units, enabled, benefits
)
select code, currency_code, 1, 0, false,
  '{"priority_visibility":true,"enhanced_tools":true,"additional_activation_points":true}'::jsonb
from public.countries
on conflict (country_code) do nothing;

create or replace function public.get_provider_monetisation_summary()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'category_activations', coalesce((
      select jsonb_agg(jsonb_build_object(
        'category_slug', pca.category_slug,
        'identity_type', pca.identity_type,
        'tier', pca.tier,
        'points_cost', pca.points_cost,
        'activated_at', pca.activated_at
      ) order by pca.activated_at)
      from public.provider_category_activations pca
      where pca.user_id = auth.uid()
    ), '[]'::jsonb),
    'provider_plan', (
      select jsonb_build_object(
        'status', s.status,
        'duration_type', s.duration_type,
        'started_at', s.started_at,
        'expires_at', s.expires_at,
        'amount_minor_units', s.amount_minor_units,
        'remaining_seconds',
          greatest(0, extract(epoch from (s.expires_at - now()))::bigint)
      )
      from public.subscriptions s
      where s.user_id = auth.uid()
        and s.status = 'active'
        and s.plan = 'lender'
      order by s.expires_at desc nulls last
      limit 1
    ),
    'pro_membership', (
      select jsonb_build_object(
        'status', pm.status,
        'started_at', pm.started_at,
        'expires_at', pm.expires_at,
        'benefits', pm.benefits
      )
      from public.pro_memberships pm
      where pm.user_id = auth.uid()
    )
  );
$$;
revoke all on function public.get_provider_monetisation_summary() from public, anon;
grant execute on function public.get_provider_monetisation_summary() to authenticated;

create or replace function private.active_provider_plan(p_user_id uuid)
returns text
language sql stable security definer
set search_path = public, pg_temp
as $$
  select case
    when exists (
      select 1
      from public.subscriptions s
      where s.user_id = p_user_id
        and s.status = 'active'
        and s.plan in ('lender', 'pro')
        and (s.expires_at is null or s.expires_at > now())
    ) then (
      select s.plan::text
      from public.subscriptions s
      where s.user_id = p_user_id
        and s.status = 'active'
        and s.plan in ('lender', 'pro')
        and (s.expires_at is null or s.expires_at > now())
      order by case when s.plan = 'lender' then 0 else 1 end,
        s.created_at desc
      limit 1
    )
    else 'free'
  end;
$$;
revoke all on function private.active_provider_plan(uuid) from public, anon, authenticated;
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
      and s.plan in ('lender', 'pro')
      and s.expires_at is not null
      and s.expires_at > now()
  );
$$;
revoke all on function private.provider_plan_is_active(uuid) from public, anon, authenticated;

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
    return jsonb_build_object(
      'status', 'purchase_required',
      'charged', false,
      'category_slug', p_category_slug,
      'tier', v_tier,
      'activation_price_minor_units', (
        select activation_price_minor_units
        from public.category_activation_prices
        where tier = v_tier
          and country_code = coalesce((
            select p.country
            from public.profiles p
            where p.id = v_user
          ), 'UG')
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

  insert into public.provider_plan_payments (
    user_id, duration_type, amount_minor_units, currency_code, provider_tx_ref
  ) values (
    v_user, p_duration_type, v_option.price_minor_units,
    v_option.currency_code, p_tx_ref
  )
  on conflict (provider_tx_ref) do update
    set updated_at = now()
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
    'provider_tx_ref', v_payment.provider_tx_ref,
    'amount_minor_units', v_payment.amount_minor_units,
    'currency_code', v_payment.currency_code,
    'duration_type', v_payment.duration_type
  );
end;
$$;
revoke all on function public.create_provider_plan_payment(text, text) from public, anon;
grant execute on function public.create_provider_plan_payment(text, text) to authenticated;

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

  insert into public.category_activation_payments (
    user_id, category_slug, identity_type, tier,
    amount_minor_units, currency_code, provider_tx_ref
  ) values (
    v_user, p_category_slug, p_identity_type, v_tier,
    v_price.activation_price_minor_units, v_price.currency_code, p_tx_ref
  )
  on conflict (provider_tx_ref) do update
    set updated_at = now()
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
revoke all on function public.create_category_activation_payment(text, text, text) from public, anon;
grant execute on function public.create_category_activation_payment(text, text, text) to authenticated;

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

  select * into v_payment
  from public.category_activation_payments
  where provider_tx_ref = p_tx_ref
  for update;
  if not found then
    raise exception 'Payment record not found.'
      using errcode = 'P0002';
  end if;
  if v_payment.status = 'successful' then
    return jsonb_build_object('status', 'already_confirmed');
  end if;

  insert into public.provider_category_activations (
    user_id, category_slug, identity_type, tier, points_cost
  ) values (
    v_payment.user_id, v_payment.category_slug,
    v_payment.identity_type, v_payment.tier, 0
  )
  on conflict (user_id, category_slug, identity_type) do nothing;

  insert into public.activation_point_transactions (
    user_id, identity_type, category_slug, points,
    transaction_type, source, reference_id
  ) values (
    v_payment.user_id, v_payment.identity_type, v_payment.category_slug,
    0, 'spend', 'category_activation_purchase', v_payment.id
  );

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
  v_days integer;
  v_start timestamptz := now();
  v_expires timestamptz;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'Only a verified payment callback may confirm Provider Plan payment.'
      using errcode = '42501';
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
    return jsonb_build_object('status', 'already_confirmed');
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
  for update;

  if found and v_subscription.expires_at > v_start then
    v_start := v_subscription.started_at;
    v_expires := v_subscription.expires_at + make_interval(days => v_days);
  else
    v_expires := v_start + make_interval(days => v_days);
  end if;

  if found then
    update public.subscriptions
    set plan = 'lender',
        status = 'active',
        duration_type = v_payment.duration_type,
        started_at = v_start,
        expires_at = v_expires,
        amount_minor_units = v_payment.amount_minor_units,
        payment_tx_ref = p_tx_ref,
        updated_at = now()
    where id = v_subscription.id
    returning * into v_subscription;
  else
    insert into public.subscriptions (
      user_id, plan, status, duration_type, started_at, expires_at,
      amount_minor_units, payment_tx_ref
    ) values (
      v_payment.user_id, 'lender', 'active', v_payment.duration_type,
      v_start, v_expires, v_payment.amount_minor_units, p_tx_ref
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
revoke all on function public.confirm_provider_plan_payment(text, text) from public, anon, authenticated;
grant execute on function public.confirm_provider_plan_payment(text, text) to service_role;

-- Category activation, verification, and offer permission are separate:
-- activation does not require a subscription or evidence approval.
create or replace function private.provider_activation_missing(p_capability_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_missing text[] := '{}';
begin
  select * into v_pc
  from public.provider_capabilities
  where id = p_capability_id;
  if not found then
    return jsonb_build_object(
      'status', 'missing',
      'missing', jsonb_build_array('capability')
    );
  end if;

  select n.category_slug
    into v_category
  from public.need_capabilities n
  where n.slug = v_pc.capability_slug
    and n.is_active;
  if v_category is null then
    return jsonb_build_object(
      'status', 'missing',
      'missing', jsonb_build_array('capability_unavailable')
    );
  end if;

  if v_pc.activation_status = 'suspended'
     or coalesce(v_pc.metadata->>'is_suspended', 'false') = 'true'
     or coalesce(v_pc.metadata->>'is_paused', 'false') = 'true' then
    v_missing := array_append(v_missing, 'suspended');
  end if;

  if exists (
    select 1
    from public.provider_activation_restrictions r
    where r.category_slug = v_category and r.restricted
  ) then
    v_missing := array_append(v_missing, 'category_restricted');
  end if;

  return jsonb_build_object(
    'status', case when cardinality(v_missing) = 0 then 'ready' else 'ineligible' end,
    'missing', to_jsonb(v_missing)
  );
end;
$$;
revoke all on function private.provider_activation_missing(uuid)
  from public, anon, authenticated;

-- Provider offers require an active Provider Plan or, for free users,
-- the existing three-offers-per-month allowance.
create or replace function private.require_eligible_provider_need_offer()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_need public.needs_requests%rowtype;
  v_provider_country text;
  v_plan text;
  v_capability public.provider_capabilities%rowtype;
  v_identity text;
  v_status jsonb;
  v_check jsonb;
  v_found boolean := false;
  v_last_missing jsonb := '[]'::jsonb;
  v_country_check jsonb;
  v_request_country_check jsonb;
  v_free_offer_cap integer := 3;
  v_offer_count_month integer := 0;
begin
  if v_user is null then
    raise exception 'Authentication is required to make an offer.'
      using errcode = '42501';
  end if;
  if new.offer_maker_id is distinct from v_user then
    raise exception 'An offer can only be submitted for the authenticated user.'
      using errcode = '42501';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 846201));
  select * into v_need
  from public.needs_requests
  where request_id = new.need_id
  for update;
  if not found
     or v_need.requester_id is null
     or coalesce(v_need.request_type, '') not in ('general', 'loan', 'forex') then
    raise exception 'Offers can only be made on genuine marketplace requests.'
      using errcode = 'P0201';
  end if;
  if v_need.status <> 'active'
     or (v_need.expires_at is not null and v_need.expires_at <= now())
     or coalesce(v_need.admin_review_status, 'clear') <> 'clear' then
    raise exception 'This request is expired, matched, unavailable, or under review.'
      using errcode = 'P0202';
  end if;
  if v_need.requester_id = v_user then
    raise exception 'You cannot make an offer on your own request.'
      using errcode = 'P0205';
  end if;
  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = v_user and b.blocked_id = v_need.requester_id)
       or (b.blocker_id = v_need.requester_id and b.blocked_id = v_user)
  ) then
    raise exception 'You cannot participate in this request because one participant has blocked the other.'
      using errcode = 'P0207';
  end if;

  perform private.require_identity_verified(v_user);
  select p.country into v_provider_country
  from public.profiles p
  where p.id = v_user;
  if v_need.category_slug is null
     or not exists (
       select 1
       from public.need_categories c
       where c.slug = v_need.category_slug and c.is_active
     )
     or not private.category_is_enabled_for_country(v_need.category_slug, v_need.country)
     or not private.category_is_enabled_for_country(v_need.category_slug, v_provider_country) then
    raise exception 'This category is not enabled in the request or provider market.'
      using errcode = 'P0215';
  end if;

  v_plan := private.active_provider_plan(v_user);
  for v_capability in
    select pc.*
    from public.provider_capabilities pc
    join public.need_capabilities n on n.slug = pc.capability_slug
    join public.provider_category_profiles cp
      on cp.user_id = pc.user_id
     and cp.category_slug = n.category_slug
    where pc.user_id = v_user
      and n.capability_type = 'service'
      and pc.is_active
      and pc.activation_status = 'active'
      and ((v_need.capability_slug is not null
            and pc.capability_slug = v_need.capability_slug)
        or (v_need.capability_slug is null
            and n.category_slug = v_need.category_slug))
    order by pc.activated_at nulls last, pc.created_at
  loop
    v_found := true;

    if not exists (
      select 1
      from public.provider_category_activations pca
      where pca.user_id = v_user
        and pca.category_slug = v_need.category_slug
        and pca.identity_type = coalesce(v_capability.identity_type, 'individual')
    ) then
      v_last_missing := jsonb_build_array('category_activation');
      continue;
    end if;

    select cp.provider_type
      into v_identity
    from public.provider_category_profiles cp
    join public.need_capabilities n on n.category_slug = cp.category_slug
    where cp.user_id = v_user
      and n.slug = v_capability.capability_slug
    limit 1;

    v_status := private.provider_offer_activation_status(v_capability.id);
    v_check := private.check_verification_requirement(
      v_user, 'need_offer', v_need.category_slug, v_capability.capability_slug
    );
    v_country_check := private.check_country_verification_requirements(
      v_user, v_provider_country, v_need.category_slug,
      v_capability.capability_slug, v_identity
    );
    if upper(coalesce(v_need.country, '')) <> upper(coalesce(v_provider_country, '')) then
      v_request_country_check := private.check_country_verification_requirements(
        v_user, v_need.country, v_need.category_slug,
        v_capability.capability_slug, v_identity
      );
    else
      v_request_country_check := '{"allowed":true,"missing":[]}'::jsonb;
    end if;

    if jsonb_array_length(coalesce(v_status->'missing', '[]'::jsonb)) = 0
       and coalesce((v_check->>'allowed')::boolean, false)
       and coalesce((v_country_check->>'allowed')::boolean, false)
       and coalesce((v_request_country_check->>'allowed')::boolean, false) then
      if v_plan not in ('lender', 'pro') then
        select coalesce(nullif(setting_value, '')::integer, 3)
          into v_free_offer_cap
        from public.system_settings
        where setting_key = 'needs_free_offers_per_month'
          and country is null;

        select count(*)
          into v_offer_count_month
        from public.need_offers
        where offer_maker_id = v_user
          and created_at >= date_trunc('month', now());

        if v_offer_count_month >= v_free_offer_cap then
          raise exception 'Free plan limit of % offers/month reached. Purchase a Provider Plan to make more offers.',
            v_free_offer_cap
            using errcode = 'P0204';
        end if;
      end if;

      new.status := 'pending';
      new.accepted_at := null;
      new.terms_locked_at := now();
      return new;
    end if;

    v_last_missing :=
      coalesce(v_status->'missing', '[]'::jsonb)
      || coalesce(v_check->'missing_requirements', '[]'::jsonb)
      || coalesce(v_country_check->'missing', '[]'::jsonb)
      || coalesce(v_request_country_check->'missing', '[]'::jsonb);
  end loop;

  if not v_found then
    raise exception 'An activated matching provider capability is required to make this offer.'
      using errcode = 'P0215';
  end if;
  raise exception 'Provider offer eligibility requirements are not satisfied: %',
    v_last_missing::text
    using errcode = 'P0215';
end;
$$;

drop trigger if exists trg_a_provider_offer_eligibility on public.need_offers;
create trigger trg_a_provider_offer_eligibility
before insert on public.need_offers
for each row execute function private.require_eligible_provider_need_offer();

revoke all on function private.require_eligible_provider_need_offer()
  from public, anon, authenticated;

commit;
