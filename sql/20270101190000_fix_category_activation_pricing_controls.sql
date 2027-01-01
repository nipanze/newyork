begin;

-- Disabled tiers can still have country-specific prices prepared for later use.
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
  where tier_code = p_tier_code;
  if not found then
    raise exception 'Activation tier not found.' using errcode = 'P0002';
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

commit;
