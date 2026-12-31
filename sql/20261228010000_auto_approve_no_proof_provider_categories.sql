begin;

create or replace function private.auto_approve_no_proof_provider_category_registration()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  if new.identity_type <> 'individual'
     or new.status <> 'registration_submitted'
     or new.verification_status <> 'pending'
     or old.status not in (
       'draft',
       'verification_changes_required',
       'verification_rejected'
     )
     or coalesce(cardinality(new.service_slugs), 0) = 0 then
    return new;
  end if;

  if not exists (
    select 1
    from unnest(new.service_slugs) selected(slug)
    join public.need_capabilities capability
      on capability.slug = selected.slug
     and capability.category_slug = new.category_slug
     and capability.capability_type = 'work'
     and capability.is_active
  ) then
    return new;
  end if;

  if exists (
    select 1
    from unnest(new.service_slugs) selected(slug)
    left join public.need_capabilities capability
      on capability.slug = selected.slug
     and capability.category_slug = new.category_slug
     and capability.is_active
    left join public.capability_roles role
      on role.capability_slug = capability.slug
     and role.category_slug = new.category_slug
    where capability.slug is null
       or capability.verification_policy = 'required_proof'
       or exists (
         select 1
         from public.role_qualifications qualification
         where qualification.role_slug = role.slug
           and qualification.is_required_proof
       )
  ) then
    return new;
  end if;

  new.status := 'verification_approved';
  new.verification_status := 'approved';
  new.verification_reason := null;
  new.reviewed_by := null;
  new.reviewed_at := now();
  return new;
end;
$$;

revoke all on function private.auto_approve_no_proof_provider_category_registration()
  from public, anon, authenticated;

drop trigger if exists provider_category_registration_auto_approve_no_proof
  on public.provider_category_registrations;
create trigger provider_category_registration_auto_approve_no_proof
  before update of status, service_slugs
  on public.provider_category_registrations
  for each row
  execute function private.auto_approve_no_proof_provider_category_registration();

commit;
