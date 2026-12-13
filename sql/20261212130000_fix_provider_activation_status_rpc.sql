-- Fix runtime table-alias bug (p.tier_costs -> v_policy.tier_costs) in
-- public.get_provider_activation_status(uuid).
begin;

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
  select * into v_pc from public.provider_capabilities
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

  select * into v_policy from public.provider_activation_policy where singleton;
  v_cost := coalesce((v_policy.tier_costs->>v_tier)::integer, 0);
  v_allowance := case
    when v_identity = 'company' then v_policy.company_allowance
    else v_policy.individual_allowance
  end;
  v_plan := private.active_provider_plan(v_pc.user_id);

  select coalesce(
    sum(coalesce((v_policy.tier_costs->>upper(coalesce(c.verification_tier, 'B')))::integer, 0)),
    0
  )
    into v_used
  from public.provider_capabilities pc
  join public.need_capabilities n on n.slug = pc.capability_slug
  join public.need_categories c on c.slug = n.category_slug
  where pc.user_id = v_pc.user_id
    and pc.is_active
    and pc.activation_status = 'active'
    and coalesce(
      pc.identity_type,
      (select cp.provider_type
       from public.provider_category_profiles cp
       where cp.user_id = pc.user_id and cp.category_slug = n.category_slug
       limit 1),
      'individual'
    ) = v_identity;

  v_base := private.provider_activation_missing(p_capability_id);
  select coalesce(jsonb_agg(m.value), '[]'::jsonb)
    into v_missing
  from jsonb_array_elements_text(v_base->'missing') m(value)
  where m.value not in ('provider_subscription', 'pro_subscription');

  if (v_identity = 'company' and v_plan <> v_policy.company_plan)
     or (v_identity <> 'company' and v_plan <> v_policy.individual_plan) then
    v_missing := v_missing || jsonb_build_array(
      case when v_identity = 'company' then 'pro_subscription' else 'provider_subscription' end
    );
  end if;

  v_points_needed := greatest(
    v_used + case when v_pc.activation_status = 'active' then 0 else v_cost end - v_allowance,
    0
  );

  return v_base || jsonb_build_object(
    'status', case
      when v_missing ? 'suspended' then 'suspended'
      when v_missing ? 'identity_verification'
        or v_missing ? 'company_verification'
        or v_missing ? 'capability_verification' then 'verification_required'
      when v_missing ? 'provider_subscription'
        or v_missing ? 'pro_subscription' then 'subscription_required'
      when exists(
        select 1 from public.provider_activation_restrictions r
        where r.category_slug = v_category and r.restricted
      ) then 'restricted'
      when v_points_needed > 0 then 'activation_limit_reached'
      else 'ready'
    end,
    'missing', v_missing,
    'active_plan', v_plan,
    'required_plan', case
      when v_identity = 'company' then v_policy.company_plan
      else v_policy.individual_plan
    end,
    'category_tier', v_tier,
    'activation_cost', v_cost,
    'used_points', v_used,
    'allowance', v_allowance,
    'remaining_points', greatest(v_allowance - v_used, 0),
    'additional_points_needed', v_points_needed,
    'restricted', exists(
      select 1 from public.provider_activation_restrictions r
      where r.category_slug = v_category and r.restricted
    )
  );
end;
$$;

revoke all on function public.get_provider_activation_status(uuid) from public, anon;
grant execute on function public.get_provider_activation_status(uuid) to authenticated;

notify pgrst, 'reload schema';
commit;
