-- Read-only precheck for the existing need_offers insert guard. The insert
-- trigger remains authoritative and repeats eligibility in its transaction.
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
    where pc.user_id=v_user and n.category_slug=v_need.category_slug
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
    if v_plan is distinct from (case when v_identity='company' then v_cfg.company_plan else v_cfg.individual_plan end) then
      v_reason:='subscription_expired'; continue;
    end if;
    v_status:=private.provider_activation_missing(v_pc.id);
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
revoke all on function public.check_provider_need_offer_eligibility(uuid) from public, anon;
grant execute on function public.check_provider_need_offer_eligibility(uuid) to authenticated;
