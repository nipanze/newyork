-- Provider services with no required proof activate automatically once their
-- identity-specific plan and remaining activation requirements are satisfied.
-- Activation plans remain Provider for individuals and Pro for companies.
-- Offers by any active matching service require only a paid Provider plan.

create or replace function private.provider_offer_activation_status(p_capability_id uuid)
returns jsonb language plpgsql stable security definer
set search_path=public,private,pg_temp as $$
declare
  v_status jsonb;
  v_missing jsonb;
begin
  v_status:=private.provider_activation_missing(p_capability_id);
  select coalesce(jsonb_agg(to_jsonb(m.value)), '[]'::jsonb) into v_missing
  from jsonb_array_elements_text(coalesce(v_status->'missing','[]'::jsonb)) m(value)
  where m.value not in ('provider_subscription','pro_subscription','category_plan_not_allowed');
  return v_status || jsonb_build_object('missing',v_missing);
end;
$$;
revoke all on function private.provider_offer_activation_status(uuid) from public,anon,authenticated;

create or replace function private.auto_activate_no_proof_provider_services(p_user_id uuid)
returns void language plpgsql security definer
set search_path=public,private,pg_temp as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_status jsonb;
  v_cfg public.provider_activation_policy%rowtype;
  v_category text;
  v_tier text;
  v_cost integer;
  v_allowance integer;
  v_used integer;
begin
  if p_user_id is null then return; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text,846201));
  select * into v_cfg from public.provider_activation_policy where singleton;
  for v_pc in
    select pc.*
    from public.provider_capabilities pc
    join public.need_capabilities n on n.slug=pc.capability_slug
    where pc.user_id=p_user_id
      and pc.identity_type is not null
      and pc.activation_status='inactive'
      and pc.activated_at is null
      and n.capability_type='service'
      and coalesce(n.verification_policy,'none')<>'required_proof'
    order by pc.created_at,pc.id
    for update of pc
  loop
    v_status:=private.provider_activation_missing(v_pc.id);
    select n.category_slug,upper(coalesce(c.verification_tier,'B'))
      into v_category,v_tier
    from public.need_capabilities n
    join public.need_categories c on c.slug=n.category_slug
    where n.slug=v_pc.capability_slug;
    v_cost:=coalesce((v_cfg.tier_costs->>v_tier)::integer,0);
    v_allowance:=case when v_pc.identity_type='company'
      then v_cfg.company_allowance else v_cfg.individual_allowance end;
    select coalesce(sum(coalesce((v_cfg.tier_costs->>upper(coalesce(c.verification_tier,'B')))::integer,0)),0)
      into v_used
    from public.provider_capabilities active_pc
    join public.need_capabilities n on n.slug=active_pc.capability_slug
    join public.need_categories c on c.slug=n.category_slug
    where active_pc.user_id=p_user_id and active_pc.is_active
      and active_pc.activation_status='active'
      and coalesce(active_pc.identity_type,(select cp.provider_type
        from public.provider_category_profiles cp
        where cp.user_id=active_pc.user_id and cp.category_slug=n.category_slug limit 1),'individual')=v_pc.identity_type;
    if coalesce(v_status->'missing','[]'::jsonb)='[]'::jsonb
       and v_cost>0 and v_used+v_cost<=v_allowance then
      update public.provider_capabilities
      set is_active=true,activation_status='active',activated_at=now(),
          deactivated_at=null,deactivation_reason=null,activation_updated_at=now()
      where id=v_pc.id;
      insert into public.provider_activation_history(user_id,provider_capability_id,action,reason,performed_by)
      values(p_user_id,v_pc.id,'activated','automatic_no_proof_activation',null);
    end if;
  end loop;
end;
$$;
revoke all on function private.auto_activate_no_proof_provider_services(uuid) from public,anon,authenticated;

create or replace function private.auto_activate_no_proof_service_after_capability_write()
returns trigger language plpgsql security definer
set search_path=public,private,pg_temp as $$
declare v_user uuid;
begin
  v_user:=new.user_id;
  if new.identity_type is not null and new.activation_status='inactive' and new.activated_at is null then
    perform private.auto_activate_no_proof_provider_services(v_user);
  end if;
  return new;
end;
$$;
revoke all on function private.auto_activate_no_proof_service_after_capability_write() from public,anon,authenticated;
drop trigger if exists trg_auto_activate_no_proof_service on public.provider_capabilities;
create trigger trg_auto_activate_no_proof_service
after insert or update on public.provider_capabilities
for each row execute function private.auto_activate_no_proof_service_after_capability_write();

create or replace function private.auto_activate_no_proof_service_after_subscription_write()
returns trigger language plpgsql security definer
set search_path=public,private,pg_temp as $$
begin
  if tg_op<>'DELETE' and new.status::text='active'
     and (new.expires_at is null or new.expires_at>now())
     and new.plan::text in ('lender','provider','pro') then
    perform private.auto_activate_no_proof_provider_services(new.user_id);
  end if;
  return new;
end;
$$;
revoke all on function private.auto_activate_no_proof_service_after_subscription_write() from public,anon,authenticated;
drop trigger if exists zz_auto_activate_no_proof_provider_services on public.subscriptions;
create trigger zz_auto_activate_no_proof_provider_services
after insert or update on public.subscriptions
for each row execute function private.auto_activate_no_proof_service_after_subscription_write();

create or replace function public.check_provider_need_offer_eligibility(p_need_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_need public.needs_requests%rowtype;
  v_provider_country text;
  v_cfg public.provider_activation_policy%rowtype;
  v_pc public.provider_capabilities%rowtype;
  v_identity text;
  v_plan text;
  v_status jsonb;
  v_check jsonb;
  v_country_check jsonb;
  v_request_country_check jsonb;
  v_found boolean := false;
  v_missing jsonb := '[]'::jsonb;
  v_reason text := 'not_registered';
begin
  if v_user is null then raise exception 'Authentication is required.' using errcode='42501'; end if;
  select * into v_need from public.needs_requests where request_id=p_need_id;
  if not found or v_need.requester_id is null
    or coalesce(v_need.request_type,'') not in ('general','loan','forex') then
    return jsonb_build_object('eligible',false,'reason','unavailable');
  end if;
  if v_need.status <> 'active' or (v_need.expires_at is not null and v_need.expires_at<=now())
    or coalesce(v_need.admin_review_status,'clear')<>'clear' or v_need.requester_id=v_user then
    return jsonb_build_object('eligible',false,'reason','unavailable');
  end if;
  select p.country into v_provider_country from public.profiles p where p.id=v_user;
  v_plan:=private.active_provider_plan(v_user);
  select * into v_cfg from public.provider_activation_policy where singleton;
  for v_pc in
    select pc.* from public.provider_capabilities pc
      join public.need_capabilities n on n.slug=pc.capability_slug
      join public.provider_category_profiles cp on cp.user_id=pc.user_id and cp.category_slug=n.category_slug
    where pc.user_id=v_user and n.capability_type='service'
      and n.category_slug=v_need.category_slug
      and (v_need.capability_slug is null or pc.capability_slug=v_need.capability_slug)
    order by pc.created_at
  loop
    v_found:=true;
    select cp.provider_type into v_identity from public.provider_category_profiles cp
      where cp.user_id=v_user and cp.category_slug=v_need.category_slug;
    if not v_pc.is_active or v_pc.activation_status is distinct from 'active' then
      v_reason:=case when v_pc.activation_status='suspended' then 'unavailable' else 'not_activated' end;
      continue;
    end if;
    if v_plan not in ('lender','provider','pro') then
      v_reason:='subscription_expired'; continue;
    end if;
    v_status:=private.provider_offer_activation_status(v_pc.id);
    v_check:=private.check_verification_requirement(v_user,'need_offer',v_need.category_slug,v_pc.capability_slug);
    v_country_check:=private.check_country_verification_requirements(v_user,v_provider_country,
      v_need.category_slug,v_pc.capability_slug,v_identity);
    if upper(coalesce(v_need.country,''))<>upper(coalesce(v_provider_country,'')) then
      v_request_country_check:=private.check_country_verification_requirements(v_user,v_need.country,
        v_need.category_slug,v_pc.capability_slug,v_identity);
    else
      v_request_country_check:='{"allowed":true,"missing":[]}'::jsonb;
    end if;
    if jsonb_array_length(v_status->'missing')=0
      and coalesce((v_check->>'allowed')::boolean,false)
      and coalesce((v_country_check->>'allowed')::boolean,false)
      and coalesce((v_request_country_check->>'allowed')::boolean,false) then
      return jsonb_build_object('eligible',true,'reason','eligible');
    end if;
    v_missing:=coalesce(v_status->'missing','[]'::jsonb)
      || coalesce(v_check->'missing_requirements','[]'::jsonb)
      || coalesce(v_country_check->'missing','[]'::jsonb)
      || coalesce(v_request_country_check->'missing','[]'::jsonb);
    if v_missing ?| array['provider_subscription','pro_subscription'] then
      v_reason:='subscription_expired';
    elsif v_missing ?| array['capability_verification','identity_verification','company_verification'] then
      v_reason:='verification_pending';
    elsif v_missing ? 'activation_allowance_exceeded' then
      v_reason:='activation_limit_reached';
    else
      v_reason:='not_activated';
    end if;
  end loop;
  if not v_found then v_reason:='not_registered'; end if;
  return jsonb_build_object('eligible',false,'reason',v_reason,'missing',v_missing);
end;
$$;
revoke all on function public.check_provider_need_offer_eligibility(uuid) from public,anon;
grant execute on function public.check_provider_need_offer_eligibility(uuid) to authenticated;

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
    where pc.user_id=v_user and n.capability_type='service'
      and pc.is_active and pc.activation_status='active'
      and coalesce(pc.identity_type,cp.provider_type)=cp.provider_type
      and ((v_need.capability_slug is not null and pc.capability_slug=v_need.capability_slug)
        or (v_need.capability_slug is null and n.category_slug=v_need.category_slug))
    order by pc.activated_at nulls last,pc.created_at
  loop
    v_found:=true;
    select cp.provider_type into v_identity from public.provider_category_profiles cp
      join public.need_capabilities n on n.category_slug=cp.category_slug
      where cp.user_id=v_user and n.slug=v_capability.capability_slug limit 1;
    if v_plan not in ('lender','provider','pro') then
      v_last_missing:=jsonb_build_array('provider_subscription');
      continue;
    end if;
    v_status:=private.provider_offer_activation_status(v_capability.id);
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

notify pgrst,'reload schema';
