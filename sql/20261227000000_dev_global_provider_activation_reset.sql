-- ============================================================================
-- Nipanze – Global Provider Activation Reset (DEVELOPMENT ENVIRONMENT ONLY)
-- ============================================================================
-- IMPORTANT:
--   DO NOT run this against production (e.g. `main PRODUCTION`).
--   Verify you are connected to the DEVELOPMENT Supabase project before running.
--
-- What this patch does (idempotent, transactional, zero deletions):
--   1. Adds activation lifecycle columns to public.provider_category_activations
--      so historical records are preserved while marking them `inactive`.
--   2. Resets all provider category activations, registration activation states,
--      and non-suspended capability activation states to `inactive` /
--      `not_purchased`, preserving all accounts, profiles, registrations,
--      capabilities, verification documents/decisions, and payment history.
--   3. Updates activation-checking and payment-confirmation functions so only
--      `activation_status = 'active'` grants entitlement, pre-reset payments
--      cannot auto-reactivate categories, and new confirmed payments reactivate
--      the existing row cleanly.
-- ============================================================================

begin;

-- 1. Add non-destructive lifecycle columns to provider_category_activations
alter table public.provider_category_activations
  add column if not exists activation_status text not null default 'active',
  add column if not exists reset_at timestamptz,
  add column if not exists reset_reason text,
  add column if not exists last_payment_id uuid
    references public.category_activation_payments(id) on delete set null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.provider_category_activations'::regclass
      and conname = 'provider_category_activations_activation_status_check'
  ) then
    alter table public.provider_category_activations
      add constraint provider_category_activations_activation_status_check
      check (activation_status in ('active', 'inactive'));
  end if;
end;
$$;

-- 2. Reset all existing activation states (idempotent, zero deletions)
do $$
declare
  v_reset_reason text := 'dev_global_activation_reset_20261227';
  v_accounts_checked bigint := 0;
  v_ledger_reset bigint := 0;
  v_registrations_reset bigint := 0;
  v_capabilities_reset bigint := 0;
begin
  select count(*) into v_accounts_checked
  from public.profiles;

  -- Preserve every historical ledger row; mark all active rows inactive.
  update public.provider_category_activations
  set activation_status = 'inactive',
      reset_at = coalesce(reset_at, now()),
      reset_reason = coalesce(reset_reason, v_reset_reason)
  where activation_status <> 'inactive';
  get diagnostics v_ledger_reset = row_count;

  -- Reset registration activation status while preserving verification status
  -- and respecting existing CHECK constraints on provider_category_registrations.
  update public.provider_category_registrations
  set activation_status = 'not_purchased',
      status = case
        when verification_status = 'approved' then 'verification_approved'
        else status
      end,
      activation_active_at = null,
      updated_at = now()
  where activation_status in ('active', 'payment_confirmed', 'payment_pending')
     or status in ('activation_active', 'payment_confirmed', 'payment_pending');
  get diagnostics v_registrations_reset = row_count;

  -- Deactivate all non-suspended services and jobs while preserving all
  -- verification levels, timestamps, hidden flags, and metadata.
  -- Temporarily disable zz_enforce_provider_service_category_market inside this
  -- transaction so legacy rows whose category is disabled in a market can still
  -- be cleanly deactivated (re-enabled immediately below).
  if exists (
    select 1
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname = 'provider_capabilities'
      and t.tgname = 'zz_enforce_provider_service_category_market'
      and not t.tgisinternal
  ) then
    execute 'alter table public.provider_capabilities disable trigger zz_enforce_provider_service_category_market';
  end if;

  update public.provider_capabilities
  set is_active = false,
      activation_status = 'inactive',
      deactivated_at = coalesce(deactivated_at, now()),
      deactivation_reason = v_reset_reason,
      activation_updated_at = now()
  where (is_active = true or activation_status in ('active', 'ready'))
    and activation_status <> 'suspended';
  get diagnostics v_capabilities_reset = row_count;

  if exists (
    select 1
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname = 'provider_capabilities'
      and t.tgname = 'zz_enforce_provider_service_category_market'
      and not t.tgisinternal
  ) then
    execute 'alter table public.provider_capabilities enable trigger zz_enforce_provider_service_category_market';
  end if;

  raise notice 'DEV RESET COMPLETE: accounts_checked=%, activations_reset=%, registrations_reset=%, capabilities_reset=%',
    v_accounts_checked, v_ledger_reset, v_registrations_reset, v_capabilities_reset;
end;
$$;

-- 3. Enforce activation_status = 'active' and prevent pre-reset payments or
--    verification-only records from auto-reactivating categories.
create or replace function private.activate_provider_category_registration_if_ready(
  p_registration_id uuid
) returns boolean
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_registration public.provider_category_registrations%rowtype;
  v_payment public.category_activation_payments%rowtype;
  v_existing_active_tier text;
  v_existing_reset_at timestamptz;
  v_tier text;
begin
  select * into v_registration
  from public.provider_category_registrations
  where id = p_registration_id
  for update;
  if not found then
    raise exception 'Provider registration was not found.' using errcode = 'P0002';
  end if;

  if v_registration.activation_status in ('active', 'suspended') then
    return true;
  end if;
  if v_registration.verification_status <> 'approved' then
    return false;
  end if;

  -- Only honor an already-ACTIVE category activation row (never an inactive
  -- historical/reset row).
  select activation.tier into v_existing_active_tier
  from public.provider_category_activations activation
  where activation.user_id = v_registration.user_id
    and activation.category_slug = v_registration.category_slug
    and activation.activation_status = 'active'
  order by activation.activated_at asc nulls last
  limit 1;

  if v_existing_active_tier is not null then
    insert into public.provider_category_activations (
      user_id, category_slug, identity_type, tier, points_cost,
      activated_at, activation_status, reset_at, reset_reason
    ) values (
      v_registration.user_id, v_registration.category_slug,
      v_registration.identity_type, v_existing_active_tier, 0,
      now(), 'active', null, null
    )
    on conflict (user_id, category_slug, identity_type) do update
      set activation_status = 'active',
          tier = excluded.tier,
          activated_at = now(),
          reset_at = null,
          reset_reason = null;

    update public.provider_category_registrations
    set status = 'activation_active',
        activation_status = 'active',
        payment_confirmed_at = coalesce(payment_confirmed_at, now()),
        activation_active_at = coalesce(activation_active_at, now()),
        updated_at = now()
    where id = v_registration.id;
    return true;
  end if;

  -- Determine the latest reset timestamp (if any) so pre-reset payments
  -- cannot automatically re-activate a reset category.
  select max(activation.reset_at) into v_existing_reset_at
  from public.provider_category_activations activation
  where activation.user_id = v_registration.user_id
    and activation.category_slug = v_registration.category_slug;

  select * into v_payment
  from public.category_activation_payments payment
  where payment.user_id = v_registration.user_id
    and payment.category_slug = v_registration.category_slug
    and payment.status = 'successful'
    and (
      v_existing_reset_at is null
      or coalesce(payment.webhook_verified_at, payment.updated_at, payment.created_at)
         > v_existing_reset_at
    )
  order by payment.created_at desc
  limit 1;
  if not found then
    return false;
  end if;

  v_tier := v_payment.tier;

  insert into public.provider_category_activations (
    user_id, category_slug, identity_type, tier, points_cost,
    activated_at, activation_status, reset_at, reset_reason, last_payment_id
  ) values (
    v_registration.user_id, v_registration.category_slug,
    v_registration.identity_type, v_tier, 0,
    now(), 'active', null, null, v_payment.id
  )
  on conflict (user_id, category_slug, identity_type) do update
    set activation_status = 'active',
        tier = excluded.tier,
        activated_at = now(),
        reset_at = null,
        reset_reason = null,
        last_payment_id = excluded.last_payment_id;

  update public.provider_category_registrations
  set status = 'activation_active',
      activation_status = 'active',
      payment_confirmed_at = coalesce(payment_confirmed_at, v_payment.webhook_verified_at, now()),
      activation_active_at = coalesce(activation_active_at, now()),
      updated_at = now()
  where id = v_registration.id;
  return true;
end;
$$;
revoke all on function private.activate_provider_category_registration_if_ready(uuid)
  from public, anon, authenticated;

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
      and activation.activation_status = 'active'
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
      and activation.activation_status = 'active'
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
