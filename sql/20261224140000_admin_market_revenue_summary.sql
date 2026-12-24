begin;

create or replace function public.admin_market_revenue_summary()
returns table (
  country_code text,
  currency_code text,
  revenue_minor_units numeric,
  successful_transaction_count bigint
)
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
as $$
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.'
      using errcode = '42501';
  end if;

  return query
  select
    country.code,
    country.currency_code,
    coalesce(sum(transaction.amount), 0)::numeric,
    count(transaction.id)
  from public.countries country
  left join public.transactions transaction
    on transaction.country = country.code
   and transaction.status = 'successful'
  group by country.code, country.currency_code
  order by country.code;
end;
$$;

revoke all on function public.admin_market_revenue_summary()
  from public, anon;
grant execute on function public.admin_market_revenue_summary()
  to authenticated;

commit;
