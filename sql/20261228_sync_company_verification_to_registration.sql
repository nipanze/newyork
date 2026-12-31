-- Standalone patch: keep provider_category_registrations.verification_status
-- in sync with approved/rejected company documents in
-- public.provider_company_verification_submissions.
--
-- Fixes the mismatch where an admin approves all required company documents
-- (showing "Verified" on Provider Services), while Step 4 still reads a stale
-- "pending" verification_status from provider_category_registrations.

create or replace function private.sync_company_verification_to_registration(
  p_user_id uuid,
  p_category_slug text
) returns void
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_has_pending boolean;
  v_has_rejected boolean;
  v_has_approved_registration boolean;
  v_has_approved_licence boolean;
  v_reject_reason text;
begin
  if p_user_id is null or nullif(btrim(p_category_slug), '') is null then
    return;
  end if;

  select
    bool_or(status = 'pending'),
    bool_or(status = 'rejected'),
    bool_or(document_type = 'business_registration' and status = 'approved'),
    bool_or(document_type = 'business_licence' and status = 'approved'),
    (
      select d.reject_reason
      from public.provider_company_verification_submissions d
      where d.user_id = p_user_id
        and d.category_slug = p_category_slug
        and d.status = 'rejected'
        and nullif(btrim(d.reject_reason), '') is not null
      order by d.reviewed_at desc nulls last, d.updated_at desc nulls last
      limit 1
    )
  into
    v_has_pending,
    v_has_rejected,
    v_has_approved_registration,
    v_has_approved_licence,
    v_reject_reason
  from public.provider_company_verification_submissions
  where user_id = p_user_id
    and category_slug = p_category_slug;

  if coalesce(v_has_rejected, false) then
    update public.provider_category_registrations
    set verification_status = 'rejected',
        verification_reason = v_reject_reason,
        status = case
          when activation_status in ('active', 'suspended', 'payment_confirmed')
            then status
          else 'verification_rejected'
        end,
        reviewed_at = coalesce(reviewed_at, now()),
        updated_at = now()
    where user_id = p_user_id
      and category_slug = p_category_slug
      and identity_type = 'company'
      and activation_status not in ('active', 'suspended');
  elsif not coalesce(v_has_pending, false)
    and coalesce(v_has_approved_registration, false)
    and coalesce(v_has_approved_licence, false) then
    update public.provider_category_registrations
    set verification_status = 'approved',
        verification_reason = null,
        status = case
          when activation_status in ('active', 'suspended', 'payment_confirmed')
            then status
          else 'verification_approved'
        end,
        reviewed_at = now(),
        updated_at = now()
    where user_id = p_user_id
      and category_slug = p_category_slug
      and identity_type = 'company'
      and (verification_status is distinct from 'approved' or status = 'draft');
  end if;
end;
$$;

create or replace function private.trg_sync_company_verification_to_registration()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  perform private.sync_company_verification_to_registration(
    new.user_id,
    new.category_slug
  );
  return new;
end;
$$;

drop trigger if exists trg_sync_company_verification_to_registration
  on public.provider_company_verification_submissions;

create trigger trg_sync_company_verification_to_registration
after insert or update of status, reject_reason
on public.provider_company_verification_submissions
for each row
execute function private.trg_sync_company_verification_to_registration();

-- Backfill existing company registrations whose documents are already decided.
do $$
declare
  v_pair record;
begin
  for v_pair in
    select distinct user_id, category_slug
    from public.provider_company_verification_submissions
  loop
    perform private.sync_company_verification_to_registration(
      v_pair.user_id,
      v_pair.category_slug
    );
  end loop;
end;
$$;
