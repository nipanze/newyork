-- Need offers require an active provider subscription and a matching,
-- activated capability. Category and country verification rules remain enforced.
-- Global identity KYC is not an additional blanket gate for already activated
-- providers; configured need_offer verification requirements remain authoritative.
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
