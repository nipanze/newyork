begin;

alter table public.pro_membership_options
  add column if not exists duration_days integer not null default 30
    check (duration_days > 0);

alter table public.provider_plan_options
  drop constraint if exists provider_plan_options_duration_days_check,
  add constraint provider_plan_options_duration_days_check
    check (duration_days > 0);

alter table public.provider_plan_payments
  add column if not exists duration_days integer;

update public.provider_plan_payments payment
set duration_days = coalesce(
  (
    select plan_option.duration_days
    from public.provider_plan_options plan_option
    join public.profiles profile
      on profile.id = payment.user_id
    where plan_option.country_code = coalesce(profile.country, 'UG')
      and plan_option.duration_type = payment.duration_type
  ),
  case payment.duration_type
    when 'daily' then 1
    when 'weekly' then 7
    when 'monthly' then 30
  end
)
where payment.duration_days is null;

alter table public.provider_plan_payments
  alter column duration_days set not null,
  drop constraint if exists provider_plan_payments_duration_days_check,
  add constraint provider_plan_payments_duration_days_check
    check (duration_days > 0);

insert into public.system_settings (
  setting_key, country, setting_value, setting_type, category, description,
  is_public
)
values
  (
    'max_active_requests_lender', null, '8', 'number', 'limits',
    'Maximum active Provider Plan requests across Loans, Forex, and Needs',
    true
  ),
  (
    'max_active_responses_lender', null, '10', 'number', 'limits',
    'Maximum active Provider Plan responses across Loans, Forex, and Needs',
    true
  ),
  (
    'max_active_requests_pro', null, '20', 'number', 'limits',
    'Maximum active Pro requests across Loans, Forex, and Needs',
    true
  ),
  (
    'max_active_responses_pro', null, 'unlimited', 'string', 'limits',
    'Maximum active Pro responses; unlimited removes the numerical cap',
    true
  )
on conflict (setting_key, coalesce(country, '__global__')) do nothing;

update public.subscriptions
set status = 'expired',
    updated_at = now()
where plan::text = 'provider'
  and status::text = 'active'
  and (expires_at is null or expires_at <= now());

create or replace function private.provider_plan_has_expired(p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.subscriptions subscription
    where subscription.user_id = p_user_id
      and subscription.plan::text = 'provider'
      and (
        subscription.status::text = 'expired'
        or (
          subscription.status::text = 'active'
          and (
            subscription.expires_at is null
            or subscription.expires_at <= now()
          )
        )
      )
  );
$$;
revoke all on function private.provider_plan_has_expired(uuid)
  from public, anon, authenticated;

create or replace function private.pro_membership_is_active(p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.pro_memberships membership
    where membership.user_id = p_user_id
      and membership.status = 'active'
      and membership.expires_at is not null
      and membership.expires_at > now()
  ) or exists (
    select 1
    from public.subscriptions subscription
    where subscription.user_id = p_user_id
      and subscription.plan::text = 'pro'
      and subscription.status::text = 'active'
      and subscription.expires_at is not null
      and subscription.expires_at > now()
  );
$$;
revoke all on function private.pro_membership_is_active(uuid)
  from public, anon, authenticated;

create or replace function private.active_usage_plan(p_user_id uuid)
returns text
language sql stable security definer
set search_path = public, private, pg_temp
as $$
  select case
    when private.pro_membership_is_active(p_user_id) then 'pro'
    when private.provider_plan_is_active(p_user_id) then 'provider'
    else 'free'
  end;
$$;
revoke all on function private.active_usage_plan(uuid)
  from public, anon, authenticated;

create or replace function private.pro_membership_has_expired(p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.pro_memberships membership
    where membership.user_id = p_user_id
      and (
        membership.status = 'expired'
        or (
          membership.status = 'active'
          and (
            membership.expires_at is null
            or membership.expires_at <= now()
          )
        )
      )
  ) or exists (
    select 1
    from public.subscriptions subscription
    where subscription.user_id = p_user_id
      and subscription.plan::text = 'pro'
      and (
        subscription.status::text = 'expired'
        or (
          subscription.status::text = 'active'
          and (
            subscription.expires_at is null
            or subscription.expires_at <= now()
          )
        )
      )
  );
$$;
revoke all on function private.pro_membership_has_expired(uuid)
  from public, anon, authenticated;

create or replace function private.provider_or_pro_plan_is_active(p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = public, private, pg_temp
as $$
  select private.pro_membership_is_active(p_user_id)
    or private.provider_plan_is_active(p_user_id);
$$;
revoke all on function private.provider_or_pro_plan_is_active(uuid)
  from public, anon, authenticated;

do $$
declare
  v_function regprocedure;
  v_definition text;
  v_updated text;
begin
  foreach v_function in array array[
    'private.require_eligible_provider_need_offer()'::regprocedure,
    'public.check_provider_need_offer_eligibility(uuid)'::regprocedure
  ]
  loop
    v_definition := pg_get_functiondef(v_function);
    if position('provider_or_pro_plan_is_active' in v_definition) > 0
       or position('active_usage_plan' in v_definition) > 0 then
      continue;
    end if;
    v_updated := regexp_replace(
      v_definition,
      'if\s+v_plan\s+not\s+in\s*\(\s*''provider''\s*,\s*''pro''\s*\)\s+then',
      'if not private.provider_or_pro_plan_is_active(v_user) then',
      'i'
    );
    if v_updated = v_definition then
      v_updated := regexp_replace(
        v_definition,
        'if\s+v_plan\s+not\s+in\s*\([^)]*\)\s+then',
        'if not private.provider_or_pro_plan_is_active(v_user) then',
        'i'
      );
    end if;
    if v_updated = v_definition then
      v_updated := regexp_replace(
        v_definition,
        'if\s+not\s+private\.provider_plan_is_active\(v_user\)\s+then',
        'if not private.provider_or_pro_plan_is_active(v_user) then',
        'i'
      );
    end if;
    if v_updated = v_definition then
      v_updated := regexp_replace(
        v_definition,
        'v_plan\s*:=\s*private\.active_provider_plan\(v_user\)\s*;',
        'v_plan := private.active_usage_plan(v_user);',
        'i'
      );
    end if;
    if v_updated = v_definition then
      v_updated := regexp_replace(
        v_definition,
        'provider_plan_is_active',
        'provider_or_pro_plan_is_active',
        'gi'
      );
    end if;
    if v_updated = v_definition then
      v_updated := regexp_replace(
        v_definition,
        'active_provider_plan',
        'active_usage_plan',
        'gi'
      );
    end if;
    if v_updated = v_definition then
      raise exception 'Could not update Provider/Pro eligibility in %.', v_function;
    end if;
    execute v_updated;
  end loop;
end;
$$;

do $$
declare
  v_function regprocedure;
  v_definition text;
  v_updated text;
begin
  foreach v_function in array array[
    'public.trg_fn_validate_offer()'::regprocedure,
    'public.trg_fn_validate_forex_offer()'::regprocedure
  ]
  loop
    v_definition := pg_get_functiondef(v_function);
    if position('pro_membership_is_active' in v_definition) > 0 then
      continue;
    end if;
    if v_function = 'public.trg_fn_validate_offer()'::regprocedure then
      v_updated := replace(
        v_definition,
        'IF v_plan IS NULL OR v_plan NOT IN (''provider'', ''pro'') THEN',
        'IF (v_plan IS NULL OR v_plan NOT IN (''provider'', ''pro'')) AND NOT private.pro_membership_is_active(NEW.lender_id) THEN'
      );
      if v_updated = v_definition then
        v_updated := replace(
          v_definition,
          'IF v_plan NOT IN (''provider'', ''pro'') THEN',
          'IF (v_plan IS NULL OR v_plan NOT IN (''provider'', ''pro'')) AND NOT private.pro_membership_is_active(NEW.lender_id) THEN'
        );
      end if;
    else
      v_updated := replace(
        v_definition,
        'IF v_plan IS NULL OR v_plan NOT IN (''provider'', ''pro'') THEN',
        'IF (v_plan IS NULL OR v_plan NOT IN (''provider'', ''pro'')) AND NOT private.pro_membership_is_active(NEW.offer_maker_id) THEN'
      );
      if v_updated = v_definition then
        v_updated := replace(
          v_definition,
          'IF v_plan NOT IN (''provider'', ''pro'') THEN',
          'IF (v_plan IS NULL OR v_plan NOT IN (''provider'', ''pro'')) AND NOT private.pro_membership_is_active(NEW.offer_maker_id) THEN'
        );
      end if;
    end if;
    if v_updated = v_definition then
      raise exception 'Could not update Pro membership eligibility in %.', v_function;
    end if;
    execute v_updated;
  end loop;
end;
$$;

create or replace function private.active_request_count(p_user_id uuid)
returns integer
language sql stable security definer
set search_path = public, pg_temp
as $$
  select
    (
      select count(*)::integer
      from public.loan_requests request
      where request.borrower_id = p_user_id
        and request.status::text = 'active'
        and (request.expires_at is null or request.expires_at > now())
    )
    +
    (
      select count(*)::integer
      from public.forex_requests request
      where request.requester_id = p_user_id
        and request.status::text = 'active'
        and (request.expires_at is null or request.expires_at > now())
    )
    +
    (
      select count(*)::integer
      from public.needs_requests request
      where request.requester_id = p_user_id
        and request.status::text = 'active'
        and coalesce(request.request_type, 'general') = 'general'
        and (request.expires_at is null or request.expires_at > now())
    );
$$;
revoke all on function private.active_request_count(uuid)
  from public, anon, authenticated;

create or replace function private.active_response_count(p_user_id uuid)
returns integer
language sql stable security definer
set search_path = public, pg_temp
as $$
  select
    (
      select count(*)::integer
      from public.loan_offers offer
      join public.loan_requests request on request.id = offer.request_id
      where offer.lender_id = p_user_id
        and offer.status::text = 'pending'
        and (offer.expires_at is null or offer.expires_at > now())
        and request.status::text = 'active'
        and (request.expires_at is null or request.expires_at > now())
    )
    +
    (
      select count(*)::integer
      from public.forex_offers offer
      join public.forex_requests request on request.id = offer.request_id
      where offer.offer_maker_id = p_user_id
        and offer.status::text = 'pending'
        and (offer.expires_at is null or offer.expires_at > now())
        and request.status::text = 'active'
        and (request.expires_at is null or request.expires_at > now())
    )
    +
    (
      select count(*)::integer
      from public.need_offers offer
      join public.needs_requests request on request.request_id = offer.need_id
      where offer.offer_maker_id = p_user_id
        and offer.status = 'pending'
        and (offer.expires_at is null or offer.expires_at > now())
        and request.status = 'active'
        and (request.expires_at is null or request.expires_at > now())
    );
$$;
revoke all on function private.active_response_count(uuid)
  from public, anon, authenticated;

create or replace function public.trg_fn_max_concurrent_requests()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user_id uuid;
  v_country text;
  v_plan public.subscription_plan_enum;
  v_limit integer;
  v_active integer;
begin
  if tg_table_name = 'loan_requests' then
    v_user_id := new.borrower_id;
  elsif tg_table_name = 'needs_requests' then
    if coalesce(new.request_type, 'general') in ('loan', 'forex') then
      return new;
    end if;
    v_user_id := new.requester_id;
  else
    raise exception 'Unsupported request table: %', tg_table_name;
  end if;
  v_country := new.country;

  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

  v_plan := private.active_usage_plan(v_user_id)::public.subscription_plan_enum;

  select setting_value::integer into v_limit
  from public.system_settings
  where setting_key = 'max_active_requests_' ||
      case v_plan when 'provider' then 'lender' else v_plan::text end
    and (country = v_country or country is null)
  order by country nulls last
  limit 1;
  v_limit := coalesce(v_limit, case v_plan
    when 'free' then 3
    when 'provider' then 8
    when 'pro' then 20
  end);

  if v_plan in ('provider', 'pro') then
    v_active := private.active_request_count(v_user_id);
  else
    select
      (select count(*) from public.loan_requests request
       where request.borrower_id = v_user_id
         and request.status::text = 'active')
      +
      (select count(*) from public.needs_requests request
       where request.requester_id = v_user_id
         and request.status::text = 'active')
    into v_active;
  end if;

  if tg_op = 'UPDATE' and old.status::text = 'active'
     and new.status::text = 'active' then
    return new;
  end if;

  if new.status::text = 'active' and v_active >= v_limit then
    if v_plan in ('provider', 'pro') then
      raise exception
        'NIPANZE_MAX_REQUESTS: You have reached your limit of % active requests. Close an existing request to create another.',
        v_limit using errcode = 'P0002';
    end if;
    raise exception 'NIPANZE_MAX_REQUESTS: You have % of % active requests.',
      v_active, v_limit using errcode = 'P0002';
  end if;
  return new;
end;
$$;

create or replace function private.enforce_plan_active_request_limit()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user_id uuid;
  v_country text;
  v_limit integer;
  v_active integer;
begin
  if tg_table_name = 'loan_requests' then
    v_user_id := new.borrower_id;
  elsif tg_table_name = 'forex_requests' then
    v_user_id := new.requester_id;
  elsif tg_table_name = 'needs_requests' then
    if coalesce(new.request_type, 'general') in ('loan', 'forex') then
      return new;
    end if;
    v_user_id := new.requester_id;
  else
    raise exception 'Unsupported request table: %', tg_table_name;
  end if;

  if auth.uid() is not null and auth.uid() is distinct from v_user_id then
    raise exception 'A request can only be created for the authenticated account.'
      using errcode = '42501';
  end if;
  if new.status::text <> 'active'
     or (tg_op = 'UPDATE' and old.status::text = 'active') then
    return new;
  end if;
  if private.active_usage_plan(v_user_id) = 'free' then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));
  v_country := new.country;

  select setting_value::integer into v_limit
  from public.system_settings
  where setting_key = 'max_active_requests_' ||
      case private.active_usage_plan(v_user_id)
        when 'provider' then 'lender'
        else private.active_usage_plan(v_user_id)
      end
    and (country = v_country or country is null)
  order by country nulls last
  limit 1;
  v_limit := coalesce(v_limit, case private.active_usage_plan(v_user_id)
    when 'provider' then 8
    when 'pro' then 20
  end);

  v_active := private.active_request_count(v_user_id);
  if v_active >= v_limit then
    raise exception
      'NIPANZE_MAX_REQUESTS: You have reached your limit of % active requests. Close an existing request to create another.',
      v_limit using errcode = 'P0002';
  end if;
  return new;
end;
$$;
revoke all on function private.enforce_plan_active_request_limit()
  from public, anon, authenticated;

drop trigger if exists trg_0_provider_active_request_limit
  on public.loan_requests;
create trigger trg_0_provider_active_request_limit
  before insert or update of status on public.loan_requests
  for each row execute function private.enforce_plan_active_request_limit();

drop trigger if exists trg_0_provider_active_request_limit
  on public.forex_requests;
create trigger trg_0_provider_active_request_limit
  before insert or update of status on public.forex_requests
  for each row execute function private.enforce_plan_active_request_limit();

drop trigger if exists trg_0_provider_active_request_limit
  on public.needs_requests;
create trigger trg_0_provider_active_request_limit
  before insert or update of status on public.needs_requests
  for each row execute function private.enforce_plan_active_request_limit();

create or replace function public.trg_fn_max_concurrent_forex_requests()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_active_count integer;
  v_max integer;
begin
  if private.active_usage_plan(new.requester_id) in ('provider', 'pro') then
    return new;
  end if;

  select setting_value::integer into v_max
  from public.system_settings
  where setting_key = 'max_concurrent_forex_requests'
    and country is null
  limit 1;

  select count(*) into v_active_count
  from public.forex_requests
  where requester_id = new.requester_id
    and status = 'active';

  if v_active_count >= coalesce(v_max, 0) then
    raise exception
      'NIPANZE_MAX_FOREX_REQUESTS: You have reached the maximum of % active forex listings.',
      coalesce(v_max, 0) using errcode = 'P0102';
  end if;
  return new;
end;
$$;

create or replace function private.enforce_provider_active_response_limit()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user_id uuid;
  v_country text;
  v_plan text;
  v_limit integer;
  v_response_limit text;
begin
  if tg_table_name = 'loan_offers' then
    v_user_id := new.lender_id;
  elsif tg_table_name = 'forex_offers' then
    v_user_id := new.offer_maker_id;
  elsif tg_table_name = 'need_offers' then
    v_user_id := new.offer_maker_id;
  else
    raise exception 'Unsupported offer table: %', tg_table_name;
  end if;

  if auth.uid() is not null and auth.uid() is distinct from v_user_id then
    raise exception 'An offer can only be submitted by the authenticated provider.'
      using errcode = '42501';
  end if;

  v_plan := private.active_usage_plan(v_user_id);
  if v_plan = 'pro' then
    return new;
  elsif v_plan = 'free' then
    if private.provider_plan_has_expired(v_user_id) then
      raise exception
        'NIPANZE_PROVIDER_PLAN_EXPIRED: Your Provider Plan has expired. Renew to continue making new offers. Your existing activities remain accessible.'
        using errcode = 'P0204';
    end if;
    if private.pro_membership_has_expired(v_user_id) then
      raise exception
        'NIPANZE_PRO_PLAN_EXPIRED: Your Pro membership has expired. Renew to continue making new offers. Your existing activities remain accessible.'
        using errcode = 'P0204';
    end if;
    raise exception
      'NIPANZE_SUBSCRIPTION_REQUIRED: An active Provider Plan or Pro membership is required to make offers.'
      using errcode = 'P0204';
  end if;

  if new.status::text <> 'pending' then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

  select profile.country into v_country
  from public.profiles profile
  where profile.id = v_user_id;

  if v_plan = 'provider' then
    select setting_value::integer into v_limit
    from public.system_settings
    where setting_key = 'max_active_responses_lender'
      and (country = v_country or country is null)
    order by country nulls last
    limit 1;
    v_limit := coalesce(v_limit, 10);
  else
    select setting_value into v_response_limit
    from public.system_settings
    where setting_key = 'max_active_responses_pro'
      and (country = v_country or country is null)
    order by country nulls last
    limit 1;

    if lower(coalesce(v_response_limit, 'unlimited')) = 'unlimited' then
      return new;
    end if;
    if coalesce(v_response_limit, '') !~ '^[0-9]+$' then
      raise exception 'Invalid Pro active-response limit configuration.'
        using errcode = '22023';
    end if;
    v_limit := v_response_limit::integer;
  end if;

  if v_limit is null or v_limit < 0 then
    raise exception 'Active-response limit configuration must be zero or greater.'
      using errcode = '22023';
  end if;

  if private.active_response_count(v_user_id) >= v_limit then
    raise exception
      'NIPANZE_MAX_RESPONSES: You have reached your limit of % active responses. Close an existing response to make another offer.',
      v_limit using errcode = 'P0002';
  end if;
  return new;
end;
$$;
revoke all on function private.enforce_provider_active_response_limit()
  from public, anon, authenticated;

drop trigger if exists trg_0_provider_usage_limit on public.loan_offers;
create trigger trg_0_provider_usage_limit
  before insert on public.loan_offers
  for each row execute function private.enforce_provider_active_response_limit();

drop trigger if exists trg_0_provider_usage_limit on public.forex_offers;
create trigger trg_0_provider_usage_limit
  before insert on public.forex_offers
  for each row execute function private.enforce_provider_active_response_limit();

drop trigger if exists trg_1_provider_usage_limit on public.need_offers;
create trigger trg_1_provider_usage_limit
  before insert on public.need_offers
  for each row execute function private.enforce_provider_active_response_limit();

create or replace function private.require_active_provider_plan_for_offer()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is null or new.offer_maker_id is distinct from auth.uid() then
    raise exception 'An offer can only be submitted by the authenticated provider.'
      using errcode = '42501';
  end if;
  if not private.provider_or_pro_plan_is_active(auth.uid()) then
    if private.provider_plan_has_expired(auth.uid()) then
      raise exception
        'NIPANZE_PROVIDER_PLAN_EXPIRED: Your Provider Plan has expired. Renew to continue making new offers. Your existing activities remain accessible.'
        using errcode = 'P0204';
    end if;
    if private.pro_membership_has_expired(auth.uid()) then
      raise exception
        'NIPANZE_PRO_PLAN_EXPIRED: Your Pro membership has expired. Renew to continue making new offers. Your existing activities remain accessible.'
        using errcode = 'P0204';
    end if;
    raise exception
      'NIPANZE_SUBSCRIPTION_REQUIRED: An active Provider Plan or Pro membership is required to make offers.'
      using errcode = 'P0204';
  end if;
  return new;
end;
$$;
revoke all on function private.require_active_provider_plan_for_offer()
  from public, anon, authenticated;

create or replace function public.trg_fn_limit_active_need_responses()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if new.status <> 'pending'
     or (tg_op = 'UPDATE' and old.status = 'pending') then
    return new;
  end if;
  if private.provider_or_pro_plan_is_active(new.offer_maker_id) then
    return new;
  end if;
  if private.provider_plan_has_expired(new.offer_maker_id) then
    raise exception
      'NIPANZE_PROVIDER_PLAN_EXPIRED: Your Provider Plan has expired. Renew to continue making new offers. Your existing activities remain accessible.'
      using errcode = 'P0204';
  end if;
  if private.pro_membership_has_expired(new.offer_maker_id) then
    raise exception
      'NIPANZE_PRO_PLAN_EXPIRED: Your Pro membership has expired. Renew to continue making new offers. Your existing activities remain accessible.'
      using errcode = 'P0204';
  end if;
  raise exception
    'NIPANZE_SUBSCRIPTION_REQUIRED: An active Provider Plan or Pro membership is required to make offers.'
    using errcode = 'P0204';
end;
$$;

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
  if p_duration_type not in ('daily', 'weekly', 'monthly') then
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

  select duration_days into v_days
  from public.provider_plan_options
  where country_code = p_country_code
    and duration_type = p_duration_type
  for update;

  v_days := coalesce(v_days, case p_duration_type
    when 'daily' then 1
    when 'weekly' then 7
    when 'monthly' then 30
  end);

  insert into public.provider_plan_options (
    country_code, currency_code, duration_type, duration_days,
    price_minor_units, enabled, updated_at, updated_by
  )
  select country.code, country.currency_code, p_duration_type, v_days,
         p_price_minor_units, p_enabled, now(), auth.uid()
  from public.countries country
  where country.code = p_country_code
  on conflict (country_code, duration_type) do update
  set duration_days = excluded.duration_days,
      price_minor_units = excluded.price_minor_units,
      enabled = excluded.enabled,
      currency_code = excluded.currency_code,
      updated_at = now(),
      updated_by = auth.uid();

  if not found then
    raise exception 'Country not found.' using errcode = 'P0002';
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

create or replace function public.admin_set_provider_plan_duration(
  p_country_code text,
  p_duration_type text,
  p_duration_days integer
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_option public.provider_plan_options%rowtype;
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.'
      using errcode = '42501';
  end if;
  if p_duration_type not in ('daily', 'weekly', 'monthly') then
    raise exception 'Invalid Provider Plan duration.'
      using errcode = '22023';
  end if;
  if p_duration_days is null or p_duration_days <= 0 then
    raise exception 'Provider Plan duration must be at least one day.'
      using errcode = '22023';
  end if;

  update public.provider_plan_options
  set duration_days = p_duration_days,
      updated_at = now(),
      updated_by = auth.uid()
  where country_code = p_country_code
    and duration_type = p_duration_type
  returning * into v_option;

  if not found then
    raise exception 'Provider Plan option not found for this country and duration.'
      using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'country_code', v_option.country_code,
    'duration_type', v_option.duration_type,
    'duration_days', v_option.duration_days
  );
end;
$$;
revoke all on function public.admin_set_provider_plan_duration(text, text, integer)
  from public, anon;
grant execute on function public.admin_set_provider_plan_duration(text, text, integer)
  to authenticated;

create or replace function public.admin_set_pro_membership_duration(
  p_country_code text,
  p_duration_days integer
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_option public.pro_membership_options%rowtype;
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.'
      using errcode = '42501';
  end if;
  if p_duration_days is null or p_duration_days <= 0 then
    raise exception 'Pro membership duration must be at least one day.'
      using errcode = '22023';
  end if;

  update public.pro_membership_options
  set duration_days = p_duration_days,
      updated_at = now(),
      updated_by = auth.uid()
  where country_code = p_country_code
  returning * into v_option;

  if not found then
    raise exception 'Pro membership option not found for this country.'
      using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'country_code', v_option.country_code,
    'duration_days', v_option.duration_days
  );
end;
$$;
revoke all on function public.admin_set_pro_membership_duration(text, integer)
  from public, anon;
grant execute on function public.admin_set_pro_membership_duration(text, integer)
  to authenticated;

alter table public.provider_plan_payments
  alter column duration_days set not null;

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
        'duration_type', v_payment.duration_type,
        'duration_days', v_payment.duration_days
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
      'duration_type', v_payment.duration_type,
      'duration_days', v_payment.duration_days
    );
  end if;

  insert into public.provider_plan_payments (
    user_id, duration_type, duration_days, amount_minor_units,
    currency_code, provider_tx_ref
  ) values (
    v_user, p_duration_type, v_option.duration_days,
    v_option.price_minor_units, v_option.currency_code, p_tx_ref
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
    'duration_type', v_payment.duration_type,
    'duration_days', v_payment.duration_days
  );
end;
$$;
revoke all on function public.create_provider_plan_payment(text, text)
  from public, anon;
grant execute on function public.create_provider_plan_payment(text, text)
  to authenticated;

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
  v_start timestamptz;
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

  perform pg_advisory_xact_lock(
    hashtextextended(v_payment.user_id::text, 846205)
  );
  v_start := clock_timestamp();
  v_days := v_payment.duration_days;

  update public.pro_memberships
  set status = 'cancelled',
      updated_at = now()
  where user_id = v_payment.user_id
    and status = 'active';

  select * into v_subscription
  from public.subscriptions
  where user_id = v_payment.user_id
    and status = 'active'
    and plan = 'provider'
  order by expires_at desc nulls last
  for update;

  if found then
    if v_subscription.expires_at is not null
       and v_subscription.expires_at > v_start then
      v_renewal := true;
      v_start := v_subscription.started_at;
      v_expires := v_subscription.expires_at + make_interval(days => v_days);
    else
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
          started_at = coalesce(
            public.pro_memberships.started_at, excluded.started_at
          ),
          expires_at = case
            when public.pro_memberships.expires_at is null then excluded.expires_at
            when excluded.expires_at is null then public.pro_memberships.expires_at
            else greatest(public.pro_memberships.expires_at, excluded.expires_at)
          end,
          payment_tx_ref = coalesce(
            excluded.payment_tx_ref, public.pro_memberships.payment_tx_ref
          ),
          updated_at = now();

      update public.subscriptions
      set status = 'expired',
          updated_at = now()
      where id = v_free_or_legacy.id;
    elsif found then
      v_subscription := v_free_or_legacy;
    end if;
    v_expires := v_start + make_interval(days => v_days);
  end if;

  v_event := jsonb_build_object(
    'event', case when v_renewal then 'renewal' else 'purchase' end,
    'duration_type', v_payment.duration_type,
    'duration_days', v_days,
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
    'duration_type', v_payment.duration_type,
    'duration_days', v_days
  );
end;
$$;
revoke all on function public.confirm_provider_plan_payment(text, text)
  from public, anon, authenticated;
grant execute on function public.confirm_provider_plan_payment(text, text)
  to service_role;

notify pgrst, 'reload schema';
commit;
