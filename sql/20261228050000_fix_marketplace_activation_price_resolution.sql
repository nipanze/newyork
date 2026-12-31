begin;

-- An active category override is a complete price for that category and
-- market. It must not depend on the underlying tier price being active.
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
    coalesce(price.currency_symbol, case country.code
      when 'UG' then 'USh'
      when 'KE' then 'KSh'
      when 'TZ' then 'TSh'
      when 'RW' then 'RWF'
      when 'NG' then '₦'
      when 'ZA' then 'R'
      when 'EG' then 'E£'
      else country.currency_code
    end),
    case when override.active
      then override.activation_amount_minor_units
      else price.activation_amount_minor_units
    end,
    tier.active
      and category.is_active
      and country.code is not null
      and case when override.active
        then override.activation_amount_minor_units > 0
        else price.active
          and price.currency_code = country.currency_code
          and price.activation_amount_minor_units > 0
      end,
    coalesce(override.active, false)
  from public.need_categories category
  join public.marketplace_activation_tiers tier
    on tier.tier_code = category.verification_tier
  left join public.countries country
    on country.code = upper(coalesce(nullif(btrim(p_country_code), ''), 'UG'))
    or upper(country.name) = upper(coalesce(nullif(btrim(p_country_code), ''), 'UG'))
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

-- Restore default rows if a previous migration/import left a market without
-- tier prices. Existing nonzero admin-configured amounts and active flags are
-- preserved.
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
on conflict (tier_id, country_code) do update
set activation_amount_minor_units = excluded.activation_amount_minor_units,
    currency_code = excluded.currency_code,
    currency_symbol = excluded.currency_symbol,
    active = true,
    updated_at = now()
where public.marketplace_activation_prices.activation_amount_minor_units <= 0;

commit;
