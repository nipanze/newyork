-- Secure provider activation, offer eligibility, subscription lifecycle, and
-- category identity switching. Apply after the two provider activation patches.
begin;

do $$
begin
  if to_regclass('public.provider_activation_policy') is null
     or to_regclass('public.provider_capabilities') is null
     or to_regclass('public.provider_category_profiles') is null
     or to_regclass('public.need_offers') is null
     or to_regclass('public.needs_requests') is null
     or to_regclass('public.verification_requirements') is null
     or to_regclass('public.provider_capability_evidence') is null
     or to_regclass('public.provider_company_verification_submissions') is null
     or to_regprocedure('private.switch_provider_identity_internal(text,text,jsonb)') is null then
    raise exception 'Apply the provider activation, capability, verification, marketplace, and identity patches first.';
  end if;
  if to_regprocedure('private.provider_capability_is_eligible(uuid)') is null
     or to_regprocedure('private.check_verification_requirement(uuid,text,text,text)') is null
     or to_regprocedure('private.category_is_enabled_for_country(text,text)') is null
     or to_regprocedure('private.category_plan_is_allowed(text,text)') is null
     or to_regprocedure('private.provider_service_is_market_visible(text,uuid,uuid)') is null
     or to_regprocedure('private.active_provider_plan(uuid)') is null then
    raise exception 'Apply the centralized verification and category-market policy patches first.';
  end if;
  if not exists(select 1 from information_schema.columns where table_schema='public'
      and table_name='needs_requests' and column_name='request_type')
     or not exists(select 1 from information_schema.columns where table_schema='public'
      and table_name='needs_requests' and column_name='admin_review_status')
     or not exists(select 1 from information_schema.columns where table_schema='public'
      and table_name='provider_capabilities' and column_name='activation_status')
     or not exists(select 1 from information_schema.columns where table_schema='public'
      and table_name='provider_capabilities' and column_name='identity_type')
     or not exists(select 1 from information_schema.columns where table_schema='public'
      and table_name='verification_requirements' and column_name='provider_type')
     or not exists(select 1 from information_schema.columns where table_schema='public'
      and table_name='verification_requirements' and column_name='required_evidence') then
    raise exception 'Apply the unified request, activation, provider identity, and verification extensions first.';
  end if;
end $$;

-- This helper is only used by trusted definer functions and triggers.
revoke all on function private.active_provider_plan(uuid) from public,anon,authenticated;

-- Entitlements are writable only through trusted administrator/service paths.
drop policy if exists "subscriptions: own insert" on public.subscriptions;
drop policy if exists "subscriptions: own update" on public.subscriptions;
drop policy if exists "subscriptions: admin write" on public.subscriptions;
create policy "subscriptions: admin write" on public.subscriptions
  for all to authenticated using (private.is_admin()) with check (private.is_admin());
grant select, insert, update, delete on public.subscriptions to authenticated;

-- Never trust client-set KYC review outcomes or reviewer fields.
create or replace function private.guard_kyc_review_fields()
returns trigger language plpgsql security invoker
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is not null and not private.is_admin() then
    if tg_op = 'INSERT' then
      new.status := 'pending';
      new.id_verified := false;
      new.selfie_verified := false;
      new.verified_by := null;
      new.rejection_reason := null;
      new.verification_notes := null;
      new.reviewed_at := null;
      new.expires_at := null;
    elsif new.status is distinct from old.status
       or new.id_verified is distinct from old.id_verified
       or new.selfie_verified is distinct from old.selfie_verified
       or new.verified_by is distinct from old.verified_by
       or new.rejection_reason is distinct from old.rejection_reason
       or new.verification_notes is distinct from old.verification_notes
       or new.reviewed_at is distinct from old.reviewed_at
       or new.expires_at is distinct from old.expires_at then
      raise exception 'KYC review fields are administrator controlled.' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists trg_guard_kyc_review_fields on public.kyc_verifications;
create trigger trg_guard_kyc_review_fields before insert or update on public.kyc_verifications
  for each row execute function private.guard_kyc_review_fields();

create or replace function private.guard_profile_security_fields()
returns trigger language plpgsql security invoker
set search_path=public,private,pg_temp as $$
begin
  if auth.uid() is not null and not private.is_admin()
    and (new.is_admin is distinct from old.is_admin
      or new.account_status is distinct from old.account_status
      or new.phone_verified_at is distinct from old.phone_verified_at) then
    raise exception 'Administrator, account, and phone verification fields are server controlled.' using errcode='42501';
  end if;
  return new;
end $$;
drop trigger if exists trg_guard_profile_security_fields on public.profiles;
create trigger trg_guard_profile_security_fields before update on public.profiles
  for each row execute function private.guard_profile_security_fields();

-- Keep activation state and identity server-controlled. Security-invoker lets
-- the trigger distinguish direct authenticated DML from trusted definer RPCs.
create or replace function private.guard_provider_activation_fields()
returns trigger language plpgsql security invoker
set search_path = public, private, pg_temp
as $$
declare
  v_category text;
  v_identity text;
begin
  if auth.uid() is not null and not private.is_admin() then
    if tg_op = 'INSERT' then
      select nc.category_slug into v_category from public.need_capabilities nc
      where nc.slug = new.capability_slug;
      select cp.provider_type into v_identity from public.provider_category_profiles cp
      where cp.user_id = new.user_id and cp.category_slug = v_category;
      if v_identity is null then
        raise exception 'Choose a provider identity before registering this service.' using errcode = 'P0216';
      end if;
      new.identity_type := v_identity;
      new.is_active := false;
      new.activation_status := 'inactive';
      new.activated_at := null;
      new.deactivated_at := null;
      new.deactivation_reason := null;
      new.suspended_at := null;
      new.suspended_by := null;
      new.activation_updated_at := now();
    elsif current_user not in ('postgres', 'service_role') and (
      new.is_active is distinct from old.is_active
      or new.activation_status is distinct from old.activation_status
      or new.activated_at is distinct from old.activated_at
      or new.deactivated_at is distinct from old.deactivated_at
      or new.deactivation_reason is distinct from old.deactivation_reason
      or new.suspended_at is distinct from old.suspended_at
      or new.suspended_by is distinct from old.suspended_by
      or new.activation_updated_at is distinct from old.activation_updated_at
      or new.identity_type is distinct from old.identity_type
      or new.metadata->'is_suspended' is distinct from old.metadata->'is_suspended'
    ) then
      raise exception 'Activation, suspension, and provider identity fields are server controlled.' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists trg_guard_provider_activation_fields on public.provider_capabilities;
create trigger trg_guard_provider_activation_fields before insert or update on public.provider_capabilities
  for each row execute function private.guard_provider_activation_fields();

-- Active plan and complete provider eligibility are resolved from database
-- state only. Verification hierarchy includes activity, category, and exact
-- capability requirements already configured by administrators.
create or replace function private.provider_capability_evidence_is_approved(p_capability_id uuid)
returns boolean language plpgsql stable security definer
set search_path=public,private,pg_temp as $$
declare v_slug text; v_policy text; v_type text:='both'; v_rule_type text:='both';
  v_required boolean:=false; v_key text;
begin
  select pc.capability_slug,n.verification_policy,coalesce(cp.provider_type,pc.identity_type,'both')
    into v_slug,v_policy,v_type
  from public.provider_capabilities pc join public.need_capabilities n on n.slug=pc.capability_slug
  left join public.provider_category_profiles cp on cp.user_id=pc.user_id and cp.category_slug=n.category_slug
  where pc.id=p_capability_id;
  if not found then return false; end if;
  if v_policy<>'required_proof' then return true; end if;
  if exists(select 1 from public.verification_requirements r where r.scope_type='capability'
      and r.scope_id=v_slug and r.provider_type=v_type and r.is_active) then v_rule_type:=v_type; end if;
  for v_key in
    select distinct evidence_key from (
      select unnest(coalesce(r.required_evidence,array[]::text[])) evidence_key
        from public.verification_requirements r where r.scope_type='capability' and r.scope_id=v_slug
          and r.provider_type=v_rule_type and r.is_active
      union
      select jsonb_array_elements_text(case when jsonb_typeof(r.evidence_requirements)='array'
        then r.evidence_requirements else '[]'::jsonb end)
        from public.verification_requirements r where r.scope_type='capability' and r.scope_id=v_slug
          and r.provider_type=v_rule_type and r.is_active
    ) reqs
  loop
    v_required:=true;
    if not exists(select 1 from public.provider_capability_evidence e
        where e.provider_capability_id=p_capability_id and e.requirement_key=v_key
          and e.status='approved' and (e.expires_at is null or e.expires_at>now())) then return false; end if;
  end loop;
  return v_required and exists(select 1 from public.provider_capabilities pc
    where pc.id=p_capability_id and pc.verification_level='provider_verified');
end $$;
revoke all on function private.provider_capability_evidence_is_approved(uuid) from public,anon,authenticated;

-- Country overlays extend the existing hierarchical verification policy. They
-- add market-specific requirements without replacing the global/category/
-- capability rules or introducing a second provider-evidence system.
create table if not exists public.verification_requirement_country_overrides (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries(code) on delete cascade,
  scope_type text not null check (scope_type in ('global','activity','category','capability')),
  scope_id text not null,
  provider_type text not null default 'both' check (provider_type in ('both','individual','company')),
  identity_required boolean not null default false,
  phone_required boolean not null default false,
  provider_verification_required boolean not null default false,
  evidence_requirements jsonb not null default '[]'::jsonb check (jsonb_typeof(evidence_requirements)='array'),
  is_active boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id),
  unique(country_code,scope_type,scope_id,provider_type)
);
alter table public.verification_requirement_country_overrides enable row level security;
drop policy if exists verification_country_overrides_read on public.verification_requirement_country_overrides;
create policy verification_country_overrides_read on public.verification_requirement_country_overrides
  for select to authenticated using (true);
drop policy if exists verification_country_overrides_admin_write on public.verification_requirement_country_overrides;
create policy verification_country_overrides_admin_write on public.verification_requirement_country_overrides
  for all to authenticated using (private.is_admin()) with check (private.is_admin());
revoke all on public.verification_requirement_country_overrides from anon,authenticated;
grant select,insert,update,delete on public.verification_requirement_country_overrides to authenticated;

create or replace function private.check_country_verification_requirements(
  p_user_id uuid,p_country_code text,p_category_slug text,p_capability_slug text,p_provider_type text
) returns jsonb language plpgsql stable security definer
set search_path=public,private,pg_temp as $$
declare v_missing text[]:='{}'; v_row record; v_key text;
begin
  if p_user_id is null then return jsonb_build_object('allowed',false,'missing',jsonb_build_array('authentication')); end if;
  for v_row in select * from public.verification_requirement_country_overrides r
    where r.country_code=upper(p_country_code) and r.is_active
      and r.provider_type in ('both',p_provider_type)
      and ((r.scope_type='capability' and r.scope_id=p_capability_slug)
        or (r.scope_type='category' and r.scope_id=p_category_slug)
        or (r.scope_type='activity' and r.scope_id='need_offer')
        or (r.scope_type='global' and r.scope_id='global'))
  loop
    if v_row.identity_required and not exists(select 1 from public.kyc_verifications k
      where k.user_id=p_user_id and k.status='approved' and (k.expires_at is null or k.expires_at>now()))
    then v_missing:=array_append(v_missing,'country_identity_verification:'||upper(p_country_code)); end if;
    if v_row.phone_required and not exists(select 1 from public.profiles p
      where p.id=p_user_id and p.phone_verified_at is not null)
    then v_missing:=array_append(v_missing,'country_phone_verification:'||upper(p_country_code)); end if;
    if v_row.provider_verification_required and not exists(select 1 from public.provider_capabilities pc
      where pc.user_id=p_user_id and pc.capability_slug=p_capability_slug
        and pc.verification_level='provider_verified'
        and private.provider_capability_evidence_is_approved(pc.id))
    then v_missing:=array_append(v_missing,'country_provider_verification:'||upper(p_country_code)); end if;
    for v_key in select jsonb_array_elements_text(v_row.evidence_requirements) loop
      if not exists(select 1 from public.provider_capabilities pc
          join public.provider_capability_evidence e on e.provider_capability_id=pc.id
          where pc.user_id=p_user_id and pc.capability_slug=p_capability_slug
            and e.requirement_key=v_key and e.status='approved'
            and (e.expires_at is null or e.expires_at>now())) then
        v_missing:=array_append(v_missing,'country_evidence:'||upper(p_country_code)||':'||v_key);
      end if;
    end loop;
  end loop;
  return jsonb_build_object('allowed',cardinality(v_missing)=0,'missing',to_jsonb(v_missing));
end $$;
revoke all on function private.check_country_verification_requirements(uuid,text,text,text,text) from public,anon;
revoke all on function private.check_country_verification_requirements(uuid,text,text,text,text) from authenticated;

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
  v_active_points integer;
  v_check jsonb;
  v_country text;
begin
  select * into v_pc from public.provider_capabilities where id = p_capability_id;
  if not found then return jsonb_build_object('status','missing','missing',jsonb_build_array('capability')); end if;
  select n.category_slug, n.verification_policy into v_category, v_verification_policy
  from public.need_capabilities n where n.slug = v_pc.capability_slug and n.is_active;
  if v_category is null then return jsonb_build_object('status','missing','missing',jsonb_build_array('capability_unavailable')); end if;
  select coalesce(v_pc.identity_type, cp.provider_type, 'individual') into v_identity
  from public.provider_category_profiles cp
  where cp.user_id = v_pc.user_id and cp.category_slug = v_category;
  v_identity := coalesce(v_identity, v_pc.identity_type, 'individual');
  select * into v_cfg from public.provider_activation_policy where singleton;
  v_plan := private.active_provider_plan(v_pc.user_id);
  v_allowance := case when v_identity = 'company' then v_cfg.company_allowance else v_cfg.individual_allowance end;

  if v_pc.activation_status = 'suspended'
     or coalesce(v_pc.metadata->>'is_suspended','false') = 'true'
     or coalesce(v_pc.metadata->>'is_paused','false') = 'true' then
    v_missing := array_append(v_missing, 'suspended');
  end if;
  if not exists (select 1 from public.kyc_verifications k where k.user_id = v_pc.user_id
      and k.status = 'approved' and (k.expires_at is null or k.expires_at > now())) then
    v_missing := array_append(v_missing, 'identity_verification');
  end if;
  if v_identity = 'company' and (
    not exists (select 1 from public.provider_company_verification_submissions s
      where s.user_id = v_pc.user_id and s.category_slug = v_category
        and s.document_type = 'business_registration' and s.status = 'approved')
    or not exists (select 1 from public.provider_company_verification_submissions s
      where s.user_id = v_pc.user_id and s.category_slug = v_category
        and s.document_type = 'business_licence' and s.status = 'approved')
  ) then v_missing := array_append(v_missing, 'company_verification'); end if;
  if v_verification_policy = 'required_proof' and not private.provider_capability_evidence_is_approved(v_pc.id)
  then v_missing := array_append(v_missing, 'capability_verification'); end if;
  if v_plan is distinct from (case when v_identity = 'company' then v_cfg.company_plan else v_cfg.individual_plan end)
  then v_missing := array_append(v_missing, case when v_identity = 'company' then 'pro_subscription' else 'provider_subscription' end); end if;
  if not private.category_plan_is_allowed(v_category,v_plan) then
    v_missing:=array_append(v_missing,'category_plan_not_allowed');
  end if;

  v_check := private.check_verification_requirement(v_pc.user_id, 'need_offer', v_category, v_pc.capability_slug);
  if not coalesce((v_check->>'allowed')::boolean, false) then
    v_missing := v_missing || array(select jsonb_array_elements_text(coalesce(v_check->'missing_requirements','[]'::jsonb)));
  end if;
  select p.country into v_country from public.profiles p where p.id=v_pc.user_id;
  v_check:=private.check_country_verification_requirements(v_pc.user_id,v_country,v_category,
    v_pc.capability_slug,v_identity);
  if not coalesce((v_check->>'allowed')::boolean,false) then
    v_missing:=v_missing || array(select jsonb_array_elements_text(coalesce(v_check->'missing','[]'::jsonb)));
  end if;

  select coalesce(sum(coalesce((v_cfg.tier_costs->>upper(coalesce(c.verification_tier,'B')))::integer,0)),0)
    into v_active_points
  from public.provider_capabilities pc
  join public.need_capabilities n on n.slug = pc.capability_slug
  join public.need_categories c on c.slug = n.category_slug
  where pc.user_id = v_pc.user_id and pc.is_active and pc.activation_status = 'active'
    and coalesce(pc.identity_type,(select cp.provider_type from public.provider_category_profiles cp
      where cp.user_id = pc.user_id and cp.category_slug = n.category_slug limit 1),'individual') = v_identity;
  if v_active_points > v_allowance then v_missing := array_append(v_missing,'activation_allowance_exceeded'); end if;
  if exists (select 1 from public.provider_activation_restrictions r where r.category_slug = v_category and r.restricted)
  then v_missing := array_append(v_missing,'category_restricted'); end if;
  return jsonb_build_object('status', case when cardinality(v_missing)=0 then 'ready' else 'ineligible' end,
    'missing',to_jsonb(v_missing),'provider_type',v_identity,'active_plan',v_plan,
    'required_plan',case when v_identity='company' then v_cfg.company_plan else v_cfg.individual_plan end);
end;
$$;
revoke all on function private.provider_activation_missing(uuid) from public,anon,authenticated;

-- Recheck identity, regulatory verification, exact plan, and point budget in
-- the same transaction that flips the capability state.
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
  v_cfg public.provider_activation_policy%rowtype;
  v_missing jsonb;
begin
  if v_user is null then raise exception 'Authentication is required to activate a provider service.' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text,846201));
  select * into v_pc from public.provider_capabilities where id=p_capability_id and user_id=v_user for update;
  if not found then raise exception 'Registered provider service was not found.' using errcode='P0002'; end if;
  select n.category_slug, upper(coalesce(c.verification_tier,'B')) into v_category,v_tier
  from public.need_capabilities n join public.need_categories c on c.slug=n.category_slug
  where n.slug=v_pc.capability_slug and n.is_active and c.is_active;
  if v_category is null then raise exception 'This provider service is not available for activation.' using errcode='P0215'; end if;
  select cp.provider_type into v_identity from public.provider_category_profiles cp
    where cp.user_id=v_user and cp.category_slug=v_category for update;
  if v_identity is null or (v_pc.identity_type is not null and v_pc.identity_type is distinct from v_identity) then
    raise exception 'Switch to this service category identity before activating it.' using errcode='P0216';
  end if;
  if not private.category_is_enabled_for_country(v_category,(select p.country from public.profiles p where p.id=v_user)) then
    raise exception 'This category is unavailable in your market.' using errcode='P0215';
  end if;
  select * into v_cfg from public.provider_activation_policy where singleton;
  v_cost := coalesce((v_cfg.tier_costs->>v_tier)::integer,0);
  if v_cost <= 0 then raise exception 'Activation cost is not configured for this category tier.' using errcode='P0215'; end if;
  v_allowance := case when v_identity='company' then v_cfg.company_allowance else v_cfg.individual_allowance end;
  v_missing := private.provider_activation_missing(p_capability_id)->'missing';
  if jsonb_array_length(v_missing)>0 then
    raise exception 'Provider activation is not eligible: %',v_missing::text using errcode='P0215';
  end if;
  select coalesce(sum(coalesce((v_cfg.tier_costs->>upper(coalesce(c.verification_tier,'B')))::integer,0)),0)
  into v_used from public.provider_capabilities pc
    join public.need_capabilities n on n.slug=pc.capability_slug
    join public.need_categories c on c.slug=n.category_slug
  where pc.user_id=v_user and pc.is_active and pc.activation_status='active'
    and pc.id<>p_capability_id
    and coalesce(pc.identity_type,(select cp.provider_type from public.provider_category_profiles cp
      where cp.user_id=pc.user_id and cp.category_slug=n.category_slug limit 1))=v_identity;
  if v_used+v_cost>v_allowance then
    raise exception 'Activation exceeds the % point allowance by % point(s).',v_allowance,v_used+v_cost-v_allowance
      using errcode='P0215', detail=jsonb_build_object('used_points',v_used,'requested_points',v_cost,
        'allowance',v_allowance,'additional_points_needed',v_used+v_cost-v_allowance)::text;
  end if;
  update public.provider_capabilities set is_active=true,activation_status='active',activated_at=now(),
    identity_type=v_identity,deactivated_at=null,deactivation_reason=null,activation_updated_at=now() where id=p_capability_id;
  insert into public.provider_activation_history(user_id,provider_capability_id,action,reason,performed_by)
  values(v_user,p_capability_id,'activated','server_eligibility_and_allowance_passed',v_user);
  return jsonb_build_object('status','active','used_points',v_used+v_cost,'allowance',v_allowance,
    'remaining_points',v_allowance-v_used-v_cost,'activation_cost',v_cost);
end;
$$;
revoke all on function public.activate_provider_capability(uuid) from public,anon;
grant execute on function public.activate_provider_capability(uuid) to authenticated;

-- Offer guard runs before existing offer count, terms, and acceptance workflow
-- triggers. needs_requests is the only valid offer target: recommendations and
-- interest records have no accepted request_type or request ID.
create or replace function private.require_eligible_provider_need_offer()
returns trigger language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_need public.needs_requests%rowtype;
  v_provider_country text;
  v_plan text;
  v_capability public.provider_capabilities%rowtype;
  v_identity text;
  v_status jsonb;
  v_check jsonb;
  v_cfg public.provider_activation_policy%rowtype;
  v_found boolean := false;
  v_last_missing jsonb := '[]'::jsonb;
  v_country_check jsonb;
  v_request_country_check jsonb;
begin
  if v_user is null then raise exception 'Authentication is required to make an offer.' using errcode='42501'; end if;
  if new.offer_maker_id is distinct from v_user then
    raise exception 'An offer can only be submitted for the authenticated user.' using errcode='42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text,846201));
  select * into v_need from public.needs_requests where request_id=new.need_id for update;
  if not found or v_need.requester_id is null
    or coalesce(v_need.request_type,'') not in ('general','loan','forex') then
    raise exception 'Offers can only be made on genuine marketplace requests.' using errcode='P0201';
  end if;
  if v_need.status <> 'active' or (v_need.expires_at is not null and v_need.expires_at<=now())
    or coalesce(v_need.admin_review_status,'clear')<>'clear' then
    raise exception 'This request is expired, matched, unavailable, or under review.' using errcode='P0202';
  end if;
  if v_need.requester_id=v_user then raise exception 'You cannot make an offer on your own request.' using errcode='P0205'; end if;
  if exists(select 1 from public.user_blocks b where
      (b.blocker_id=v_user and b.blocked_id=v_need.requester_id)
      or (b.blocker_id=v_need.requester_id and b.blocked_id=v_user)) then
    raise exception 'You cannot participate in this request because one participant has blocked the other.' using errcode='P0207';
  end if;
  if not exists(select 1 from public.kyc_verifications k where k.user_id=v_user and k.status='approved'
      and (k.expires_at is null or k.expires_at>now())) then
    raise exception 'Current approved identity verification is required to make offers.' using errcode='P0208';
  end if;
  select p.country into v_provider_country from public.profiles p where p.id=v_user;
  if v_need.category_slug is null
    or not exists(select 1 from public.need_categories c where c.slug=v_need.category_slug and c.is_active)
    or not private.category_is_enabled_for_country(v_need.category_slug,v_need.country)
    or not private.category_is_enabled_for_country(v_need.category_slug,v_provider_country) then
    raise exception 'This category is not enabled in the request or provider market.' using errcode='P0215';
  end if;
  v_plan:=private.active_provider_plan(v_user);
  select * into v_cfg from public.provider_activation_policy where singleton;

  for v_capability in
    select pc.* from public.provider_capabilities pc
      join public.need_capabilities n on n.slug=pc.capability_slug
      join public.provider_category_profiles cp on cp.user_id=pc.user_id and cp.category_slug=n.category_slug
    where pc.user_id=v_user and pc.is_active and pc.activation_status='active'
      and coalesce(pc.identity_type,cp.provider_type)=cp.provider_type
      and ((v_need.capability_slug is not null and pc.capability_slug=v_need.capability_slug)
        or (v_need.capability_slug is null and n.category_slug=v_need.category_slug))
    order by pc.activated_at nulls last,pc.created_at
  loop
    v_found:=true;
    select cp.provider_type into v_identity from public.provider_category_profiles cp
      join public.need_capabilities n on n.category_slug=cp.category_slug
      where cp.user_id=v_user and n.slug=v_capability.capability_slug limit 1;
    if v_plan is distinct from (case when v_identity='company' then v_cfg.company_plan else v_cfg.individual_plan end) then
      v_last_missing:=jsonb_build_array(case when v_identity='company' then 'pro_subscription' else 'provider_subscription' end);
      continue;
    end if;
    if not private.category_plan_is_allowed(v_need.category_slug,v_plan) then
      v_last_missing:=jsonb_build_array('category_plan_not_allowed');
      continue;
    end if;
    v_status:=private.provider_activation_missing(v_capability.id);
    v_check:=private.check_verification_requirement(v_user,'need_offer',v_need.category_slug,v_capability.capability_slug);
    v_country_check:=private.check_country_verification_requirements(v_user,v_provider_country,
      v_need.category_slug,v_capability.capability_slug,v_identity);
    if upper(coalesce(v_need.country,''))<>upper(coalesce(v_provider_country,'')) then
      v_request_country_check:=private.check_country_verification_requirements(v_user,v_need.country,
        v_need.category_slug,v_capability.capability_slug,v_identity);
    else
      v_request_country_check:='{"allowed":true,"missing":[]}'::jsonb;
    end if;
    if jsonb_array_length(v_status->'missing')=0 and coalesce((v_check->>'allowed')::boolean,false)
      and coalesce((v_country_check->>'allowed')::boolean,false)
      and coalesce((v_request_country_check->>'allowed')::boolean,false)
      then
      new.status:='pending';
      new.accepted_at:=null;
      new.terms_locked_at:=now();
      return new;
    end if;
    v_last_missing:=coalesce(v_status->'missing','[]'::jsonb) ||
      coalesce(v_check->'missing_requirements','[]'::jsonb) ||
      coalesce(v_country_check->'missing','[]'::jsonb) ||
      coalesce(v_request_country_check->'missing','[]'::jsonb);
  end loop;

  if not v_found then
    raise exception 'An activated matching provider capability is required to make this offer.' using errcode='P0215';
  end if;
  raise exception 'Provider offer eligibility requirements are not satisfied: %',v_last_missing::text using errcode='P0215';
end;
$$;
drop trigger if exists trg_a_provider_offer_eligibility on public.need_offers;
create trigger trg_a_provider_offer_eligibility before insert on public.need_offers
  for each row execute function private.require_eligible_provider_need_offer();
revoke all on function private.require_eligible_provider_need_offer() from public,anon,authenticated;

-- Expiry/cancellation turns off active rows but keeps every registration and
-- related record. Renewal retries previously activated rows in stable order;
-- only currently eligible services that fit the live allowance are restored.
create or replace function private.enforce_subscription_activation_lifecycle()
returns trigger language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid;
  v_active boolean;
  v_cap public.provider_capabilities%rowtype;
  v_status jsonb;
begin
  if tg_op='DELETE' then v_user:=old.user_id; else v_user:=new.user_id; end if;
  if v_user is null then if tg_op='DELETE' then return old; else return new; end if; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text,846201));
  if tg_op='DELETE' then
    v_active:=false;
  else
    v_active:=new.status::text='active' and (new.expires_at is null or new.expires_at>now());
  end if;
  if not v_active then
    update public.provider_capabilities pc set is_active=false,activation_status='expired',
      deactivated_at=now(),deactivation_reason='subscription_inactive',activation_updated_at=now()
    where pc.user_id=v_user and pc.activation_status<>'suspended';
    insert into public.provider_activation_history(user_id,provider_capability_id,action,reason,performed_by)
    select v_user,pc.id,'expired','subscription_inactive',null from public.provider_capabilities pc
      where pc.user_id=v_user and pc.activation_status='expired';
    if tg_op='DELETE' then return old; else return new; end if;
  end if;

  -- If the active plan changed, stop capabilities whose current identity no
  -- longer matches that subscription before considering any restoration.
  update public.provider_capabilities pc set is_active=false,activation_status='expired',
    deactivated_at=now(),deactivation_reason='subscription_identity_mismatch',activation_updated_at=now()
  from public.need_capabilities n,public.provider_category_profiles cp,public.provider_activation_policy cfg
  where pc.user_id=v_user and n.slug=pc.capability_slug and cp.user_id=pc.user_id
    and cp.category_slug=n.category_slug and cfg.singleton and pc.is_active
    and ((cp.provider_type='company' and new.plan::text<>cfg.company_plan)
      or (cp.provider_type='individual' and new.plan::text<>cfg.individual_plan));

  for v_cap in select pc.* from public.provider_capabilities pc
      join public.need_capabilities n on n.slug=pc.capability_slug
      join public.provider_category_profiles cp on cp.user_id=pc.user_id and cp.category_slug=n.category_slug
    where pc.user_id=v_user and pc.activation_status='expired' and pc.activated_at is not null
      and pc.identity_type=cp.provider_type
      and coalesce(pc.metadata->>'is_suspended','false')<>'true'
    order by pc.activated_at,pc.created_at,pc.id for update
  loop
    update public.provider_capabilities set is_active=true,activation_status='active',
      deactivated_at=null,deactivation_reason=null,activation_updated_at=now() where id=v_cap.id;
    v_status:=private.provider_activation_missing(v_cap.id);
    if jsonb_array_length(coalesce(v_status->'missing','[]'::jsonb))>0 then
      update public.provider_capabilities set is_active=false,activation_status='expired',
        deactivated_at=now(),deactivation_reason='renewal_eligibility_failed',activation_updated_at=now()
        where id=v_cap.id;
    else
      insert into public.provider_activation_history(user_id,provider_capability_id,action,reason,performed_by)
      values(v_user,v_cap.id,'renewed','renewed_subscription_and_current_policy',null);
    end if;
  end loop;
  return new;
end;
$$;
drop trigger if exists trg_subscription_activation_lifecycle on public.subscriptions;
create trigger trg_subscription_activation_lifecycle after insert or update or delete on public.subscriptions
  for each row execute function private.enforce_subscription_activation_lifecycle();

-- Acquire the same per-user lock before the subscription row changes so offers
-- cannot observe an old active plan while expiry/cancellation is committing.
create or replace function private.lock_provider_subscription_lifecycle()
returns trigger language plpgsql security definer
set search_path=public,private,pg_temp as $$
declare v_first uuid; v_second uuid;
begin
  if tg_op='INSERT' then v_first:=new.user_id;
  elsif tg_op='DELETE' then v_first:=old.user_id;
  else
    v_first:=least(old.user_id,new.user_id);
    v_second:=greatest(old.user_id,new.user_id);
  end if;
  if v_first is not null then perform pg_advisory_xact_lock(hashtextextended(v_first::text,846201)); end if;
  if v_second is not null and v_second is distinct from v_first then
    perform pg_advisory_xact_lock(hashtextextended(v_second::text,846201));
  end if;
  if tg_op='DELETE' then return old; else return new; end if;
end $$;
drop trigger if exists trg_provider_subscription_lock on public.subscriptions;
create trigger trg_provider_subscription_lock before insert or update or delete on public.subscriptions
  for each row execute function private.lock_provider_subscription_lifecycle();

-- Identity switching keeps its existing review flow and registration records,
-- but now requires the explicit confirmation flag and correct subscription.
revoke all on function private.switch_provider_identity_internal(text,text,jsonb) from public,anon,authenticated;
drop function if exists public.switch_provider_identity(text,text,jsonb);
create function public.switch_provider_identity(
  p_category_slug text,p_to_identity text,p_presentation jsonb,p_confirm boolean
) returns jsonb language plpgsql security definer
set search_path=public,private,pg_temp as $$
declare
  v_user uuid:=auth.uid();
  v_from text;
  v_plan text;
  v_cfg public.provider_activation_policy%rowtype;
  v_result jsonb;
  v_cap public.provider_capabilities%rowtype;
  v_restored integer:=0;
begin
  if v_user is null then raise exception 'Not authenticated.' using errcode='42501'; end if;
  if p_confirm is distinct from true then raise exception 'Explicit confirmation is required to switch provider identity.' using errcode='P0216'; end if;
  if p_to_identity not in ('individual','company') then raise exception 'Invalid provider identity.' using errcode='P0216'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text,846201));
  select provider_type into v_from from public.provider_category_profiles
    where user_id=v_user and category_slug=p_category_slug for update;
  if v_from is null or v_from=p_to_identity then raise exception 'Identity switch is unavailable.' using errcode='P0216'; end if;
  select * into v_cfg from public.provider_activation_policy where singleton;
  v_plan:=private.active_provider_plan(v_user);
  if v_plan is distinct from (case when p_to_identity='company' then v_cfg.company_plan else v_cfg.individual_plan end) then
    raise exception 'The % subscription is required before switching to this identity.',
      case when p_to_identity='company' then 'Pro' else 'Provider' end using errcode='P0215';
  end if;

  v_result:=private.switch_provider_identity_internal(p_category_slug,p_to_identity,coalesce(p_presentation,'{}'::jsonb));
  -- The legacy switch routine deactivates old services and provisionally turns
  -- on target registrations. Reset those rows, then explicitly restore only
  -- previously activated services through the same points/verification RPC.
  update public.provider_capabilities pc set is_active=false,activation_updated_at=now()
  from public.need_capabilities n where n.slug=pc.capability_slug and pc.user_id=v_user
    and n.category_slug=p_category_slug and n.capability_type='service';
  for v_cap in select pc.* from public.provider_capabilities pc
    join public.need_capabilities n on n.slug=pc.capability_slug
    where pc.user_id=v_user and n.category_slug=p_category_slug and n.capability_type='service'
      and pc.identity_type=p_to_identity and pc.activation_status='active'
    order by pc.activated_at nulls last,pc.created_at,pc.id for update
  loop
    begin
      perform public.activate_provider_capability(v_cap.id);
      v_restored:=v_restored+1;
    exception when sqlstate 'P0215' then
      update public.provider_capabilities set is_active=false,activation_status='expired',
        deactivated_at=now(),deactivation_reason='identity_switch_eligibility_failed',activation_updated_at=now()
        where id=v_cap.id;
    end;
  end loop;
  return v_result || jsonb_build_object('restored_eligible_capabilities',v_restored);
end;
$$;
revoke all on function public.switch_provider_identity(text,text,jsonb,boolean) from public,anon;
grant execute on function public.switch_provider_identity(text,text,jsonb,boolean) to authenticated;

-- Retain owner access to all registrations while exposing only currently
-- eligible capabilities to other marketplace participants. This also closes
-- the natural-expiry gap in the older market-only SELECT policy.
drop policy if exists "Provider capabilities visible for active market categories" on public.provider_capabilities;
drop policy if exists "Provider capabilities viewable by all" on public.provider_capabilities;
create policy provider_capabilities_owner_or_eligible_select on public.provider_capabilities
  for select to authenticated using (
    user_id=auth.uid() or private.is_admin() or (
      is_active and activation_status='active'
      and coalesce(private.provider_activation_missing(id)->'missing','[]'::jsonb)='[]'::jsonb
      and private.provider_service_is_market_visible(capability_slug,user_id,auth.uid())
    )
  );

create or replace view public.v_provider_badges as
select pc.user_id,pc.capability_slug,nc.name as capability_name,nc.category_slug,
       category.name as category_name,category.icon as category_icon,
       pc.verification_level,
       coalesce(k.status='approved' and (k.expires_at is null or k.expires_at>now()),false) as kyc_verified,
       p.phone_verified_at is not null as phone_verified
from public.provider_capabilities pc
join public.need_capabilities nc on nc.slug=pc.capability_slug
join public.need_categories category on category.slug=nc.category_slug
join public.profiles p on p.id=pc.user_id
left join public.kyc_verifications k on k.user_id=pc.user_id
where category.is_active and nc.is_active and pc.is_active and pc.activation_status='active'
  and coalesce(private.provider_activation_missing(pc.id)->'missing','[]'::jsonb)='[]'::jsonb
  and private.provider_service_is_market_visible(pc.capability_slug,pc.user_id,auth.uid());

-- Matching discovery omits capabilities that no longer satisfy the live plan,
-- verification, activation budget, market, or country requirements.
create or replace function public.get_provider_opportunities(p_user_id uuid default null,p_limit int default 20)
returns table(capability_slug text,capability_name text,category_slug text,category_name text,
 category_icon text,open_needs_count bigint,latest_need_id uuid,latest_need_title text,
 latest_need_budget bigint,latest_need_currency text,latest_need_location text,latest_need_created_at timestamptz)
language plpgsql security definer set search_path=public,private,pg_temp as $$
declare v_caller uuid:=coalesce(p_user_id,auth.uid()); v_provider_country text;
begin
  if v_caller is null or (v_caller<>auth.uid() and not private.is_admin()) then return; end if;
  select country into v_provider_country from public.profiles where id=v_caller;
  return query with eligible_caps as (
    select pc.capability_slug,coalesce(pc.identity_type,'individual') identity_type,
      n.name capability_name,n.category_slug,c.name category_name,c.icon category_icon
    from public.provider_capabilities pc join public.need_capabilities n on n.slug=pc.capability_slug
      join public.need_categories c on c.slug=n.category_slug
    where pc.user_id=v_caller and pc.is_active and pc.activation_status='active'
      and coalesce(private.provider_activation_missing(pc.id)->'missing','[]'::jsonb)='[]'::jsonb
      and private.category_is_enabled_for_country(c.slug,v_provider_country)
  ), matches as (
    select ec.capability_slug,r.request_id,r.title,r.budget,r.currency,r.location,r.listed_at
    from eligible_caps ec join public.needs_requests r
      on r.capability_slug=ec.capability_slug or (r.capability_slug is null and r.category_slug=ec.category_slug)
    where r.request_type in ('general','loan','forex') and r.status='active'
      and (r.expires_at is null or r.expires_at>now()) and coalesce(r.admin_review_status,'clear')='clear'
      and r.requester_id is distinct from v_caller
      and private.category_is_enabled_for_country(ec.category_slug,r.country)
      and coalesce(private.check_country_verification_requirements(v_caller,r.country,ec.category_slug,
        ec.capability_slug,ec.identity_type)->'missing','[]'::jsonb)='[]'::jsonb
      and not exists(select 1 from public.user_blocks b where
        (b.blocker_id=v_caller and b.blocked_id=r.requester_id) or (b.blocker_id=r.requester_id and b.blocked_id=v_caller))
      and not exists(select 1 from public.need_offers o where o.need_id=r.request_id and o.offer_maker_id=v_caller)
  ), counts as (select m.capability_slug,count(*) cnt from matches m group by m.capability_slug)
  select ec.capability_slug,ec.capability_name,ec.category_slug,ec.category_name,ec.category_icon,ct.cnt,
    latest.request_id,latest.title,latest.budget,latest.currency,latest.location,latest.listed_at
  from counts ct join eligible_caps ec on ec.capability_slug=ct.capability_slug
  cross join lateral(select m.request_id,m.title,m.budget,m.currency,m.location,m.listed_at from matches m
    where m.capability_slug=ct.capability_slug order by m.listed_at desc limit 1) latest
  order by ct.cnt desc,latest.listed_at desc limit p_limit;
end $$;
revoke all on function public.get_provider_opportunities(uuid,int) from public,anon;
grant execute on function public.get_provider_opportunities(uuid,int) to authenticated;

notify pgrst,'reload schema';
commit;
