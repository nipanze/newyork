begin;

-- Grandfather only categories with an approved registration or explicit,
-- currently approved provider evidence. Pending/rejected registrations and
-- administrator suspensions are never changed.
-- Wrap the temporary table creation, preflight notice, and backfill updates
-- in a single DO block so they always execute on one connection in the
-- Supabase SQL Editor (no risk of pooled connections dropping pg_temp).
do $$
declare
  v_summary record;
begin
  drop table if exists pg_temp.verified_provider_categories;

  create temporary table verified_provider_categories
  on commit drop
  as
with verified_evidence as (
  select
    registration.user_id,
    registration.category_slug,
    registration.identity_type,
    coalesce(registration.reviewed_at, registration.updated_at,
      registration.created_at) as verified_at
  from public.provider_category_registrations registration
  where registration.verification_status = 'approved'
    and registration.status <> 'draft'
    and registration.activation_status <> 'suspended'

  union all

  select
    capability.user_id,
    selected.category_slug,
    coalesce(
      capability.identity_type,
      category_profile.provider_type,
      'individual'
    ) as identity_type,
    capability.verified_at
  from public.provider_capabilities capability
  join public.need_capabilities selected
    on selected.slug = capability.capability_slug
  left join public.provider_category_profiles category_profile
    on category_profile.user_id = capability.user_id
   and category_profile.category_slug = selected.category_slug
  where capability.verification_level = 'provider_verified'
    and capability.verified_at is not null
    and not exists (
      select 1
      from public.provider_category_registrations registration
      where registration.user_id = capability.user_id
        and registration.category_slug = selected.category_slug
        and registration.identity_type = coalesce(
          capability.identity_type,
          category_profile.provider_type,
          'individual'
        )
        and (
          registration.status = 'draft'
          or
          registration.verification_status <> 'approved'
          or registration.activation_status = 'suspended'
        )
    )

  union all

  select
    submission.user_id,
    submission.category_slug,
    'company',
    min(coalesce(submission.reviewed_at, submission.updated_at))
  from public.provider_company_verification_submissions submission
  where submission.status = 'approved'
    and submission.document_type = 'business_registration'
    and exists (
      select 1
      from public.provider_company_verification_submissions licence
      where licence.user_id = submission.user_id
        and licence.category_slug = submission.category_slug
        and licence.document_type = 'business_licence'
        and licence.status = 'approved'
    )
    and not exists (
      select 1
      from public.provider_category_registrations registration
      where registration.user_id = submission.user_id
        and registration.category_slug = submission.category_slug
        and registration.identity_type = 'company'
        and (
          registration.status = 'draft'
          or
          registration.verification_status <> 'approved'
          or registration.activation_status = 'suspended'
        )
    )
  group by submission.user_id, submission.category_slug

  union all

  select
    capability.user_id,
    selected.category_slug,
    coalesce(
      capability.identity_type,
      category_profile.provider_type,
      'individual'
    ) as identity_type,
    min(claim.reviewed_at)
  from public.provider_role_qualification_claims claim
  join public.provider_capabilities capability
    on capability.id = claim.provider_capability_id
  join public.need_capabilities selected
    on selected.slug = capability.capability_slug
  left join public.provider_category_profiles category_profile
    on category_profile.user_id = capability.user_id
   and category_profile.category_slug = selected.category_slug
  where claim.is_claimed
    and claim.status = 'verified'
    and (claim.expires_at is null or claim.expires_at > now())
    and not exists (
      select 1
      from public.provider_category_registrations registration
      where registration.user_id = capability.user_id
        and registration.category_slug = selected.category_slug
        and registration.identity_type = coalesce(
          capability.identity_type,
          category_profile.provider_type,
          'individual'
        )
        and (
          registration.status = 'draft'
          or
          registration.verification_status <> 'approved'
          or registration.activation_status = 'suspended'
        )
    )
  group by
    capability.user_id,
    selected.category_slug,
    coalesce(
      capability.identity_type,
      category_profile.provider_type,
      'individual'
    )
)
select
  evidence.user_id,
  evidence.category_slug,
  evidence.identity_type,
  upper(coalesce(category.verification_tier, 'B')) as tier,
  min(coalesce(evidence.verified_at, now())) as activated_at
from verified_evidence evidence
join public.need_categories category
  on category.slug = evidence.category_slug
where evidence.identity_type in ('individual', 'company')
  and upper(coalesce(category.verification_tier, 'B')) in ('A', 'B', 'C')
group by
  evidence.user_id,
  evidence.category_slug,
  evidence.identity_type,
  upper(coalesce(category.verification_tier, 'B'));

  for v_summary in
    select category_slug, identity_type, count(*) as provider_count
    from pg_temp.verified_provider_categories
    group by category_slug, identity_type
    order by category_slug, identity_type
  loop
    raise notice 'Verified category preflight: % / % (% provider accounts)',
      v_summary.category_slug, v_summary.identity_type, v_summary.provider_count;
  end loop;

insert into public.provider_category_activations (
  user_id,
  category_slug,
  identity_type,
  tier,
  points_cost,
  activated_at
)
select
  verified.user_id,
  verified.category_slug,
  verified.identity_type,
  verified.tier,
  0,
  verified.activated_at
from pg_temp.verified_provider_categories verified
on conflict (user_id, category_slug, identity_type) do nothing;

update public.provider_category_registrations registration
set activation_status = 'active',
    status = 'activation_active',
    activation_active_at = coalesce(registration.activation_active_at, now()),
    updated_at = now()
from pg_temp.verified_provider_categories verified
where registration.user_id = verified.user_id
  and registration.category_slug = verified.category_slug
  and registration.identity_type = verified.identity_type
  and registration.verification_status = 'approved'
  and registration.activation_status <> 'suspended';

-- A verified category was already entitled to operate; reflect that in its
-- capabilities without changing verification decisions, hidden state, or
-- administrator/user suspensions.
update public.provider_capabilities capability
set is_active = true,
    activation_status = 'active',
    activated_at = coalesce(capability.activated_at, verified.activated_at),
    deactivated_at = null,
    deactivation_reason = null,
    activation_updated_at = now()
from public.need_capabilities selected,
     pg_temp.verified_provider_categories verified
where selected.slug = capability.capability_slug
  and verified.user_id = capability.user_id
  and verified.category_slug = selected.category_slug
  and verified.identity_type = coalesce(
    capability.identity_type,
    (
      select category_profile.provider_type
      from public.provider_category_profiles category_profile
      where category_profile.user_id = capability.user_id
        and category_profile.category_slug = selected.category_slug
    ),
    'individual'
  )
  and capability.activation_status in ('inactive', 'ready')
  and not capability.user_hidden
  and capability.suspended_at is null
  and coalesce(capability.metadata->>'is_suspended', 'false') <> 'true'
  and coalesce(capability.metadata->>'is_paused', 'false') <> 'true'
  and exists (
    select 1
    from public.profiles profile
    join public.need_categories category
      on category.slug = selected.category_slug
    where profile.id = capability.user_id
      and selected.is_active
      and category.is_active
      and private.category_is_enabled_for_country(
        selected.category_slug,
        profile.country
      )
      and private.category_plan_is_allowed(
        selected.category_slug,
        private.user_subscription_plan(profile.id)
      )
  )
  and not exists (
    select 1
    from public.provider_category_registrations registration
    where registration.user_id = capability.user_id
      and registration.category_slug = selected.category_slug
      and registration.identity_type = verified.identity_type
      and registration.activation_status = 'suspended'
  );

  drop table if exists pg_temp.verified_provider_categories;
end;
$$;

-- Capability activation and offer eligibility both consult the same
-- identity-scoped category activation ledger for Services and Jobs.
create or replace function public.activate_provider_capability(
  p_capability_id uuid
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_capability public.provider_capabilities%rowtype;
  v_category text;
  v_identity text;
begin
  if v_user is null then
    raise exception 'Authentication is required to activate a provider service.'
      using errcode = '42501';
  end if;
  select * into v_capability
  from public.provider_capabilities
  where id = p_capability_id and user_id = v_user
  for update;
  if not found then
    raise exception 'Registered provider service was not found.' using errcode = 'P0002';
  end if;

  select selected.category_slug
    into v_category
  from public.need_capabilities selected
  join public.need_categories category on category.slug = selected.category_slug
  where selected.slug = v_capability.capability_slug
    and selected.is_active and category.is_active;
  if v_category is null then
    raise exception 'This provider service is not available for activation.'
      using errcode = 'P0215';
  end if;

  select coalesce(v_capability.identity_type, profile.provider_type, 'individual')
    into v_identity
  from public.provider_category_profiles profile
  where profile.user_id = v_user and profile.category_slug = v_category;
  v_identity := coalesce(v_identity, v_capability.identity_type, 'individual');

  if not exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_user
      and activation.category_slug = v_category
      and activation.identity_type = v_identity
  ) then
    raise exception 'Complete the category registration and activation purchase first.'
      using errcode = 'P0215';
  end if;
  if v_capability.activation_status = 'suspended'
     or coalesce(v_capability.metadata->>'is_suspended', 'false') = 'true'
     or coalesce(v_capability.metadata->>'is_paused', 'false') = 'true'
     or exists (
       select 1 from public.provider_activation_restrictions restriction
       where restriction.category_slug = v_category and restriction.restricted
     )
     or exists (
       select 1 from public.provider_category_registrations registration
       where registration.user_id = v_user
         and registration.category_slug = v_category
         and registration.identity_type = v_identity
         and registration.activation_status = 'suspended'
     ) then
    raise exception 'This provider service is suspended or restricted.'
      using errcode = 'P0215';
  end if;

  update public.provider_capabilities
  set is_active = true,
      activation_status = 'active',
      activated_at = coalesce(activated_at, now()),
      deactivated_at = null,
      updated_at = now()
  where id = v_capability.id;
  return jsonb_build_object(
    'status', 'activated',
    'capability_id', v_capability.id,
    'category_slug', v_category
  );
end;
$$;
revoke all on function public.activate_provider_capability(uuid)
  from public, anon;
grant execute on function public.activate_provider_capability(uuid)
  to authenticated;

create or replace function private.provider_activation_missing(
  p_capability_id uuid
) returns jsonb
language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_capability public.provider_capabilities%rowtype;
  v_category text;
  v_identity text;
  v_missing text[] := '{}';
begin
  select * into v_capability
  from public.provider_capabilities
  where id = p_capability_id;
  if not found then
    return jsonb_build_object(
      'status', 'missing',
      'missing', jsonb_build_array('capability')
    );
  end if;

  select selected.category_slug
    into v_category
  from public.need_capabilities selected
  where selected.slug = v_capability.capability_slug
    and selected.is_active;
  if v_category is null then
    return jsonb_build_object(
      'status', 'missing',
      'missing', jsonb_build_array('capability_unavailable')
    );
  end if;

  select coalesce(
    v_capability.identity_type,
    profile.provider_type,
    'individual'
  ) into v_identity
  from public.provider_category_profiles profile
  where profile.user_id = v_capability.user_id
    and profile.category_slug = v_category;
  v_identity := coalesce(v_identity, v_capability.identity_type, 'individual');

  if v_capability.activation_status = 'suspended'
     or coalesce(v_capability.metadata->>'is_suspended', 'false') = 'true'
     or coalesce(v_capability.metadata->>'is_paused', 'false') = 'true'
     or exists (
       select 1 from public.provider_activation_restrictions restriction
       where restriction.category_slug = v_category and restriction.restricted
     )
     or exists (
       select 1 from public.provider_category_registrations registration
       where registration.user_id = v_capability.user_id
         and registration.category_slug = v_category
         and registration.identity_type = v_identity
         and registration.activation_status = 'suspended'
     ) then
    v_missing := array_append(v_missing, 'suspended');
  end if;

  if not exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_capability.user_id
      and activation.category_slug = v_category
      and activation.identity_type = v_identity
  ) then
    v_missing := array_append(v_missing, 'category_activation_required');
  end if;

  return jsonb_build_object(
    'status', case when cardinality(v_missing) = 0 then 'ready' else 'ineligible' end,
    'missing', to_jsonb(v_missing)
  );
end;
$$;
revoke all on function private.provider_activation_missing(uuid)
  from public, anon, authenticated;

commit;
