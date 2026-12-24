begin;

create table if not exists public.provider_category_registrations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category_slug text not null references public.need_categories(slug) on delete cascade,
  identity_type text not null check (identity_type in ('individual', 'company')),
  service_slugs text[] not null default '{}',
  registration_reference text not null unique
    default ('NIPA-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))),
  status text not null default 'draft' check (status in (
    'draft',
    'registration_submitted',
    'verification_pending',
    'verification_changes_required',
    'verification_approved',
    'payment_pending',
    'payment_confirmed',
    'activation_active',
    'verification_rejected'
  )),
  verification_reason text,
  submitted_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  payment_confirmed_at timestamptz,
  activation_active_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, category_slug, identity_type)
);

create index if not exists provider_category_registrations_owner_idx
  on public.provider_category_registrations(user_id, submitted_at desc);

alter table public.provider_category_registrations enable row level security;
revoke all on public.provider_category_registrations from public, anon, authenticated;
grant select on public.provider_category_registrations to authenticated;
drop policy if exists provider_category_registrations_owner_read
  on public.provider_category_registrations;
create policy provider_category_registrations_owner_read
  on public.provider_category_registrations for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

alter table public.category_activation_payments
  add column if not exists registration_id uuid
    references public.provider_category_registrations(id) on delete restrict;
alter table public.provider_company_verification_submissions
  add column if not exists registration_id uuid
    references public.provider_category_registrations(id) on delete set null;
alter table public.provider_capability_evidence
  add column if not exists registration_id uuid
    references public.provider_category_registrations(id) on delete set null;

create or replace function private.link_provider_capability_evidence_registration()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  select registration.id
    into new.registration_id
  from public.provider_capabilities capability
  join public.need_capabilities selected
    on selected.slug = capability.capability_slug
  join public.provider_category_registrations registration
    on registration.user_id = capability.user_id
   and registration.category_slug = selected.category_slug
   and registration.identity_type = coalesce(
     capability.identity_type,
     (
       select profile.provider_type
       from public.provider_category_profiles profile
       where profile.user_id = capability.user_id
         and profile.category_slug = selected.category_slug
     ),
     'individual'
   )
  where capability.id = new.provider_capability_id
    and registration.status <> 'draft'
  order by registration.submitted_at desc nulls last
  limit 1;
  return new;
end;
$$;
revoke all on function private.link_provider_capability_evidence_registration()
  from public, anon, authenticated;
drop trigger if exists link_provider_capability_evidence_registration
  on public.provider_capability_evidence;
create trigger link_provider_capability_evidence_registration
  before insert or update of provider_capability_id
  on public.provider_capability_evidence
  for each row execute function private.link_provider_capability_evidence_registration();

-- Existing category unlocks are permanent; reflect them as active registrations
-- so a migrated provider is never prompted to pay again.
insert into public.provider_category_registrations (
  user_id, category_slug, identity_type, service_slugs, status,
  registration_reference, submitted_at, activation_active_at, created_at, updated_at
)
select
  activation.user_id,
  activation.category_slug,
  activation.identity_type,
  coalesce(array_agg(distinct capability.capability_slug)
    filter (where capability.capability_slug is not null), '{}'),
  'activation_active',
  'LEGACY-' || upper(replace(activation.id::text, '-', '')),
  activation.activated_at,
  activation.activated_at,
  activation.created_at,
  now()
from public.provider_category_activations activation
left join public.provider_capabilities capability
  on capability.user_id = activation.user_id
 and capability.identity_type = activation.identity_type
 and capability.capability_slug in (
   select item.slug
   from public.need_capabilities item
   where item.category_slug = activation.category_slug
     and item.capability_type = 'service'
 )
group by activation.id, activation.user_id, activation.category_slug,
         activation.identity_type, activation.activated_at, activation.created_at
on conflict (user_id, category_slug, identity_type) do nothing;

create or replace function private.link_provider_company_document_registration()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  select registration.id
    into new.registration_id
  from public.provider_category_registrations registration
  where registration.user_id = new.user_id
    and registration.category_slug = new.category_slug
    and registration.identity_type = 'company'
    and registration.status <> 'draft'
  order by registration.submitted_at desc nulls last
  limit 1;
  return new;
end;
$$;
revoke all on function private.link_provider_company_document_registration()
  from public, anon, authenticated;
drop trigger if exists link_provider_company_document_registration
  on public.provider_company_verification_submissions;
create trigger link_provider_company_document_registration
  before insert or update of user_id, category_slug, file_path
  on public.provider_company_verification_submissions
  for each row execute function private.link_provider_company_document_registration();

create or replace function public.begin_provider_category_registration(
  p_category_slug text,
  p_identity_type text,
  p_service_slugs text[]
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_registration public.provider_category_registrations%rowtype;
  v_invalid_count integer;
  v_already_activated boolean;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_identity_type is null or p_identity_type not in ('individual', 'company') then
    raise exception 'Invalid provider account type.' using errcode = '22023';
  end if;
  if coalesce(cardinality(p_service_slugs), 0) = 0 then
    raise exception 'Select at least one service before continuing.'
      using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.need_categories
    where slug = p_category_slug and is_active
  ) then
    raise exception 'This category is not available.' using errcode = 'P0215';
  end if;

  select count(*) into v_invalid_count
  from unnest(p_service_slugs) selected(slug)
  left join public.need_capabilities capability
    on capability.slug = selected.slug
   and capability.category_slug = p_category_slug
   and capability.is_active
  where capability.slug is null;
  if v_invalid_count > 0 then
    raise exception 'One or more selected services are not available in this category.'
      using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    v_user::text || ':' || p_category_slug || ':' || p_identity_type, 846201
  ));
  select exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_user
      and activation.category_slug = p_category_slug
      and activation.identity_type = p_identity_type
  ) into v_already_activated;

  insert into public.provider_category_registrations (
    user_id, category_slug, identity_type, service_slugs, status,
    submitted_at, activation_active_at
  ) values (
    v_user, p_category_slug, p_identity_type, p_service_slugs,
    case when v_already_activated then 'activation_active' else 'draft' end,
    case when v_already_activated then now() else null end,
    case when v_already_activated then now() else null end
  )
  on conflict (user_id, category_slug, identity_type) do update
  set service_slugs = excluded.service_slugs,
      status = case
        when public.provider_category_registrations.status in
          ('activation_active', 'payment_pending', 'payment_confirmed')
          then public.provider_category_registrations.status
        else 'draft'
      end,
      verification_reason = case
        when public.provider_category_registrations.status in
          ('activation_active', 'payment_pending', 'payment_confirmed')
          then public.provider_category_registrations.verification_reason
        else null
      end,
      submitted_at = case
        when public.provider_category_registrations.status = 'activation_active'
          then public.provider_category_registrations.submitted_at
        else null
      end,
      updated_at = now()
  returning * into v_registration;

  return jsonb_build_object(
    'registration_id', v_registration.id,
    'status', v_registration.status
  );
end;
$$;
revoke all on function public.begin_provider_category_registration(text, text, text[])
  from public, anon;
grant execute on function public.begin_provider_category_registration(text, text, text[])
  to authenticated;

create or replace function public.submit_provider_category_registration(
  p_category_slug text,
  p_identity_type text
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_registration public.provider_category_registrations%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  update public.provider_category_registrations
  set status = case when status = 'activation_active'
    then status else 'registration_submitted' end,
      submitted_at = case when status = 'activation_active'
        then submitted_at else now() end,
      verification_reason = case when status = 'activation_active'
        then verification_reason else null end,
      reviewed_by = case when status = 'activation_active'
        then reviewed_by else null end,
      reviewed_at = case when status = 'activation_active'
        then reviewed_at else null end,
      updated_at = now()
  where user_id = auth.uid()
    and category_slug = p_category_slug
    and identity_type = p_identity_type
    and status in ('draft', 'activation_active', 'verification_changes_required',
                   'verification_rejected');
  if not found then
    select * into v_registration
    from public.provider_category_registrations
    where user_id = auth.uid()
      and category_slug = p_category_slug
      and identity_type = p_identity_type
      and status in ('registration_submitted', 'verification_pending',
                     'verification_approved', 'payment_pending', 'payment_confirmed');
    if not found then
      raise exception 'Provider registration draft was not found.'
        using errcode = 'P0002';
    end if;
  end if;

  select * into v_registration
  from public.provider_category_registrations
  where user_id = auth.uid()
    and category_slug = p_category_slug
    and identity_type = p_identity_type;

  update public.provider_company_verification_submissions
  set registration_id = v_registration.id
  where user_id = auth.uid()
    and category_slug = p_category_slug
    and v_registration.identity_type = 'company'
    and registration_id is distinct from v_registration.id;
  update public.provider_capability_evidence evidence
  set registration_id = v_registration.id
  from public.provider_capabilities capability
  join public.need_capabilities selected
    on selected.slug = capability.capability_slug
  where evidence.provider_capability_id = capability.id
    and capability.user_id = auth.uid()
    and selected.category_slug = p_category_slug
    and coalesce(capability.identity_type, p_identity_type) = p_identity_type
    and evidence.registration_id is distinct from v_registration.id;

  return jsonb_build_object(
    'registration_id', v_registration.id,
    'registration_reference', v_registration.registration_reference,
    'status', v_registration.status,
    'submitted_at', v_registration.submitted_at
  );
end;
$$;
revoke all on function public.submit_provider_category_registration(text, text)
  from public, anon;
grant execute on function public.submit_provider_category_registration(text, text)
  to authenticated;

create or replace function public.get_my_provider_category_registrations()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', registration.id,
      'category_slug', registration.category_slug,
      'identity_type', registration.identity_type,
      'service_slugs', to_jsonb(registration.service_slugs),
      'registration_reference', registration.registration_reference,
      'status', registration.status,
      'verification_reason', registration.verification_reason,
      'submitted_at', registration.submitted_at,
      'updated_at', registration.updated_at,
      'tier', price.tier,
      'activation_price_minor_units', case
        when registration.status <> 'draft' and price.enabled
          and price.activation_price_minor_units > 0
          then price.activation_price_minor_units else null end,
      'currency_code', case
        when registration.status <> 'draft' and price.enabled
          and price.activation_price_minor_units > 0
          then price.currency_code else null end,
      'payment_status', payment.status,
      'payment_reference', payment.provider_tx_ref,
      'activation_active', exists (
        select 1 from public.provider_category_activations activation
        where activation.user_id = registration.user_id
          and activation.category_slug = registration.category_slug
          and activation.identity_type = registration.identity_type
      )
    ) order by registration.submitted_at desc nulls last, registration.created_at desc
  ), '[]'::jsonb)
  from public.provider_category_registrations registration
  left join public.profiles profile on profile.id = registration.user_id
  left join public.category_activation_prices_by_category price
    on price.category_slug = registration.category_slug
   and price.country_code = coalesce(profile.country, 'UG')
  left join lateral (
    select activation_payment.status, activation_payment.provider_tx_ref
    from public.category_activation_payments activation_payment
    where activation_payment.registration_id = registration.id
    order by activation_payment.created_at desc
    limit 1
  ) payment on true
  where registration.user_id = auth.uid()
    and registration.status <> 'draft';
$$;
revoke all on function public.get_my_provider_category_registrations()
  from public, anon;
grant execute on function public.get_my_provider_category_registrations()
  to authenticated;

create or replace function public.admin_review_provider_category_registration(
  p_registration_id uuid,
  p_action text,
  p_reason text default null
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_registration public.provider_category_registrations%rowtype;
  v_status text;
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  if p_action is null or p_action not in
     ('start_review', 'approve', 'request_changes', 'reject') then
    raise exception 'Invalid registration review action.' using errcode = '22023';
  end if;
  if p_action in ('request_changes', 'reject')
     and nullif(btrim(p_reason), '') is null then
    raise exception 'A reason is required for this review action.'
      using errcode = '22023';
  end if;

  select * into v_registration
  from public.provider_category_registrations
  where id = p_registration_id
  for update;
  if not found then
    raise exception 'Provider registration was not found.' using errcode = 'P0002';
  end if;
  if v_registration.status not in
     ('registration_submitted', 'verification_pending', 'verification_changes_required') then
    raise exception 'This registration is not available for verification review.'
      using errcode = 'P0001';
  end if;
  v_status := case p_action
    when 'start_review' then 'verification_pending'
    when 'approve' then 'verification_approved'
    when 'request_changes' then 'verification_changes_required'
    else 'verification_rejected'
  end;
  update public.provider_category_registrations
  set status = v_status,
      verification_reason = case when p_action in ('request_changes', 'reject')
        then left(btrim(p_reason), 500) else null end,
      reviewed_by = auth.uid(),
      reviewed_at = now(),
      updated_at = now()
  where id = p_registration_id;

  insert into public.audit_logs(
    user_id, event_type, entity_type, action, old_values, new_values
  ) values (
    auth.uid(), 'admin_action', 'provider_category_registration',
    'review_category_registration',
    jsonb_build_object('status', v_registration.status),
    jsonb_build_object(
      'registration_id', v_registration.id,
      'provider_user_id', v_registration.user_id,
      'category_slug', v_registration.category_slug,
      'identity_type', v_registration.identity_type,
      'status', v_status,
      'reason', p_reason
    )
  );

  insert into public.notifications(user_id, type, title, body, data)
  values (
    v_registration.user_id,
    'system',
    case p_action
      when 'approve' then 'Provider registration approved'
      when 'request_changes' then 'Provider registration needs changes'
      when 'reject' then 'Provider registration rejected'
      else 'Provider registration is under review'
    end,
    case p_action
      when 'approve' then 'Your provider registration has been approved. Category activation payment is now available.'
      when 'request_changes' then 'Please update your provider registration documents and resubmit: ' || left(btrim(p_reason), 300)
      when 'reject' then 'Your provider registration was rejected: ' || left(btrim(p_reason), 300)
      else 'Your provider registration is now being reviewed.'
    end,
    jsonb_build_object(
      'kind', 'provider_category_registration_' || p_action,
      'registration_id', v_registration.id,
      'category_slug', v_registration.category_slug,
      'status', v_status,
      'reason', p_reason
    )
  );

  return jsonb_build_object(
    'registration_id', v_registration.id,
    'status', v_status
  );
end;
$$;
revoke all on function public.admin_review_provider_category_registration(uuid, text, text)
  from public, anon;
grant execute on function public.admin_review_provider_category_registration(uuid, text, text)
  to authenticated;

create or replace function public.create_category_activation_payment(
  p_category_slug text,
  p_identity_type text,
  p_tx_ref text
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_registration public.provider_category_registrations%rowtype;
  v_price public.category_activation_prices_by_category%rowtype;
  v_payment public.category_activation_payments%rowtype;
  v_tier text;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company') or coalesce(p_tx_ref, '') = '' then
    raise exception 'A valid provider identity and payment reference are required.'
      using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    v_user::text || ':' || p_category_slug || ':' || p_identity_type, 846201
  ));

  if exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_user
      and activation.category_slug = p_category_slug
      and activation.identity_type = p_identity_type
  ) then
    return jsonb_build_object(
      'status', 'already_activated', 'charged', false,
      'category_slug', p_category_slug
    );
  end if;

  select * into v_registration
  from public.provider_category_registrations
  where user_id = v_user
    and category_slug = p_category_slug
    and identity_type = p_identity_type
  for update;
  if not found then
    raise exception 'Submit this category registration before paying.'
      using errcode = 'P0215';
  end if;
  if v_registration.status not in ('verification_approved', 'payment_pending') then
    raise exception 'Category activation payment is available only after verification approval.'
      using errcode = 'P0215';
  end if;

  select * into v_profile from public.profiles where id = v_user;
  select * into v_price
  from public.category_activation_prices_by_category
  where category_slug = p_category_slug
    and country_code = coalesce(v_profile.country, 'UG')
    and enabled
    and activation_price_minor_units > 0;
  if not found then
    raise exception 'Category activation pricing is not configured for your market.'
      using errcode = 'P0215';
  end if;
  v_tier := v_price.tier;

  select * into v_payment
  from public.category_activation_payments
  where registration_id = v_registration.id and status = 'pending'
  order by created_at desc
  limit 1
  for update;
  if found then
    update public.provider_category_registrations
    set status = 'payment_pending', updated_at = now()
    where id = v_registration.id;
    return jsonb_build_object(
      'status', 'pending',
      'provider_tx_ref', v_payment.provider_tx_ref,
      'amount_minor_units', v_payment.amount_minor_units,
      'currency_code', v_payment.currency_code,
      'tier', v_payment.tier
    );
  end if;

  if exists (
    select 1 from public.category_activation_payments
    where provider_tx_ref = p_tx_ref
  ) or exists (
    select 1 from public.provider_plan_payments
    where provider_tx_ref = p_tx_ref
  ) or exists (
    select 1 from public.transactions where provider_tx_ref = p_tx_ref
  ) then
    raise exception 'This payment reference is already in use.' using errcode = 'P0001';
  end if;

  insert into public.category_activation_payments (
    user_id, category_slug, identity_type, tier, amount_minor_units,
    currency_code, provider_tx_ref, registration_id
  ) values (
    v_user, p_category_slug, p_identity_type, v_tier,
    v_price.activation_price_minor_units, v_price.currency_code,
    p_tx_ref, v_registration.id
  ) returning * into v_payment;

  insert into public.transactions (
    user_id, type, amount, currency_code, country, provider, provider_tx_ref, status
  ) values (
    v_user, 'category_activation', v_price.activation_price_minor_units,
    v_price.currency_code, coalesce(v_profile.country, 'UG'),
    'flutterwave', p_tx_ref, 'pending'
  );
  update public.provider_category_registrations
  set status = 'payment_pending', updated_at = now()
  where id = v_registration.id;

  return jsonb_build_object(
    'status', 'pending',
    'provider_tx_ref', v_payment.provider_tx_ref,
    'amount_minor_units', v_payment.amount_minor_units,
    'currency_code', v_payment.currency_code,
    'tier', v_payment.tier
  );
end;
$$;
revoke all on function public.create_category_activation_payment(text, text, text)
  from public, anon;
grant execute on function public.create_category_activation_payment(text, text, text)
  to authenticated;

create or replace function public.confirm_category_activation_payment(
  p_tx_ref text,
  p_provider_tx_id text
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_payment public.category_activation_payments%rowtype;
  v_registration public.provider_category_registrations%rowtype;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'Only a server-verified payment may confirm category activation.'
      using errcode = '42501';
  end if;
  if coalesce(p_tx_ref, '') = '' or coalesce(p_provider_tx_id, '') = '' then
    raise exception 'Payment references are required.' using errcode = '22023';
  end if;
  select * into v_payment
  from public.category_activation_payments
  where provider_tx_ref = p_tx_ref
  for update;
  if not found then
    raise exception 'Category activation payment was not found.' using errcode = 'P0002';
  end if;
  if v_payment.status = 'successful' then
    return jsonb_build_object(
      'status', 'already_confirmed',
      'category_slug', v_payment.category_slug
    );
  end if;
  if v_payment.status <> 'pending' or v_payment.registration_id is null then
    raise exception 'This payment cannot activate a category.'
      using errcode = 'P0001';
  end if;

  select * into v_registration
  from public.provider_category_registrations
  where id = v_payment.registration_id
  for update;
  if not found or v_registration.status <> 'payment_pending' then
    raise exception 'Verification approval is required before category activation.'
      using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_payment.user_id
      and activation.category_slug = v_payment.category_slug
      and activation.identity_type = v_payment.identity_type
  ) then
    raise exception 'This category is already activated.' using errcode = 'P0001';
  end if;

  update public.category_activation_payments
  set status = 'successful',
      provider_tx_id = p_provider_tx_id,
      webhook_verified_at = now(),
      updated_at = now()
  where id = v_payment.id;
  update public.transactions
  set status = 'successful',
      provider_tx_id = p_provider_tx_id,
      webhook_verified_at = now(),
      updated_at = now()
  where provider_tx_ref = p_tx_ref;
  update public.provider_category_registrations
  set status = 'activation_active',
      payment_confirmed_at = now(),
      activation_active_at = now(),
      updated_at = now()
  where id = v_registration.id;

  insert into public.provider_category_activations (
    user_id, category_slug, identity_type, tier, points_cost, activated_at
  ) values (
    v_payment.user_id, v_payment.category_slug, v_payment.identity_type,
    v_payment.tier, 0, now()
  );

  return jsonb_build_object(
    'status', 'confirmed',
    'category_slug', v_payment.category_slug
  );
end;
$$;
revoke all on function public.confirm_category_activation_payment(text, text)
  from public, anon, authenticated;
grant execute on function public.confirm_category_activation_payment(text, text)
  to service_role;

create or replace function public.mark_category_activation_payment_closed(
  p_tx_ref text,
  p_status text,
  p_provider_tx_id text default null
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_payment public.category_activation_payments%rowtype;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'Only a verified payment callback may update payment status.'
      using errcode = '42501';
  end if;
  if p_status not in ('failed', 'cancelled', 'reversed') then
    raise exception 'Invalid closed payment status.' using errcode = '22023';
  end if;
  select * into v_payment
  from public.category_activation_payments
  where provider_tx_ref = p_tx_ref
  for update;
  if not found then
    raise exception 'Category activation payment was not found.' using errcode = 'P0002';
  end if;
  if v_payment.status = 'successful' then
    raise exception 'A successful payment cannot be closed.' using errcode = 'P0001';
  end if;
  update public.category_activation_payments
  set status = p_status,
      provider_tx_id = coalesce(p_provider_tx_id, provider_tx_id),
      updated_at = now()
  where id = v_payment.id;
  update public.transactions
  set status = case when p_status = 'cancelled' then 'failed' else p_status end,
      provider_tx_id = coalesce(p_provider_tx_id, provider_tx_id),
      updated_at = now()
  where provider_tx_ref = p_tx_ref;
  if v_payment.registration_id is not null then
    update public.provider_category_registrations
    set status = 'verification_approved', updated_at = now()
    where id = v_payment.registration_id
      and status = 'payment_pending';
  end if;
  return jsonb_build_object('status', p_status, 'provider_tx_ref', p_tx_ref);
end;
$$;
revoke all on function public.mark_category_activation_payment_closed(text, text, text)
  from public, anon, authenticated;
grant execute on function public.mark_category_activation_payment_closed(text, text, text)
  to service_role;

-- Registered categories must not be unlocked through the old points workflow.
-- Categories activated before this migration retain their permanent ledger rows.
create or replace function private.provider_activation_missing(p_capability_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_pc public.provider_capabilities%rowtype;
  v_category text;
  v_missing text[] := '{}';
begin
  select * into v_pc from public.provider_capabilities where id = p_capability_id;
  if not found then
    return jsonb_build_object('status', 'missing', 'missing', jsonb_build_array('capability'));
  end if;
  select capability.category_slug into v_category
  from public.need_capabilities capability
  where capability.slug = v_pc.capability_slug and capability.is_active;
  if v_category is null then
    return jsonb_build_object('status', 'missing', 'missing', jsonb_build_array('capability_unavailable'));
  end if;
  if v_pc.activation_status = 'suspended'
     or coalesce(v_pc.metadata->>'is_suspended', 'false') = 'true'
     or coalesce(v_pc.metadata->>'is_paused', 'false') = 'true' then
    v_missing := array_append(v_missing, 'suspended');
  end if;
  if exists (
    select 1 from public.provider_activation_restrictions restriction
    where restriction.category_slug = v_category and restriction.restricted
  ) then
    v_missing := array_append(v_missing, 'category_restricted');
  end if;
  if not exists (
    select 1 from public.provider_category_registrations registration
    where registration.user_id = v_pc.user_id
      and registration.category_slug = v_category
      and registration.identity_type = coalesce(
        v_pc.identity_type,
        (
          select profile.provider_type
          from public.provider_category_profiles profile
          where profile.user_id = v_pc.user_id
            and profile.category_slug = v_category
        ),
        'individual'
      )
        and registration.status = 'activation_active'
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

create or replace function public.activate_provider_category(
  p_category_slug text,
  p_identity_type text
) returns jsonb
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_tier text;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company') then
    raise exception 'Invalid provider identity.' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    v_user::text || ':' || p_category_slug, 846201
  ));
  select upper(coalesce(category.verification_tier, 'B'))
    into v_tier
  from public.need_categories category
  where category.slug = p_category_slug and category.is_active;
  if v_tier is null then
    raise exception 'This category is not available.' using errcode = 'P0215';
  end if;
  if exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = v_user
      and activation.category_slug = p_category_slug
      and activation.identity_type = p_identity_type
  ) then
    return jsonb_build_object(
      'status', 'already_activated', 'charged', false,
      'category_slug', p_category_slug
    );
  end if;
  if not exists (
    select 1 from public.provider_category_registrations registration
    where registration.user_id = v_user
      and registration.category_slug = p_category_slug
      and registration.identity_type = p_identity_type
      and registration.status = 'activation_active'
  ) then
    raise exception 'Category activation requires verification approval and confirmed payment.'
      using errcode = 'P0215';
  end if;
  raise exception 'The category activation ledger is inconsistent; contact support.'
    using errcode = 'P0001';
end;
$$;
revoke all on function public.activate_provider_category(text, text)
  from public, anon;
grant execute on function public.activate_provider_category(text, text)
  to authenticated;

commit;
