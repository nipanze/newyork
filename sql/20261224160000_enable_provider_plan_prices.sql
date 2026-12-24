-- Enable Provider Plan durations in Supabase using the existing monthly
-- Provider price as the source of truth:
-- daily = 10%, weekly = 30%, monthly = 100%.
-- Daily and weekly amounts are rounded up to the nearest whole currency unit.
--
-- Run after the Provider monetisation migrations. Existing non-zero or enabled
-- options are preserved so this can safely be pasted into the cloud SQL editor.

begin;

with configured_monthly_prices as (
  select
    c.code as country_code,
    c.currency_code,
    coalesce(
      nullif(sp.price_minor_units, 0),
      case c.code
        when 'NG' then 2900
        when 'ZA' then 99
        when 'EG' then 199
        else null
      end
    )::bigint as monthly_price
  from public.countries c
  left join public.subscription_prices sp
    on sp.country_code = c.code
   and sp.plan::text = 'provider'
  where coalesce(
    nullif(sp.price_minor_units, 0),
    case c.code
      when 'NG' then 2900
      when 'ZA' then 99
      when 'EG' then 199
      else null
    end
  ) > 0
),
provider_durations as (
  select
    configured.country_code,
    configured.currency_code,
    duration.duration_type,
    duration.duration_days,
    duration.price_minor_units
  from configured_monthly_prices configured
  cross join lateral (
    values
      ('daily'::text, 1, greatest(1, ceil(configured.monthly_price * 0.10)::bigint)),
      ('weekly'::text, 7, greatest(1, ceil(configured.monthly_price * 0.30)::bigint)),
      ('monthly'::text, 30, configured.monthly_price)
  ) as duration(duration_type, duration_days, price_minor_units)
)
insert into public.provider_plan_options (
  country_code,
  currency_code,
  duration_type,
  duration_days,
  price_minor_units,
  enabled,
  updated_at
)
select
  country_code,
  currency_code,
  duration_type,
  duration_days,
  price_minor_units,
  true,
  now()
from provider_durations
on conflict (country_code, duration_type) do update
set currency_code = excluded.currency_code,
    duration_days = excluded.duration_days,
    price_minor_units = excluded.price_minor_units,
    enabled = true,
    updated_at = now()
where public.provider_plan_options.price_minor_units = 0
  and not public.provider_plan_options.enabled;

commit;
