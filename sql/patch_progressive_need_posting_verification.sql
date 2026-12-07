-- Allow phone-verified users to post ordinary Needs without identity KYC.
-- Loans and Forex keep their existing identity-verification requirements.
-- Apply after the central verification schema and Needs request tables exist.
-- Safe to rerun.

begin;

-- The central RPC is also used by the client gate. Set the ordinary Needs
-- posting rule explicitly, including the phone requirement enforced at signup.
insert into public.verification_requirements (
  scope_type,
  scope_id,
  provider_type,
  identity_required,
  phone_required,
  provider_verification_required,
  evidence_requirements,
  required_evidence,
  is_active
)
values (
  'activity',
  'need_request',
  'both',
  false,
  true,
  false,
  '[]'::jsonb,
  array[]::text[],
  true
)
on conflict (scope_type, scope_id, provider_type) do update set
  identity_required = false,
  phone_required = true,
  provider_verification_required = false,
  is_active = true,
  updated_at = now();

-- Remove the legacy blanket KYC trigger from Needs and replace it with the
-- phone check already satisfied by users who complete phone verification
-- during registration. Keep this server-side check for direct API writes.
drop trigger if exists trg_enforce_need_request_identity on public.needs_requests;

create or replace function private.trg_require_phone_verified_need_request()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  if new.requester_id is null or not exists (
    select 1
    from public.profiles p
    where p.id = new.requester_id
      and p.phone_verified_at is not null
  ) then
    raise exception 'Phone verification required before posting a request.'
      using errcode = 'P0213';
  end if;
  return new;
end;
$$;

revoke all on function private.trg_require_phone_verified_need_request() from public, anon, authenticated;

drop trigger if exists trg_require_phone_verified_need_request on public.needs_requests;
create trigger trg_require_phone_verified_need_request
  before insert on public.needs_requests
  for each row execute function private.trg_require_phone_verified_need_request();

commit;
