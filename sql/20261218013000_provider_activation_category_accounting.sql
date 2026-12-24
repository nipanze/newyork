begin;

-- Grandfather only categories with evidence of a prior activation. A registration
-- alone is not an unlock. Mark sibling capabilities in an unlocked category too,
-- so every service in that category shares its single permanent category unlock.
with historically_unlocked as (
  select
    pc.user_id,
    n.category_slug,
    coalesce(pc.identity_type, cp.provider_type, 'individual') as identity_type,
    min(coalesce(pc.activated_at, h.created_at, now())) as unlocked_at
  from public.provider_capabilities pc
  join public.need_capabilities n on n.slug = pc.capability_slug
  left join public.provider_category_profiles cp
    on cp.user_id = pc.user_id and cp.category_slug = n.category_slug
  left join public.provider_activation_history h
    on h.provider_capability_id = pc.id
   and h.action in ('activated', 'restored', 'renewed')
  where pc.activated_at is not null
     or pc.activation_status = 'active'
     or h.id is not null
  group by pc.user_id, n.category_slug,
    coalesce(pc.identity_type, cp.provider_type, 'individual')
)
update public.provider_capabilities pc
set activated_at = coalesce(pc.activated_at, hu.unlocked_at)
from public.need_capabilities n, historically_unlocked hu
where n.slug = pc.capability_slug
  and hu.user_id = pc.user_id
  and hu.category_slug = n.category_slug
  and hu.identity_type = coalesce(
    pc.identity_type,
    (select cp.provider_type from public.provider_category_profiles cp
      where cp.user_id = pc.user_id and cp.category_slug = n.category_slug limit 1),
    'individual'
  );

create or replace function private.provider_unlocked_points(
  p_user_id uuid,
  p_identity_type text
) returns integer
language sql stable security definer
set search_path = public, private, pg_temp
as $$
  select coalesce(sum(unlocked.category_cost), 0)::integer
  from (
    select distinct
      c.slug,
      coalesce((cfg.tier_costs ->> upper(coalesce(c.verification_tier, 'B')))::integer, 0)
        as category_cost
    from public.provider_capabilities pc
    join public.need_capabilities n on n.slug = pc.capability_slug
    join public.need_categories c on c.slug = n.category_slug
    left join public.provider_category_profiles cp
      on cp.user_id = pc.user_id and cp.category_slug = n.category_slug
    cross join public.provider_activation_policy cfg
    where pc.user_id = p_user_id
      and pc.activated_at is not null
      and coalesce(pc.identity_type, cp.provider_type, 'individual') = p_identity_type
      and cfg.singleton
  ) unlocked;
$$;
revoke all on function private.provider_unlocked_points(uuid, text)
  from public, anon, authenticated;

create or replace function private.provider_activation_missing(p_capability_id uuid)
returns jsonb language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_verification_policy text;
  v_identity text;
  v_plan text;
  v_cfg public.provider_activation_policy%rowtype;
  v_missing text[] := '{}';
  v_allowance integer;
  v_used integer;
  v_tier text;
  v_cost integer;
  v_unlocked boolean;
  v_check jsonb;
  v_country text;
begin
  select * into v_pc from public.provider_capabilities where id = p_capability_id;
  if not found then
    return jsonb_build_object('status', 'missing', 'missing', jsonb_build_array('capability'));
  end if;

  select n.category_slug, n.verification_policy
    into v_category, v_verification_policy
  from public.need_capabilities n
  where n.slug = v_pc.capability_slug and n.is_active;
  if v_category is null then
    return jsonb_build_object('status', 'missing', 'missing', jsonb_build_array('capability_unavailable'));
  end if;

  select coalesce(v_pc.identity_type, cp.provider_type, 'individual')
    into v_identity
  from public.provider_category_profiles cp
  where cp.user_id = v_pc.user_id and cp.category_slug = v_category;
  v_identity := coalesce(v_identity, v_pc.identity_type, 'individual');

  select * into v_cfg from public.provider_activation_policy where singleton;
  v_plan := private.active_provider_plan(v_pc.user_id);
  v_allowance := case when v_identity = 'company'
    then v_cfg.company_allowance else v_cfg.individual_allowance end;

  if v_pc.activation_status = 'suspended'
     or coalesce(v_pc.metadata->>'is_suspended', 'false') = 'true'
     or coalesce(v_pc.metadata->>'is_paused', 'false') = 'true' then
    v_missing := array_append(v_missing, 'suspended');
  end if;

  if not exists (
    select 1 from public.kyc_verifications k
    where k.user_id = v_pc.user_id and k.status = 'approved'
      and (k.expires_at is null or k.expires_at > now())
  ) then
    v_missing := array_append(v_missing, 'identity_verification');
  end if;

  if v_identity = 'company' and (
    not exists (
      select 1 from public.provider_company_verification_submissions s
      where s.user_id = v_pc.user_id and s.category_slug = v_category
        and s.document_type = 'business_registration' and s.status = 'approved'
    ) or not exists (
      select 1 from public.provider_company_verification_submissions s
      where s.user_id = v_pc.user_id and s.category_slug = v_category
        and s.document_type = 'business_licence' and s.status = 'approved'
    )
  ) then
    v_missing := array_append(v_missing, 'company_verification');
  end if;

  if v_verification_policy = 'required_proof'
     and not private.provider_capability_evidence_is_approved(v_pc.id) then
    v_missing := array_append(v_missing, 'capability_verification');
  end if;

  if v_plan is distinct from (
    case when v_identity = 'company' then v_cfg.company_plan else v_cfg.individual_plan end
  ) then
    v_missing := array_append(v_missing,
      case when v_identity = 'company' then 'pro_subscription' else 'provider_subscription' end);
  end if;

  if not private.category_plan_is_allowed(v_category, v_plan) then
    v_missing := array_append(v_missing, 'category_plan_not_allowed');
  end if;

  v_check := private.check_verification_requirement(
    v_pc.user_id, 'need_offer', v_category, v_pc.capability_slug
  );
  if not coalesce((v_check->>'allowed')::boolean, false) then
    v_missing := v_missing || array(
      select jsonb_array_elements_text(coalesce(v_check->'missing_requirements', '[]'::jsonb))
    );
  end if;

  select p.country into v_country from public.profiles p where p.id = v_pc.user_id;
  v_check := private.check_country_verification_requirements(
    v_pc.user_id, v_country, v_category, v_pc.capability_slug, v_identity
  );
  if not coalesce((v_check->>'allowed')::boolean, false) then
    v_missing := v_missing || array(
      select jsonb_array_elements_text(coalesce(v_check->'missing', '[]'::jsonb))
    );
  end if;

  v_used := private.provider_unlocked_points(v_pc.user_id, v_identity);
  select upper(coalesce(c.verification_tier, 'B'))
    into v_tier
  from public.need_capabilities n
  join public.need_categories c on c.slug = n.category_slug
  where n.slug = v_pc.capability_slug;
  v_cost := coalesce((v_cfg.tier_costs->>v_tier)::integer, 0);

  select exists (
    select 1
    from public.provider_capabilities unlocked_pc
    join public.need_capabilities unlocked_n on unlocked_n.slug = unlocked_pc.capability_slug
    left join public.provider_category_profiles unlocked_cp
      on unlocked_cp.user_id = unlocked_pc.user_id
     and unlocked_cp.category_slug = unlocked_n.category_slug
    where unlocked_pc.user_id = v_pc.user_id
      and unlocked_pc.activated_at is not null
      and unlocked_n.category_slug = v_category
      and coalesce(unlocked_pc.identity_type, unlocked_cp.provider_type, 'individual') = v_identity
  ) into v_unlocked;

  if not v_unlocked and (v_cost <= 0 or v_used + v_cost > v_allowance) then
    v_missing := array_append(v_missing, 'activation_allowance_exceeded');
  end if;

  if exists (
    select 1 from public.provider_activation_restrictions r
    where r.category_slug = v_category and r.restricted
  ) then
    v_missing := array_append(v_missing, 'category_restricted');
  end if;

  return jsonb_build_object(
    'status', case when cardinality(v_missing) = 0 then 'ready' else 'ineligible' end,
    'missing', to_jsonb(v_missing),
    'provider_type', v_identity,
    'active_plan', v_plan,
    'required_plan', case when v_identity = 'company' then v_cfg.company_plan else v_cfg.individual_plan end
  );
end;
$$;
revoke all on function private.provider_activation_missing(uuid)
  from public, anon, authenticated;

create or replace function public.activate_provider_capability(p_capability_id uuid)
returns jsonb language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_tier text;
  v_identity text;
  v_cost integer;
  v_allowance integer;
  v_used integer;
  v_unlocked boolean;
  v_cfg public.provider_activation_policy%rowtype;
  v_missing jsonb;
begin
  if v_user is null then
    raise exception 'Authentication is required to activate a provider service.' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 846201));
  select * into v_pc
  from public.provider_capabilities
  where id = p_capability_id and user_id = v_user
  for update;
  if not found then
    raise exception 'Registered provider service was not found.' using errcode = 'P0002';
  end if;

  select n.category_slug, upper(coalesce(c.verification_tier, 'B'))
    into v_category, v_tier
  from public.need_capabilities n
  join public.need_categories c on c.slug = n.category_slug
  where n.slug = v_pc.capability_slug and n.is_active and c.is_active;
  if v_category is null then
    raise exception 'This provider service is not available for activation.' using errcode = 'P0215';
  end if;

  select cp.provider_type into v_identity
  from public.provider_category_profiles cp
  where cp.user_id = v_user and cp.category_slug = v_category
  for update;
  if v_identity is null
     or (v_pc.identity_type is not null and v_pc.identity_type is distinct from v_identity) then
    raise exception 'Switch to this service category identity before activating it.' using errcode = 'P0216';
  end if;

  if not private.category_is_enabled_for_country(
    v_category, (select p.country from public.profiles p where p.id = v_user)
  ) then
    raise exception 'This category is unavailable in your market.' using errcode = 'P0215';
  end if;

  select * into v_cfg from public.provider_activation_policy where singleton;
  v_allowance := case when v_identity = 'company'
    then v_cfg.company_allowance else v_cfg.individual_allowance end;
  v_used := private.provider_unlocked_points(v_user, v_identity);

  select exists (
    select 1
    from public.provider_capabilities unlocked_pc
    join public.need_capabilities unlocked_n on unlocked_n.slug = unlocked_pc.capability_slug
    left join public.provider_category_profiles unlocked_cp
      on unlocked_cp.user_id = unlocked_pc.user_id
     and unlocked_cp.category_slug = unlocked_n.category_slug
    where unlocked_pc.user_id = v_user
      and unlocked_pc.activated_at is not null
      and unlocked_n.category_slug = v_category
      and coalesce(unlocked_pc.identity_type, unlocked_cp.provider_type, 'individual') = v_identity
  ) into v_unlocked;
  v_cost := case when v_unlocked then 0
    else coalesce((v_cfg.tier_costs->>v_tier)::integer, 0) end;

  if not v_unlocked and v_cost <= 0 then
    raise exception 'Activation cost is not configured for this category tier.' using errcode = 'P0215';
  end if;
  if not v_unlocked and v_used + v_cost > v_allowance then
    raise exception 'Activation exceeds the % point allowance by % point(s).',
      v_allowance, v_used + v_cost - v_allowance
      using errcode = 'P0215',
        detail = jsonb_build_object(
          'used_points', v_used,
          'requested_points', v_cost,
          'allowance', v_allowance,
          'additional_points_needed', v_used + v_cost - v_allowance
        )::text;
  end if;

  v_missing := private.provider_activation_missing(p_capability_id)->'missing';
  if jsonb_array_length(v_missing) > 0 then
    raise exception 'Provider activation is not eligible: %', v_missing::text using errcode = 'P0215';
  end if;

  update public.provider_capabilities
  set is_active = true,
      activation_status = 'active',
      activated_at = coalesce(activated_at, now()),
      identity_type = v_identity,
      deactivated_at = null,
      deactivation_reason = null,
      activation_updated_at = now()
  where id = p_capability_id;

  insert into public.provider_activation_history(
    user_id, provider_capability_id, action, reason, performed_by
  ) values (
    v_user, p_capability_id, 'activated',
    case when v_unlocked then 'reactivate_existing_category_unlock'
      else 'first_category_unlock' end,
    v_user
  );

  return jsonb_build_object(
    'status', 'active',
    'used_points', v_used + v_cost,
    'allowance', v_allowance,
    'remaining_points', greatest(v_allowance - v_used - v_cost, 0),
    'activation_cost', v_cost
  );
end;
$$;
revoke all on function public.activate_provider_capability(uuid) from public, anon;
grant execute on function public.activate_provider_capability(uuid) to authenticated;

create or replace function public.get_provider_activation_status(p_capability_id uuid)
returns jsonb language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_tier text;
  v_identity text;
  v_cfg public.provider_activation_policy%rowtype;
  v_used integer;
  v_cost integer;
  v_allowance integer;
  v_base jsonb;
  v_plan text;
  v_missing jsonb;
  v_points_needed integer;
  v_unlocked boolean;
begin
  select * into v_pc
  from public.provider_capabilities
  where id = p_capability_id and user_id = auth.uid();
  if not found then return null; end if;

  select n.category_slug, upper(coalesce(c.verification_tier, 'B'))
    into v_category, v_tier
  from public.need_capabilities n
  join public.need_categories c on c.slug = n.category_slug
  where n.slug = v_pc.capability_slug;

  select coalesce(v_pc.identity_type, cp.provider_type, 'individual')
    into v_identity
  from public.provider_category_profiles cp
  where cp.user_id = v_pc.user_id and cp.category_slug = v_category;
  v_identity := coalesce(v_identity, v_pc.identity_type, 'individual');

  select * into v_cfg from public.provider_activation_policy where singleton;
  v_allowance := case when v_identity = 'company'
    then v_cfg.company_allowance else v_cfg.individual_allowance end;
  v_plan := private.active_provider_plan(v_pc.user_id);
  v_used := private.provider_unlocked_points(v_pc.user_id, v_identity);

  select exists (
    select 1
    from public.provider_capabilities unlocked_pc
    join public.need_capabilities unlocked_n on unlocked_n.slug = unlocked_pc.capability_slug
    left join public.provider_category_profiles unlocked_cp
      on unlocked_cp.user_id = unlocked_pc.user_id
     and unlocked_cp.category_slug = unlocked_n.category_slug
    where unlocked_pc.user_id = v_pc.user_id
      and unlocked_pc.activated_at is not null
      and unlocked_n.category_slug = v_category
      and coalesce(unlocked_pc.identity_type, unlocked_cp.provider_type, 'individual') = v_identity
  ) into v_unlocked;
  v_cost := case when v_unlocked then 0
    else coalesce((v_cfg.tier_costs->>v_tier)::integer, 0) end;
  v_points_needed := greatest(v_used + v_cost - v_allowance, 0);

  v_base := private.provider_activation_missing(p_capability_id);
  select coalesce(jsonb_agg(m.value), '[]'::jsonb)
    into v_missing
  from jsonb_array_elements_text(v_base->'missing') m(value);

  return v_base || jsonb_build_object(
    'status', case
      when v_missing ? 'suspended' then 'suspended'
      when v_missing ? 'identity_verification'
        or v_missing ? 'company_verification'
        or v_missing ? 'capability_verification' then 'verification_required'
      when v_missing ? 'provider_subscription'
        or v_missing ? 'pro_subscription'
        or v_missing ? 'category_plan_not_allowed' then 'subscription_required'
      when v_missing ? 'activation_allowance_exceeded' then 'activation_limit_reached'
      when v_missing ? 'category_restricted' then 'restricted'
      else 'ready'
    end,
    'missing', v_missing,
    'active_plan', v_plan,
    'required_plan', case when v_identity = 'company'
      then v_cfg.company_plan else v_cfg.individual_plan end,
    'category_tier', v_tier,
    'activation_cost', v_cost,
    'used_points', v_used,
    'allowance', v_allowance,
    'remaining_points', greatest(v_allowance - v_used, 0),
    'additional_points_needed', v_points_needed,
    'permanently_unlocked', v_unlocked,
    'restricted', exists (
      select 1 from public.provider_activation_restrictions r
      where r.category_slug = v_category and r.restricted
    )
  );
end;
$$;
revoke all on function public.get_provider_activation_status(uuid) from public, anon;
grant execute on function public.get_provider_activation_status(uuid) to authenticated;

-- Keep automatic activation for services without proof within the same
-- category-level lifetime budget as explicit activation.
create or replace function private.auto_activate_no_proof_provider_services(p_user_id uuid)
returns void language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_status jsonb;
  v_cfg public.provider_activation_policy%rowtype;
  v_category text;
  v_tier text;
  v_identity text;
  v_cost integer;
  v_allowance integer;
  v_used integer;
  v_unlocked boolean;
begin
  if p_user_id is null then return; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text, 846201));
  select * into v_cfg from public.provider_activation_policy where singleton;

  for v_pc in
    select pc.*
    from public.provider_capabilities pc
    join public.need_capabilities n on n.slug = pc.capability_slug
    where pc.user_id = p_user_id
      and pc.identity_type is not null
      and pc.activation_status = 'inactive'
      and pc.activated_at is null
      and n.capability_type = 'service'
      and coalesce(n.verification_policy, 'none') <> 'required_proof'
    order by pc.created_at, pc.id
    for update of pc
  loop
    v_status := private.provider_activation_missing(v_pc.id);
    select n.category_slug, upper(coalesce(c.verification_tier, 'B'))
      into v_category, v_tier
    from public.need_capabilities n
    join public.need_categories c on c.slug = n.category_slug
    where n.slug = v_pc.capability_slug;

    v_identity := v_pc.identity_type;
    v_used := private.provider_unlocked_points(p_user_id, v_identity);
    v_allowance := case when v_identity = 'company'
      then v_cfg.company_allowance else v_cfg.individual_allowance end;

    select exists (
      select 1
      from public.provider_capabilities unlocked_pc
      join public.need_capabilities unlocked_n on unlocked_n.slug = unlocked_pc.capability_slug
      left join public.provider_category_profiles unlocked_cp
        on unlocked_cp.user_id = unlocked_pc.user_id
       and unlocked_cp.category_slug = unlocked_n.category_slug
      where unlocked_pc.user_id = p_user_id
        and unlocked_pc.activated_at is not null
        and unlocked_n.category_slug = v_category
        and coalesce(unlocked_pc.identity_type, unlocked_cp.provider_type, 'individual') = v_identity
    ) into v_unlocked;

    v_cost := case when v_unlocked then 0
      else coalesce((v_cfg.tier_costs->>v_tier)::integer, 0) end;

    if coalesce(v_status->'missing', '[]'::jsonb) = '[]'::jsonb
       and (v_unlocked or (v_cost > 0 and v_used + v_cost <= v_allowance)) then
      update public.provider_capabilities
      set is_active = true,
          activation_status = 'active',
          activated_at = coalesce(activated_at, now()),
          deactivated_at = null,
          deactivation_reason = null,
          activation_updated_at = now()
      where id = v_pc.id;

      insert into public.provider_activation_history(
        user_id, provider_capability_id, action, reason, performed_by
      ) values (
        p_user_id, v_pc.id, 'activated',
        case when v_unlocked then 'automatic_existing_category_unlock'
          else 'automatic_first_category_unlock' end,
        null
      );
    end if;
  end loop;
end;
$$;
revoke all on function private.auto_activate_no_proof_provider_services(uuid)
  from public, anon, authenticated;

notify pgrst, 'reload schema';
commit;

-- Run this report in the Supabase SQL editor after the migration to inspect
-- each user's legacy registrations and the resulting category point usage.
select
  registered.user_id,
  registered.identity_type,
  registered.registered_categories,
  coalesce(unlocked.unlocked_categories, 0) as unlocked_categories,
  coalesce(unlocked.points_used, 0) as points_used,
  case when registered.identity_type = 'company'
    then policy.company_allowance else policy.individual_allowance end as point_allowance,
  greatest(
    case when registered.identity_type = 'company'
      then policy.company_allowance else policy.individual_allowance end
      - coalesce(unlocked.points_used, 0),
    0
  ) as points_remaining,
  greatest(
    coalesce(unlocked.points_used, 0)
      - case when registered.identity_type = 'company'
        then policy.company_allowance else policy.individual_allowance end,
    0
  ) as points_over_allowance
from (
  select
    pc.user_id,
    coalesce(pc.identity_type, cp.provider_type, 'individual') as identity_type,
    count(distinct n.category_slug) as registered_categories
  from public.provider_capabilities pc
  join public.need_capabilities n on n.slug = pc.capability_slug
  left join public.provider_category_profiles cp
    on cp.user_id = pc.user_id and cp.category_slug = n.category_slug
  group by pc.user_id, coalesce(pc.identity_type, cp.provider_type, 'individual')
) registered
cross join public.provider_activation_policy policy
left join (
  select
    category_unlocks.user_id,
    category_unlocks.identity_type,
    count(*) as unlocked_categories,
    sum(category_unlocks.category_cost) as points_used
  from (
    select distinct
      pc.user_id,
      coalesce(pc.identity_type, cp.provider_type, 'individual') as identity_type,
      n.category_slug,
      coalesce((policy.tier_costs->>upper(coalesce(c.verification_tier, 'B')))::integer, 0)
        as category_cost
    from public.provider_capabilities pc
    join public.need_capabilities n on n.slug = pc.capability_slug
    join public.need_categories c on c.slug = n.category_slug
    left join public.provider_category_profiles cp
      on cp.user_id = pc.user_id and cp.category_slug = n.category_slug
    cross join public.provider_activation_policy policy
    where pc.activated_at is not null and policy.singleton
  ) category_unlocks
  group by category_unlocks.user_id, category_unlocks.identity_type
) unlocked on unlocked.user_id = registered.user_id
  and unlocked.identity_type = registered.identity_type
where policy.singleton
order by registered.user_id, registered.identity_type;
