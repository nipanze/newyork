begin;

update public.pro_membership_options
set benefits = coalesce(benefits, '{}'::jsonb) - 'additional_activation_points',
    updated_at = now()
where benefits ? 'additional_activation_points';

insert into public.countries (code, name, currency_code, phone_prefix, is_active)
values
  ('UG', 'Uganda', 'UGX', '+256', true),
  ('KE', 'Kenya', 'KES', '+254', false),
  ('TZ', 'Tanzania', 'TZS', '+255', false),
  ('RW', 'Rwanda', 'RWF', '+250', false),
  ('NG', 'Nigeria', 'NGN', '+234', false),
  ('ZA', 'South Africa', 'ZAR', '+27', false),
  ('EG', 'Egypt', 'EGP', '+20', false)
on conflict (code) do update
set name = excluded.name,
    currency_code = excluded.currency_code,
    phone_prefix = excluded.phone_prefix;

do $$
declare
  v_missing text[];
begin
  select array_agg(expected.category_slug order by expected.category_slug)
    into v_missing
  from (values
    ('domestic_household'),
    ('traditional_cultural'),
    ('marketing_promotion'),
    ('education_training'),
    ('events_production'),
    ('photo_video_music_talent'),
    ('beauty_fashion_styling'),
    ('machinery_equipment'),
    ('business_professional_services'),
    ('procurement_sourcing'),
    ('transport_logistics'),
    ('construction_building'),
    ('technology_digital'),
    ('agriculture_agribusiness'),
    ('energy_utilities'),
    ('pets_animal_services'),
    ('financial_services'),
    ('forex_money_services'),
    ('travel_international'),
    ('business_investment'),
    ('health_medical'),
    ('property_real_estate'),
    ('investment_services'),
    ('investment_opportunities'),
    ('savings_cooperatives')
  ) expected(category_slug)
  left join public.need_categories category
    on category.slug = expected.category_slug
  where category.slug is null;

  if v_missing is not null then
    raise exception 'Marketplace activation pricing requires existing categories: %',
      array_to_string(v_missing, ', ');
  end if;
end;
$$;

create table if not exists public.marketplace_activation_tiers (
  id uuid primary key default gen_random_uuid(),
  tier_code text not null unique check (tier_code in ('A', 'B', 'C')),
  name text not null,
  description text not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into public.marketplace_activation_tiers (tier_code, name, description, active)
values
  ('A', 'General Services', 'General marketplace services.', true),
  ('B', 'Professional Services', 'Professional marketplace services.', true),
  ('C', 'Specialised & Financial Services', 'Specialised, health, property, and financial services.', true)
on conflict (tier_code) do update
set name = excluded.name,
    description = excluded.description,
    active = true,
    updated_at = now();

update public.need_categories category
set verification_tier = assignment.tier_code
from (values
  ('domestic_household', 'A'),
  ('traditional_cultural', 'A'),
  ('marketing_promotion', 'A'),
  ('education_training', 'A'),
  ('events_production', 'A'),
  ('photo_video_music_talent', 'A'),
  ('beauty_fashion_styling', 'A'),
  ('machinery_equipment', 'B'),
  ('business_professional_services', 'B'),
  ('procurement_sourcing', 'B'),
  ('transport_logistics', 'B'),
  ('construction_building', 'B'),
  ('technology_digital', 'B'),
  ('agriculture_agribusiness', 'B'),
  ('energy_utilities', 'B'),
  ('pets_animal_services', 'B'),
  ('financial_services', 'C'),
  ('forex_money_services', 'C'),
  ('travel_international', 'C'),
  ('business_investment', 'C'),
  ('health_medical', 'C'),
  ('property_real_estate', 'C'),
  ('investment_services', 'C'),
  ('investment_opportunities', 'C'),
  ('savings_cooperatives', 'C')
) as assignment(category_slug, tier_code)
where category.slug = assignment.category_slug;

alter table public.need_categories
  alter column verification_tier set not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.need_categories'::regclass
      and conname = 'need_categories_activation_tier_fkey'
  ) then
    alter table public.need_categories
      add constraint need_categories_activation_tier_fkey
      foreign key (verification_tier)
      references public.marketplace_activation_tiers(tier_code)
      on update restrict on delete restrict;
  end if;
end;
$$;

create table if not exists public.marketplace_activation_prices (
  id uuid primary key default gen_random_uuid(),
  tier_id uuid not null references public.marketplace_activation_tiers(id) on delete restrict,
  country_code text not null references public.countries(code) on delete restrict,
  currency_code text not null,
  currency_symbol text not null,
  activation_amount_minor_units bigint not null
    check (activation_amount_minor_units >= 0),
  active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tier_id, country_code)
);

create index if not exists idx_marketplace_activation_prices_country_active
  on public.marketplace_activation_prices (country_code, active);

create table if not exists public.marketplace_activation_category_overrides (
  id uuid primary key default gen_random_uuid(),
  category_slug text not null references public.need_categories(slug) on delete restrict,
  country_code text not null references public.countries(code) on delete restrict,
  activation_amount_minor_units bigint not null
    check (activation_amount_minor_units >= 0),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id),
  unique (category_slug, country_code)
);

create index if not exists idx_marketplace_activation_overrides_country_active
  on public.marketplace_activation_category_overrides (country_code, active);

insert into public.marketplace_activation_prices (
  tier_id, country_code, currency_code, currency_symbol,
  activation_amount_minor_units, active
)
select
  tier.id,
  price.country_code,
  price.currency_code,
  price.currency_symbol,
  price.amount_minor_units,
  true
from (values
  ('A', 'UG', 'UGX', 'USh', 10000::bigint),
  ('B', 'UG', 'UGX', 'USh', 15000::bigint),
  ('C', 'UG', 'UGX', 'USh', 20000::bigint),
  ('A', 'KE', 'KES', 'KSh', 30000::bigint),
  ('B', 'KE', 'KES', 'KSh', 45000::bigint),
  ('C', 'KE', 'KES', 'KSh', 60000::bigint),
  ('A', 'TZ', 'TZS', 'TSh', 700000::bigint),
  ('B', 'TZ', 'TZS', 'TSh', 1000000::bigint),
  ('C', 'TZ', 'TZS', 'TSh', 1400000::bigint),
  ('A', 'RW', 'RWF', 'RWF', 3500::bigint),
  ('B', 'RW', 'RWF', 'RWF', 5000::bigint),
  ('C', 'RW', 'RWF', 'RWF', 7000::bigint),
  ('A', 'NG', 'NGN', '₦', 350000::bigint),
  ('B', 'NG', 'NGN', '₦', 500000::bigint),
  ('C', 'NG', 'NGN', '₦', 650000::bigint),
  ('A', 'ZA', 'ZAR', 'R', 4500::bigint),
  ('B', 'ZA', 'ZAR', 'R', 6500::bigint),
  ('C', 'ZA', 'ZAR', 'R', 8000::bigint),
  ('A', 'EG', 'EGP', 'E£', 12500::bigint),
  ('B', 'EG', 'EGP', 'E£', 17500::bigint),
  ('C', 'EG', 'EGP', 'E£', 22500::bigint)
) as price(tier_code, country_code, currency_code, currency_symbol, amount_minor_units)
join public.marketplace_activation_tiers tier
  on tier.tier_code = price.tier_code
join public.countries country
  on country.code = price.country_code
 and country.currency_code = price.currency_code
on conflict (tier_id, country_code) do nothing;

insert into public.marketplace_activation_category_overrides (
  category_slug, country_code, activation_amount_minor_units, active, updated_at
)
select
  legacy.category_slug,
  legacy.country_code,
  legacy.activation_price_minor_units,
  true,
  legacy.updated_at
from public.category_activation_prices_by_category legacy
join public.need_categories category
  on category.slug = legacy.category_slug
join public.countries country
  on country.code = legacy.country_code
left join public.category_activation_prices previous_tier_price
  on previous_tier_price.country_code = legacy.country_code
 and previous_tier_price.tier = category.verification_tier
where legacy.enabled
  and legacy.activation_price_minor_units > 0
  and legacy.tier = category.verification_tier
  and (previous_tier_price.country_code is null
    or legacy.activation_price_minor_units
      is distinct from previous_tier_price.activation_price_minor_units
    or legacy.enabled is distinct from previous_tier_price.enabled)
on conflict (category_slug, country_code) do nothing;

alter table public.category_activation_prices
  enable row level security;
alter table public.marketplace_activation_tiers
  enable row level security;
alter table public.marketplace_activation_prices
  enable row level security;
alter table public.marketplace_activation_category_overrides
  enable row level security;

drop policy if exists marketplace_activation_tiers_admin_read
  on public.marketplace_activation_tiers;
create policy marketplace_activation_tiers_admin_read
  on public.marketplace_activation_tiers
  for select to authenticated
  using (private.is_admin());

drop policy if exists marketplace_activation_prices_admin_read
  on public.marketplace_activation_prices;
create policy marketplace_activation_prices_admin_read
  on public.marketplace_activation_prices
  for select to authenticated
  using (private.is_admin());

drop policy if exists marketplace_activation_overrides_admin_read
  on public.marketplace_activation_category_overrides;
create policy marketplace_activation_overrides_admin_read
  on public.marketplace_activation_category_overrides
  for select to authenticated
  using (private.is_admin());

revoke all on public.marketplace_activation_tiers,
  public.marketplace_activation_prices,
  public.marketplace_activation_category_overrides
  from public, anon, authenticated;
grant select on public.marketplace_activation_tiers,
  public.marketplace_activation_prices,
  public.marketplace_activation_category_overrides
  to authenticated;

drop policy if exists category_activation_prices_admin_manage
  on public.category_activation_prices_by_category;
revoke insert, update, delete on public.category_activation_prices_by_category
  from anon, authenticated;

create or replace function private.resolve_marketplace_activation_price(
  p_category_slug text,
  p_country_code text
) returns table (
  category_slug text,
  tier_code text,
  tier_name text,
  country_code text,
  currency_code text,
  currency_symbol text,
  activation_amount_minor_units bigint,
  active boolean,
  overridden boolean
)
language sql stable security definer
set search_path = public, private, pg_temp
as $$
  select
    category.slug,
    tier.tier_code,
    tier.name,
    country.code,
    country.currency_code,
    price.currency_symbol,
    case when override.active
      then override.activation_amount_minor_units
      else price.activation_amount_minor_units
    end,
    tier.active
      and category.is_active
      and country.code is not null
      and price.active
      and price.currency_code = country.currency_code
      and case when override.active
        then override.activation_amount_minor_units
        else price.activation_amount_minor_units
      end > 0,
    coalesce(override.active, false)
  from public.need_categories category
  join public.marketplace_activation_tiers tier
    on tier.tier_code = category.verification_tier
  left join public.countries country
    on country.code = upper(coalesce(nullif(p_country_code, ''), 'UG'))
  left join public.marketplace_activation_prices price
    on price.tier_id = tier.id
   and price.country_code = country.code
  left join public.marketplace_activation_category_overrides override
    on override.category_slug = category.slug
   and override.country_code = country.code
  where category.slug = p_category_slug;
$$;
revoke all on function private.resolve_marketplace_activation_price(text, text)
  from public, anon, authenticated;

alter table public.category_activation_payments
  add column if not exists country_code text references public.countries(code),
  add column if not exists currency_symbol text;

alter table public.transactions
  add column if not exists currency_symbol text;

create or replace function public.get_my_provider_category_registrations()
returns jsonb
language sql stable security definer
set search_path = public, private, pg_temp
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
      'tier', pricing.tier_code,
      'activation_price_minor_units', case
        when payment.status = 'pending' then payment.amount_minor_units
        when registration.status <> 'draft'
          and registration.activation_status <> 'suspended'
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
              and activation.activation_status = 'active'
          )
          and pricing.active then pricing.activation_amount_minor_units
        else null
      end,
      'currency_code', case
        when payment.status = 'pending' then coalesce(payment.currency_code, pricing.currency_code)
        when registration.status <> 'draft'
          and registration.activation_status <> 'suspended'
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
              and activation.activation_status = 'active'
          )
          and pricing.active then pricing.currency_code
        else null
      end,
      'currency_symbol', case
        when payment.status = 'pending' then coalesce(payment.currency_symbol, pricing.currency_symbol)
        when registration.status <> 'draft'
          and registration.activation_status <> 'suspended'
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
              and activation.activation_status = 'active'
          )
          and pricing.active then pricing.currency_symbol
        else null
      end,
      'country_code', case
        when payment.status = 'pending' then coalesce(payment.country_code, profile.country)
        else pricing.country_code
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
  left join lateral private.resolve_marketplace_activation_price(
    registration.category_slug,
    coalesce(profile.country, 'UG')
  ) pricing on true
  left join lateral (
    select
      activation_payment.status,
      activation_payment.provider_tx_ref,
      activation_payment.amount_minor_units,
      activation_payment.currency_code,
      activation_payment.currency_symbol,
      activation_payment.country_code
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
  v_payment public.category_activation_payments%rowtype;
  v_pricing record;
  v_existing_reset_at timestamptz;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_category_slug is null or p_category_slug = ''
     or p_identity_type not in ('individual', 'company')
     or coalesce(p_tx_ref, '') = '' then
    raise exception 'A valid provider identity and payment reference are required.'
      using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    v_user::text || ':' || p_category_slug, 846201
  ));

  select * into v_registration
  from public.provider_category_registrations
  where user_id = v_user
    and category_slug = p_category_slug
    and identity_type = p_identity_type
  for update;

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

  select * into v_profile
  from public.profiles
  where id = v_user;
  if not found then
    raise exception 'Your profile is required before paying to activate this category.'
      using errcode = 'P0215';
  end if;

  select * into v_pricing
  from private.resolve_marketplace_activation_price(
    p_category_slug,
    coalesce(v_profile.country, 'UG')
  );
  if not found or not v_pricing.active
     or v_pricing.activation_amount_minor_units is null
     or v_pricing.activation_amount_minor_units <= 0 then
    raise exception 'Category activation pricing is not configured for your selected market.'
      using errcode = 'P0215';
  end if;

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
        'currency_code', v_payment.currency_code,
        'currency_symbol', v_payment.currency_symbol,
        'country_code', v_payment.country_code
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
      'currency_code', v_payment.currency_code,
      'currency_symbol', v_payment.currency_symbol,
      'country_code', v_payment.country_code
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
    currency_code, provider_tx_ref, registration_id, country_code, currency_symbol
  ) values (
    v_user, p_category_slug, p_identity_type, v_pricing.tier_code,
    v_pricing.activation_amount_minor_units, v_pricing.currency_code,
    p_tx_ref, v_registration.id, v_pricing.country_code, v_pricing.currency_symbol
  ) returning * into v_payment;

  insert into public.transactions (
    user_id, type, amount, currency_code, country, provider,
    provider_tx_ref, status, currency_symbol
  ) values (
    v_user, 'category_activation', v_pricing.activation_amount_minor_units,
    v_pricing.currency_code, v_pricing.country_code,
    'flutterwave', p_tx_ref, 'pending', v_pricing.currency_symbol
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
    'currency_code', v_payment.currency_code,
    'currency_symbol', v_payment.currency_symbol,
    'country_code', v_payment.country_code,
    'tier', v_payment.tier
  );
end;
$$;
revoke all on function public.create_category_activation_payment(text, text, text)
  from public, anon;
grant execute on function public.create_category_activation_payment(text, text, text)
  to authenticated;

create or replace function public.admin_set_marketplace_category_activation_tier(
  p_category_slug text,
  p_tier_code text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_category public.need_categories%rowtype;
begin
  if auth.uid() is null or not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  if p_category_slug is null
     or p_tier_code is null
     or p_tier_code not in ('A', 'B', 'C') then
    raise exception 'Tier code must be A, B, or C.' using errcode = '22023';
  end if;

  update public.need_categories
  set verification_tier = p_tier_code
  where slug = p_category_slug
  returning * into v_category;
  if not found then
    raise exception 'Category not found.' using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'category_slug', v_category.slug,
    'tier_code', v_category.verification_tier
  );
end;
$$;
revoke all on function public.admin_set_marketplace_category_activation_tier(text, text)
  from public, anon;
grant execute on function public.admin_set_marketplace_category_activation_tier(text, text)
  to authenticated;

create or replace function public.admin_set_marketplace_activation_price(
  p_tier_code text,
  p_country_code text,
  p_activation_amount_minor_units bigint,
  p_active boolean
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_tier public.marketplace_activation_tiers%rowtype;
  v_country public.countries%rowtype;
  v_symbol text;
begin
  if auth.uid() is null or not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  if p_tier_code is null
     or p_country_code is null
     or p_activation_amount_minor_units is null
     or p_active is null
     or p_tier_code not in ('A', 'B', 'C')
     or upper(p_country_code) not in ('UG', 'KE', 'TZ', 'RW', 'NG', 'ZA', 'EG')
     or p_activation_amount_minor_units < 0
     or p_activation_amount_minor_units > 9999999999999
     or (p_active and p_activation_amount_minor_units = 0) then
    raise exception 'Choose Tier A, B, or C and provide a positive price when enabling it.'
      using errcode = '22023';
  end if;

  select * into v_tier from public.marketplace_activation_tiers
  where tier_code = p_tier_code and active;
  if not found then
    raise exception 'The selected activation tier is not active.' using errcode = 'P0002';
  end if;
  select * into v_country from public.countries
  where code = upper(p_country_code);
  if not found then
    raise exception 'Country not found.' using errcode = 'P0002';
  end if;

  v_symbol := case v_country.code
    when 'UG' then 'USh'
    when 'KE' then 'KSh'
    when 'TZ' then 'TSh'
    when 'RW' then 'RWF'
    when 'NG' then '₦'
    when 'ZA' then 'R'
    when 'EG' then 'E£'
    else v_country.currency_code
  end;

  insert into public.marketplace_activation_prices (
    tier_id, country_code, currency_code, currency_symbol,
    activation_amount_minor_units, active, updated_at
  ) values (
    v_tier.id, v_country.code, v_country.currency_code, v_symbol,
    p_activation_amount_minor_units, p_active, now()
  )
  on conflict (tier_id, country_code) do update
  set currency_code = excluded.currency_code,
      currency_symbol = excluded.currency_symbol,
      activation_amount_minor_units = excluded.activation_amount_minor_units,
      active = excluded.active,
      updated_at = now();

  return jsonb_build_object(
    'tier_code', v_tier.tier_code,
    'country_code', v_country.code,
    'currency_code', v_country.currency_code,
    'currency_symbol', v_symbol,
    'activation_amount_minor_units', p_activation_amount_minor_units,
    'active', p_active
  );
end;
$$;
revoke all on function public.admin_set_marketplace_activation_price(text, text, bigint, boolean)
  from public, anon;
grant execute on function public.admin_set_marketplace_activation_price(text, text, bigint, boolean)
  to authenticated;

create or replace function public.admin_set_category_activation_price(
  p_country_code text,
  p_tier text,
  p_price_minor_units bigint,
  p_enabled boolean
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is null or not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  return public.admin_set_marketplace_activation_price(
    p_tier,
    p_country_code,
    p_price_minor_units,
    p_enabled
  );
end;
$$;
revoke all on function public.admin_set_category_activation_price(text, text, bigint, boolean)
  from public, anon;
grant execute on function public.admin_set_category_activation_price(text, text, bigint, boolean)
  to authenticated;

create or replace function public.admin_set_marketplace_category_activation_override(
  p_category_slug text,
  p_country_code text,
  p_activation_amount_minor_units bigint,
  p_active boolean
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_country public.countries%rowtype;
begin
  if auth.uid() is null or not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  if p_category_slug is null
     or p_country_code is null
     or p_activation_amount_minor_units is null
     or p_active is null
     or p_activation_amount_minor_units < 0
     or p_activation_amount_minor_units > 9999999999999
     or (p_active and p_activation_amount_minor_units = 0)
     or upper(p_country_code) not in ('UG', 'KE', 'TZ', 'RW', 'NG', 'ZA', 'EG') then
    raise exception 'An active category override must have a positive price.'
      using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.need_categories where slug = p_category_slug
  ) then
    raise exception 'Category not found.' using errcode = 'P0002';
  end if;

  select * into v_country from public.countries
  where code = upper(p_country_code);
  if not found then
    raise exception 'Country not found.' using errcode = 'P0002';
  end if;

  insert into public.marketplace_activation_category_overrides (
    category_slug, country_code, activation_amount_minor_units,
    active, updated_at, updated_by
  ) values (
    p_category_slug, v_country.code, p_activation_amount_minor_units,
    p_active, now(), auth.uid()
  )
  on conflict (category_slug, country_code) do update
  set activation_amount_minor_units = excluded.activation_amount_minor_units,
      active = excluded.active,
      updated_at = now(),
      updated_by = excluded.updated_by;

  return jsonb_build_object(
    'category_slug', p_category_slug,
    'country_code', v_country.code,
    'currency_code', v_country.currency_code,
    'activation_amount_minor_units', p_activation_amount_minor_units,
    'active', p_active
  );
end;
$$;
revoke all on function public.admin_set_marketplace_category_activation_override(text, text, bigint, boolean)
  from public, anon;
grant execute on function public.admin_set_marketplace_category_activation_override(text, text, bigint, boolean)
  to authenticated;

create or replace function public.admin_remove_marketplace_category_activation_override(
  p_category_slug text,
  p_country_code text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is null or not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  if p_category_slug is null
     or p_country_code is null
     or upper(p_country_code) not in ('UG', 'KE', 'TZ', 'RW', 'NG', 'ZA', 'EG') then
    raise exception 'Category activation pricing is not supported for this market.'
      using errcode = '22023';
  end if;
  delete from public.marketplace_activation_category_overrides
  where category_slug = p_category_slug
    and country_code = upper(p_country_code);
  return jsonb_build_object(
    'category_slug', p_category_slug,
    'country_code', upper(p_country_code),
    'removed', found
  );
end;
$$;
revoke all on function public.admin_remove_marketplace_category_activation_override(text, text)
  from public, anon;
grant execute on function public.admin_remove_marketplace_category_activation_override(text, text)
  to authenticated;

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
begin
  if p_admin_id is distinct from auth.uid() or not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  return public.admin_set_marketplace_category_activation_override(
    p_category_slug,
    p_country_code,
    p_price_minor_units,
    p_enabled
  );
end;
$$;
revoke all on function public.admin_set_category_activation_category_price(uuid, text, text, bigint, boolean)
  from public, anon;
grant execute on function public.admin_set_category_activation_category_price(uuid, text, text, bigint, boolean)
  to authenticated;

commit;
