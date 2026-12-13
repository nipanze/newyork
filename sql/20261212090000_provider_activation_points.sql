-- Configurable point budgets for provider capability activation.
-- Apply after 20261212015934_provider_activation_subscription_gating.sql.
begin;

create table if not exists public.provider_activation_policy (
  singleton boolean primary key default true check (singleton),
  individual_allowance integer not null default 5 check (individual_allowance >= 0),
  company_allowance integer not null default 12 check (company_allowance >= 0),
  tier_costs jsonb not null default '{"A":1,"B":2,"C":3}'::jsonb,
  individual_plan text not null default 'lender',
  company_plan text not null default 'pro',
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id),
  constraint provider_activation_policy_tier_costs_object check (jsonb_typeof(tier_costs) = 'object')
);
insert into public.provider_activation_policy(singleton) values (true)
on conflict (singleton) do nothing;
alter table public.provider_activation_policy enable row level security;
drop policy if exists provider_activation_policy_admin_read on public.provider_activation_policy;
create policy provider_activation_policy_admin_read on public.provider_activation_policy
  for select to authenticated using (private.is_admin());
drop policy if exists provider_activation_policy_admin_write on public.provider_activation_policy;
create policy provider_activation_policy_admin_write on public.provider_activation_policy
  for all to authenticated using (private.is_admin()) with check (private.is_admin());
revoke all on public.provider_activation_policy from anon, authenticated;
grant select, insert, update, delete on public.provider_activation_policy to authenticated;

create table if not exists public.provider_activation_restrictions (
  category_slug text primary key references public.need_categories(slug) on delete cascade,
  restricted boolean not null default false,
  reason text,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
alter table public.provider_activation_restrictions enable row level security;
drop policy if exists provider_activation_restrictions_admin_read on public.provider_activation_restrictions;
create policy provider_activation_restrictions_admin_read on public.provider_activation_restrictions
  for select to authenticated using (private.is_admin());
drop policy if exists provider_activation_restrictions_admin_write on public.provider_activation_restrictions;
create policy provider_activation_restrictions_admin_write on public.provider_activation_restrictions
  for all to authenticated using (private.is_admin()) with check (private.is_admin());
revoke all on public.provider_activation_restrictions from anon, authenticated;
grant select, insert, update, delete on public.provider_activation_restrictions to authenticated;

create or replace function public.get_provider_activation_policy()
returns jsonb language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'individual_allowance', p.individual_allowance,
    'company_allowance', p.company_allowance,
    'tier_costs', p.tier_costs,
    'individual_plan', p.individual_plan,
    'company_plan', p.company_plan
  ) from public.provider_activation_policy p where p.singleton;
$$;
revoke all on function public.get_provider_activation_policy() from public, anon;
grant execute on function public.get_provider_activation_policy() to authenticated;

-- Keep offer-time subscription requirements aligned with editable policy plans.
create or replace function private.provider_activation_missing(p_capability_id uuid)
returns jsonb language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_policy_name text;
  v_identity text;
  v_plan text;
  v_cfg public.provider_activation_policy%rowtype;
  v_missing text[] := '{}';
  v_allowance integer;
  v_active_points integer;
begin
  select * into v_pc from public.provider_capabilities where id=p_capability_id;
  if not found then return jsonb_build_object('status','missing','missing',jsonb_build_array('capability')); end if;
  select n.category_slug,nc.verification_policy into v_category,v_policy_name
    from public.need_capabilities n join public.need_categories nc on nc.slug=n.category_slug
    where n.slug=v_pc.capability_slug;
  select coalesce(v_pc.identity_type,cp.provider_type,'individual') into v_identity
    from public.provider_category_profiles cp where cp.user_id=v_pc.user_id and cp.category_slug=v_category;
  v_identity:=coalesce(v_identity,v_pc.identity_type,'individual');
  select * into v_cfg from public.provider_activation_policy where singleton;
  v_plan:=private.active_provider_plan(v_pc.user_id);
  v_allowance:=case when v_identity='company' then v_cfg.company_allowance else v_cfg.individual_allowance end;
  select coalesce(sum(coalesce((v_cfg.tier_costs->>upper(coalesce(c.verification_tier,'B')))::integer,0)),0)
    into v_active_points
    from public.provider_capabilities pc
      join public.need_capabilities n on n.slug=pc.capability_slug
      join public.need_categories c on c.slug=n.category_slug
    where pc.user_id=v_pc.user_id and pc.is_active and pc.activation_status='active'
      and coalesce(pc.identity_type,(select cp.provider_type from public.provider_category_profiles cp
        where cp.user_id=pc.user_id and cp.category_slug=n.category_slug limit 1),'individual')=v_identity;
  if v_pc.activation_status='suspended' or coalesce(v_pc.metadata->>'is_suspended','false')='true'
  then return jsonb_build_object('status','suspended','missing',jsonb_build_array('suspended')); end if;
  if not exists(select 1 from public.kyc_verifications k where k.user_id=v_pc.user_id and k.status='approved')
  then v_missing:=array_append(v_missing,'identity_verification'); end if;
  if v_identity='company' and (
    not exists(select 1 from public.provider_company_verification_submissions s where s.user_id=v_pc.user_id and s.category_slug=v_category and s.document_type='business_registration' and s.status='approved')
    or not exists(select 1 from public.provider_company_verification_submissions s where s.user_id=v_pc.user_id and s.category_slug=v_category and s.document_type='business_licence' and s.status='approved')
  ) then v_missing:=array_append(v_missing,'company_verification'); end if;
  if v_policy_name='required_proof' and not private.provider_capability_is_eligible(v_pc.id)
  then v_missing:=array_append(v_missing,'capability_verification'); end if;
  if (v_identity='company' and v_plan<>v_cfg.company_plan)
    or (v_identity<>'company' and v_plan<>v_cfg.individual_plan)
  then v_missing:=array_append(v_missing,case when v_identity='company' then 'pro_subscription' else 'provider_subscription' end); end if;
  if v_active_points>v_allowance then v_missing:=array_append(v_missing,'activation_allowance_exceeded'); end if;
  if exists(select 1 from public.provider_activation_restrictions r where r.category_slug=v_category and r.restricted)
  then v_missing:=array_append(v_missing,'category_restricted'); end if;
  if coalesce(v_pc.metadata->>'is_paused','false')='true' then v_missing:=array_append(v_missing,'suspended'); end if;
  return jsonb_build_object('status',case
    when cardinality(v_missing)=0 then 'ready'
    when 'suspended'=any(v_missing) then 'suspended'
    when 'identity_verification'=any(v_missing) or 'company_verification'=any(v_missing) or 'capability_verification'=any(v_missing) then 'verification_required'
    else 'subscription_required' end,
    'missing',to_jsonb(v_missing),'provider_type',v_identity,'active_plan',v_plan,
    'required_plan',case when v_identity='company' then v_cfg.company_plan else v_cfg.individual_plan end);
end;
$$;
revoke all on function private.provider_activation_missing(uuid) from public;
grant execute on function private.provider_activation_missing(uuid) to authenticated, anon;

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
  v_plan text;
  v_policy public.provider_activation_policy%rowtype;
  v_status jsonb;
begin
  if v_user is null then raise exception 'Not authenticated' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 846201));
  select * into v_pc from public.provider_capabilities
  where id = p_capability_id and user_id = v_user for update;
  if not found then raise exception 'Capability not found' using errcode = 'P0002'; end if;
  if v_pc.activation_status = 'suspended'
     or coalesce(v_pc.metadata->>'is_suspended', 'false') = 'true' then
    raise exception 'Administrator suspension prevents activation' using errcode = 'P0215';
  end if;

  select nc.category_slug, upper(coalesce(nc.verification_tier, 'B'))
    into v_category, v_tier
  from public.need_capabilities nc where nc.slug = v_pc.capability_slug;
  if v_category is null then raise exception 'Capability category is unavailable'; end if;
  if exists (select 1 from public.provider_activation_restrictions r
             where r.category_slug = v_category and r.restricted) then
    raise exception 'Activation is restricted for this category' using errcode = 'P0215';
  end if;

  select coalesce(v_pc.identity_type, pcp.provider_type, 'individual') into v_identity
  from public.provider_category_profiles pcp
  where pcp.user_id = v_user and pcp.category_slug = v_category;
  v_identity := coalesce(v_identity, v_pc.identity_type, 'individual');
  select * into v_policy from public.provider_activation_policy where singleton;
  v_cost := coalesce((v_policy.tier_costs->>v_tier)::integer, 0);
  if v_cost <= 0 then raise exception 'No activation cost is configured for category tier %', v_tier; end if;
  v_allowance := case when v_identity = 'company' then v_policy.company_allowance else v_policy.individual_allowance end;
  v_plan := private.active_provider_plan(v_user);

  v_status := private.provider_activation_missing(p_capability_id);
  if exists (select 1 from jsonb_array_elements_text(v_status->'missing') m(value)
             where m.value not in ('provider_subscription', 'pro_subscription')) then
    raise exception 'Provider activation requirements are missing: %', v_status->'missing'
      using errcode = 'P0215';
  end if;
  if v_identity = 'company' and v_plan <> v_policy.company_plan then
    raise exception 'An active Pro subscription is required for company activation' using errcode = 'P0215';
  elsif v_identity <> 'company' and v_plan <> v_policy.individual_plan then
    raise exception 'An active Provider subscription is required for individual activation' using errcode = 'P0215';
  end if;

  select coalesce(sum(coalesce((p.tier_costs->>upper(coalesce(nc.verification_tier, 'B')))::integer, 0)), 0)
    into v_used
  from public.provider_capabilities pc
  join public.need_capabilities n on n.slug = pc.capability_slug
  join public.need_categories nc on nc.slug = n.category_slug
  where pc.user_id = v_user and pc.is_active and pc.activation_status = 'active'
    and pc.id <> p_capability_id
    and coalesce(pc.identity_type, (select cp.provider_type from public.provider_category_profiles cp
       where cp.user_id = v_user and cp.category_slug = n.category_slug limit 1), 'individual') = v_identity;
  if v_used + v_cost > v_allowance then
    raise exception 'Activation allowance exceeded: % point(s) needed; % point(s) remain',
      v_used + v_cost - v_allowance, greatest(v_allowance - v_used, 0)
      using errcode = 'P0215', detail = jsonb_build_object(
        'used_points', v_used, 'requested_points', v_cost,
        'allowance', v_allowance, 'additional_points_needed', v_used + v_cost - v_allowance,
        'required_plan', case when v_identity = 'company' then v_policy.company_plan else v_policy.individual_plan end
      )::text;
  end if;

  update public.provider_capabilities set is_active = true, activation_status = 'active',
    activated_at = now(), deactivated_at = null, deactivation_reason = null,
    activation_updated_at = now() where id = p_capability_id;
  insert into public.provider_activation_history(user_id, provider_capability_id, action, reason, performed_by)
  values (v_user, p_capability_id, 'activated', 'requirements_and_points_satisfied', v_user);
  return jsonb_build_object('status','active','used_points',v_used+v_cost,
    'allowance',v_allowance,'remaining_points',v_allowance-v_used-v_cost,'activation_cost',v_cost);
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
  v_policy public.provider_activation_policy%rowtype;
  v_used integer;
  v_cost integer;
  v_allowance integer;
  v_base jsonb;
  v_plan text;
  v_missing jsonb;
  v_points_needed integer;
begin
  select * into v_pc from public.provider_capabilities where id = p_capability_id and user_id = auth.uid();
  if not found then return null; end if;
  select n.category_slug, upper(coalesce(c.verification_tier,'B')) into v_category, v_tier
  from public.need_capabilities n join public.need_categories c on c.slug=n.category_slug
  where n.slug=v_pc.capability_slug;
  select coalesce(v_pc.identity_type, cp.provider_type, 'individual') into v_identity
  from public.provider_category_profiles cp where cp.user_id=v_pc.user_id and cp.category_slug=v_category;
  v_identity := coalesce(v_identity, v_pc.identity_type, 'individual');
  select * into v_policy from public.provider_activation_policy where singleton;
  v_cost := coalesce((v_policy.tier_costs->>v_tier)::integer,0);
  v_allowance := case when v_identity='company' then v_policy.company_allowance else v_policy.individual_allowance end;
  v_plan := private.active_provider_plan(v_pc.user_id);
  select coalesce(sum(coalesce((p.tier_costs->>upper(coalesce(c.verification_tier,'B')))::integer,0)),0)
  into v_used from public.provider_capabilities pc
    join public.need_capabilities n on n.slug=pc.capability_slug
    join public.need_categories c on c.slug=n.category_slug
    where pc.user_id=v_pc.user_id and pc.is_active and pc.activation_status='active'
      and coalesce(pc.identity_type,(select cp.provider_type from public.provider_category_profiles cp
        where cp.user_id=pc.user_id and cp.category_slug=n.category_slug limit 1),'individual')=v_identity;
  v_base := private.provider_activation_missing(p_capability_id);
  select coalesce(jsonb_agg(m.value), '[]'::jsonb) into v_missing
    from jsonb_array_elements_text(v_base->'missing') m(value)
    where m.value not in ('provider_subscription','pro_subscription');
  if (v_identity='company' and v_plan <> v_policy.company_plan)
     or (v_identity<>'company' and v_plan <> v_policy.individual_plan) then
    v_missing := v_missing || jsonb_build_array(
      case when v_identity='company' then 'pro_subscription' else 'provider_subscription' end);
  end if;
  v_points_needed := greatest(v_used+case when v_pc.activation_status='active' then 0 else v_cost end-v_allowance,0);
  return v_base || jsonb_build_object('status',case
      when v_missing ? 'identity_verification' or v_missing ? 'company_verification'
        or v_missing ? 'capability_verification' then 'verification_required'
      when v_missing ? 'provider_subscription' or v_missing ? 'pro_subscription' then 'subscription_required'
      when exists(select 1 from public.provider_activation_restrictions r where r.category_slug=v_category and r.restricted) then 'restricted'
      when v_points_needed>0 then 'activation_limit_reached'
      else 'ready' end,
    'missing',v_missing,'active_plan',v_plan,
    'required_plan',case when v_identity='company' then v_policy.company_plan else v_policy.individual_plan end,
    'category_tier',v_tier,'activation_cost',v_cost,
    'used_points',v_used,'allowance',v_allowance,
    'remaining_points',greatest(v_allowance-v_used,0),
    'additional_points_needed',v_points_needed,
    'restricted',exists(select 1 from public.provider_activation_restrictions r where r.category_slug=v_category and r.restricted));
end;
$$;
revoke all on function public.get_provider_activation_status(uuid) from public, anon;
grant execute on function public.get_provider_activation_status(uuid) to authenticated;

notify pgrst, 'reload schema';
commit;
