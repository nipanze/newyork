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

  -- Approve when at least one selected active individual work capability
  -- does not require proof (so mixed selections can proceed to Step 4
  -- activation pricing while proof-required roles remain under review).
  if not exists (
    select 1
    from unnest(new.service_slugs) selected(slug)
    join public.need_capabilities capability
      on capability.slug = selected.slug
     and capability.category_slug = new.category_slug
     and capability.capability_type = 'work'
     and capability.is_active
    where coalesce(capability.verification_policy, '') <> 'required_proof'
      and not exists (
        select 1
        from public.capability_roles role
        join public.role_qualifications qualification
          on qualification.role_slug = role.slug
        where role.capability_slug = capability.slug
          and role.category_slug = new.category_slug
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

commit;
