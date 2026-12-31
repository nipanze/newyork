-- Keep Individual and Business / Organisation setup drafts separate.
begin;

create schema if not exists private;

create table if not exists public.provider_service_registration_drafts (
  user_id uuid not null references auth.users(id) on delete cascade,
  category_slug text not null,
  identity_type text not null default 'company'
    check (identity_type in ('individual', 'company')),
  draft jsonb not null check (
    jsonb_typeof(draft) = 'object'
    and pg_column_size(draft) <= 65536
  ),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '7 days'),
  primary key (user_id, category_slug, identity_type)
);

alter table public.provider_service_registration_drafts
  add column if not exists identity_type text not null default 'company';

alter table public.provider_service_registration_drafts
  drop constraint if exists provider_service_registration_drafts_pkey;
alter table public.provider_service_registration_drafts
  add constraint provider_service_registration_drafts_pkey
  primary key (user_id, category_slug, identity_type);
alter table public.provider_service_registration_drafts
  drop constraint if exists provider_service_registration_drafts_identity_type_check;
alter table public.provider_service_registration_drafts
  add constraint provider_service_registration_drafts_identity_type_check
  check (identity_type in ('individual', 'company'));

create index if not exists provider_service_registration_drafts_expires_at_idx
  on public.provider_service_registration_drafts (expires_at);

alter table public.provider_service_registration_drafts enable row level security;

drop policy if exists "company registration drafts: owner read"
  on public.provider_service_registration_drafts;
drop policy if exists "company registration drafts: owner insert"
  on public.provider_service_registration_drafts;
drop policy if exists "company registration drafts: owner update"
  on public.provider_service_registration_drafts;
drop policy if exists "company registration drafts: owner delete"
  on public.provider_service_registration_drafts;

drop policy if exists "provider registration drafts: owner read"
  on public.provider_service_registration_drafts;
create policy "provider registration drafts: owner read"
  on public.provider_service_registration_drafts
  for select to authenticated
  using (user_id = auth.uid() and expires_at > now());

drop policy if exists "provider registration drafts: owner insert"
  on public.provider_service_registration_drafts;
create policy "provider registration drafts: owner insert"
  on public.provider_service_registration_drafts
  for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists "provider registration drafts: owner update"
  on public.provider_service_registration_drafts;
create policy "provider registration drafts: owner update"
  on public.provider_service_registration_drafts
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid() and expires_at > now());

drop policy if exists "provider registration drafts: owner delete"
  on public.provider_service_registration_drafts;
create policy "provider registration drafts: owner delete"
  on public.provider_service_registration_drafts
  for delete to authenticated
  using (user_id = auth.uid());

create or replace function private.stamp_provider_service_registration_draft()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is not null and new.user_id is distinct from auth.uid() then
    raise exception 'Provider registration drafts must belong to the authenticated user.'
      using errcode = '42501';
  end if;

  if new.identity_type not in ('individual', 'company') then
    raise exception 'Provider registration draft identity is invalid.'
      using errcode = '22023';
  end if;

  if tg_op = 'UPDATE' then
    if new.user_id is distinct from old.user_id
       or new.category_slug is distinct from old.category_slug
       or new.identity_type is distinct from old.identity_type then
      raise exception 'Provider registration draft ownership, category, and identity cannot change.'
        using errcode = '42501';
    end if;
    new.created_at := old.created_at;
  else
    new.created_at := statement_timestamp();
  end if;

  new.updated_at := statement_timestamp();
  new.expires_at := new.updated_at + interval '7 days';
  return new;
end;
$$;

drop trigger if exists stamp_provider_service_registration_draft
  on public.provider_service_registration_drafts;
create trigger stamp_provider_service_registration_draft
  before insert or update on public.provider_service_registration_drafts
  for each row
  execute function private.stamp_provider_service_registration_draft();

revoke all on public.provider_service_registration_drafts from public, anon;
grant select, insert, update, delete
  on public.provider_service_registration_drafts to authenticated;
revoke all on function private.stamp_provider_service_registration_draft()
  from public, anon, authenticated;

commit;

-- Explicit identity switches may consume the account-owned destination draft.
-- Keep this overload's final argument required so four-argument calls resolve
-- to the existing RPC rather than becoming ambiguous with this overload.
begin;

drop function if exists public.switch_provider_identity(
  text, text, jsonb, boolean, jsonb
);

create function public.switch_provider_identity(
  p_category_slug text,
  p_to_identity text,
  p_presentation jsonb,
  p_confirm boolean,
  p_setup_draft jsonb
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  if p_confirm is distinct from true then
    raise exception 'Explicit confirmation is required to switch provider identity.'
      using errcode = 'P0216';
  end if;
  return public.switch_provider_identity(
    p_category_slug,
    p_to_identity,
    coalesce(p_presentation, '{}'::jsonb),
    true
  );
end;
$$;

revoke all on function public.switch_provider_identity(text,text,jsonb,boolean,jsonb)
  from public, anon;
grant execute on function public.switch_provider_identity(text,text,jsonb,boolean,jsonb)
  to authenticated;

notify pgrst, 'reload schema';
commit;
