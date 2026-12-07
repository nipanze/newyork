-- Forex request posting does not require identity KYC. Phone verification is
-- required for all accounts; additional identity verification is reserved for
-- Service Providers.

begin;

drop trigger if exists trg_enforce_forex_request_identity on public.forex_requests;
drop function if exists private.trg_enforce_forex_request_identity();

-- Apply the standard request limit regardless of identity KYC status.
create or replace function public.trg_fn_max_concurrent_forex_requests()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_active_count integer;
  v_max integer;
begin
  select setting_value::integer into v_max
  from public.system_settings
  where setting_key = 'max_concurrent_forex_requests'
    and country is null
  order by country nulls last
  limit 1;

  select count(*) into v_active_count
  from public.forex_requests
  where requester_id = new.requester_id and status = 'active';

  if v_active_count >= coalesce(v_max, 0) then
    raise exception 'NIPANZE_MAX_FOREX_REQUESTS: You have reached the maximum of % active forex listings.', coalesce(v_max, 0)
      using errcode = 'P0102';
  end if;

  return new;
end;
$$;

commit;
