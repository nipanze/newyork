begin;

alter table public.provider_category_registrations
  add column if not exists verification_status text not null default 'not_submitted',
  add column if not exists activation_status text not null default 'not_purchased';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.provider_category_registrations'::regclass
      and conname = 'provider_category_registrations_verification_status_check'
  ) then
    alter table public.provider_category_registrations
      add constraint provider_category_registrations_verification_status_check
      check (verification_status in (
        'not_submitted', 'pending', 'changes_required', 'approved', 'rejected'
      ));
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.provider_category_registrations'::regclass
      and conname = 'provider_category_registrations_activation_status_check'
  ) then
    alter table public.provider_category_registrations
      add constraint provider_category_registrations_activation_status_check
      check (activation_status in (
        'not_purchased', 'payment_pending', 'payment_confirmed', 'active', 'suspended'
      ));
  end if;
end;
$$;

-- Preserve the existing registration states and permanent activation ledger.
update public.provider_category_registrations registration
set verification_status = case registration.status
      when 'registration_submitted' then 'pending'
      when 'verification_pending' then 'pending'
      when 'verification_changes_required' then 'changes_required'
      when 'verification_approved' then 'approved'
      when 'verification_rejected' then 'rejected'
      when 'payment_pending' then 'approved'
      when 'payment_confirmed' then 'approved'
      when 'activation_active' then 'approved'
      else 'not_submitted'
    end,
    activation_status = case
      when exists (
        select 1
        from public.provider_category_activations activation
        where activation.user_id = registration.user_id
          and activation.category_slug = registration.category_slug
          and activation.identity_type = registration.identity_type
      ) then 'active'
      when exists (
        select 1 from public.category_activation_payments payment
        where payment.registration_id = registration.id
          and payment.status = 'successful'
      ) then 'payment_confirmed'
      when exists (
        select 1 from public.category_activation_payments payment
        where payment.registration_id = registration.id
          and payment.status = 'pending'
      ) then 'payment_pending'
      else 'not_purchased'
    end;

update public.provider_category_registrations registration
set status = 'activation_active',
    activation_status = case
      when registration.activation_status = 'suspended' then 'suspended'
      else 'active'
    end,
    activation_active_at = coalesce(registration.activation_active_at, activation.activated_at)
from public.provider_category_activations activation
where activation.user_id = registration.user_id
  and activation.category_slug = registration.category_slug
  and activation.identity_type = registration.identity_type;

insert into public.provider_category_registrations (
  user_id, category_slug, identity_type, service_slugs, status,
  verification_status, activation_status, registration_reference,
  submitted_at, activation_active_at, created_at, updated_at
)
select activation.user_id, activation.category_slug, activation.identity_type,
       '{}', 'activation_active', 'approved', 'active',
       'LEGACY-ACT-' || upper(replace(activation.id::text, '-', '')),
       activation.activated_at, activation.activated_at,
       activation.created_at, now()
from public.provider_category_activations activation
on conflict (user_id, category_slug, identity_type) do nothing;

alter table public.provider_category_registrations enable row level security;
revoke all on public.provider_category_registrations
  from public, anon, authenticated;
grant select on public.provider_category_registrations to authenticated;

create or replace function public.get_provider_category_activations()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', activation.id,
      'category_slug', activation.category_slug,
      'identity_type', activation.identity_type,
      'activated_at', activation.activated_at
    ) order by activation.activated_at, activation.category_slug
  ), '[]'::jsonb)
  from public.provider_category_activations activation
  where activation.user_id = auth.uid();
$$;
revoke all on function public.get_provider_category_activations() from public, anon;
grant execute on function public.get_provider_category_activations() to authenticated;

-- Kept as a compatibility endpoint for old clients; no allowance data is exposed.
create or replace function public.get_provider_activation_policy()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object('category_activation_model', 'direct_purchase');
$$;
revoke all on function public.get_provider_activation_policy()
  from public, anon, authenticated;

create or replace function public.get_my_provider_category_registrations()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', registration.id,
      'category_slug', registration.category_slug,
      'identity_type', registration.identity_type,
      'service_slugs', to_jsonb(registration.service_slugs),
      'registration_reference', registration.registration_reference,
      'status', case
        when registration.activation_status = 'active' then 'activation_active'
        when registration.activation_status = 'suspended' then 'activation_suspended'
        when registration.verification_status = 'rejected' then 'verification_rejected'
        when registration.verification_status = 'changes_required'
          then 'verification_changes_required'
        when registration.activation_status = 'payment_pending' then 'payment_pending'
        when registration.activation_status = 'payment_confirmed' then 'payment_confirmed'
        when registration.verification_status = 'approved' then 'verification_approved'
        when registration.verification_status = 'pending' then 'verification_pending'
        else registration.status
      end,
      'verification_status', registration.verification_status,
      'activation_status', registration.activation_status,
      'verification_reason', registration.verification_reason,
      'submitted_at', registration.submitted_at,
      'updated_at', registration.updated_at,
      'tier', price.tier,
      'activation_price_minor_units', case
        when registration.status <> 'draft'
          and registration.activation_status not in ('active', 'suspended')
          and registration.verification_status not in (
            'not_submitted', 'changes_required', 'rejected'
          )
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
              and activation.identity_type = registration.identity_type
          )
          and price.enabled and price.activation_price_minor_units > 0
          then price.activation_price_minor_units
        else null
      end,
      'currency_code', case
        when registration.status <> 'draft'
          and registration.activation_status not in ('active', 'suspended')
          and registration.verification_status not in (
            'not_submitted', 'changes_required', 'rejected'
          )
          and not exists (
            select 1 from public.provider_category_activations activation
            where activation.user_id = registration.user_id
              and activation.category_slug = registration.category_slug
              and activation.identity_type = registration.identity_type
          )
          and price.enabled and price.activation_price_minor_units > 0
          then price.currency_code
        else null
      end,
      'payment_status', payment.status,
      'payment_reference', payment.provider_tx_ref,
      'activation_active', registration.activation_status in ('active', 'suspended')
        or exists (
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

create or replace function public.submit_provider_category_registration(
  p_category_slug text,
  p_identity_type text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_registration public.provider_category_registrations%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company') then
    raise exception 'Invalid provider identity.' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    auth.uid()::text || ':' || p_category_slug || ':' || p_identity_type, 846201
  ));
  select * into v_registration
  from public.provider_category_registrations
  where user_id = auth.uid()
    and category_slug = p_category_slug
    and identity_type = p_identity_type
  for update;
  if not found then
    raise exception 'Provider registration draft was not found.' using errcode = 'P0002';
  end if;

  if v_registration.activation_status = 'active' then
    return jsonb_build_object(
      'registration_id', v_registration.id,
      'registration_reference', v_registration.registration_reference,
      'status', 'activation_active',
      'submitted_at', v_registration.submitted_at
    );
  end if;

  if v_registration.status = 'draft'
     or v_registration.verification_status in ('changes_required', 'rejected') then
    update public.provider_category_registrations
    set status = case
          when activation_status = 'payment_confirmed' then 'payment_confirmed'
          else 'registration_submitted'
        end,
        verification_status = 'pending',
        verification_reason = null,
        reviewed_by = null,
        reviewed_at = null,
        submitted_at = now(),
        updated_at = now()
    where id = v_registration.id
    returning * into v_registration;
  elsif v_registration.verification_status not in ('pending', 'approved') then
    raise exception 'This registration cannot be submitted in its current state.'
      using errcode = 'P0001';
  end if;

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
    'verification_status', v_registration.verification_status,
    'activation_status', v_registration.activation_status,
    'submitted_at', v_registration.submitted_at
  );
end;
$$;
revoke all on function public.submit_provider_category_registration(text, text)
  from public, anon;
grant execute on function public.submit_provider_category_registration(text, text)
  to authenticated;

create or replace function private.activate_provider_category_registration_if_ready(
  p_registration_id uuid
) returns boolean
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_registration public.provider_category_registrations%rowtype;
  v_payment public.category_activation_payments%rowtype;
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

  select * into v_payment
  from public.category_activation_payments
  where registration_id = v_registration.id
    and status = 'successful'
  order by created_at desc
  limit 1;
  if not found then
    return false;
  end if;

  select coalesce(
    (select activation.tier
     from public.provider_category_activations activation
     where activation.user_id = v_registration.user_id
       and activation.category_slug = v_registration.category_slug
       and activation.identity_type = v_registration.identity_type),
    v_payment.tier
  ) into v_tier;

  insert into public.provider_category_activations (
    user_id, category_slug, identity_type, tier, points_cost, activated_at
  ) values (
    v_registration.user_id, v_registration.category_slug,
    v_registration.identity_type, v_tier, 0, now()
  )
  on conflict (user_id, category_slug, identity_type) do nothing;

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

create or replace function public.admin_review_provider_category_registration(
  p_registration_id uuid,
  p_action text,
  p_reason text default null
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_registration public.provider_category_registrations%rowtype;
  v_status text;
  v_verification_status text;
  v_activated boolean;
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  if p_action not in ('start_review', 'approve', 'request_changes', 'reject') then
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
  if v_registration.verification_status not in ('pending', 'changes_required') then
    raise exception 'This registration is not available for verification review.'
      using errcode = 'P0001';
  end if;

  v_verification_status := case p_action
    when 'approve' then 'approved'
    when 'request_changes' then 'changes_required'
    when 'reject' then 'rejected'
    else 'pending'
  end;
  v_status := case
    when p_action = 'approve' and v_registration.activation_status = 'payment_confirmed'
      then 'payment_confirmed'
    when p_action = 'approve' then 'verification_approved'
    when p_action = 'request_changes' then 'verification_changes_required'
    when p_action = 'reject' then 'verification_rejected'
    else 'verification_pending'
  end;

  update public.provider_category_registrations
  set status = v_status,
      verification_status = v_verification_status,
      verification_reason = case when p_action in ('request_changes', 'reject')
        then left(btrim(p_reason), 500) else null end,
      reviewed_by = auth.uid(),
      reviewed_at = now(),
      updated_at = now()
  where id = p_registration_id
  returning * into v_registration;

  v_activated :=
    private.activate_provider_category_registration_if_ready(v_registration.id);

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
      'verification_status', v_verification_status,
      'activation_status', case when v_activated then 'active'
        else v_registration.activation_status end,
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
      when 'approve' then case when v_activated
        then 'Your verification is approved and your category is active.'
        else 'Your verification is approved. Category activation is pending payment confirmation.' end
      when 'request_changes' then 'Please update your provider registration documents and resubmit: ' || left(btrim(p_reason), 300)
      when 'reject' then 'Your provider registration was rejected: ' || left(btrim(p_reason), 300)
      else 'Your provider registration is now being reviewed.'
    end,
    jsonb_build_object(
      'kind', 'provider_category_registration_' || p_action,
      'registration_id', v_registration.id,
      'category_slug', v_registration.category_slug,
      'verification_status', v_verification_status,
      'activation_status', case when v_activated then 'active'
        else v_registration.activation_status end,
      'reason', p_reason
    )
  );

  return jsonb_build_object(
    'registration_id', v_registration.id,
    'status', v_registration.status,
    'verification_status', v_registration.verification_status,
    'activation_status', case when v_activated then 'active'
      else v_registration.activation_status end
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
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_registration public.provider_category_registrations%rowtype;
  v_price public.category_activation_prices_by_category%rowtype;
  v_payment public.category_activation_payments%rowtype;
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company')
     or coalesce(p_tx_ref, '') = '' then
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
  if not found or v_registration.status = 'draft'
     or v_registration.verification_status in
       ('not_submitted', 'changes_required', 'rejected') then
    raise exception 'Submit or correct this category registration before paying.'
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

  select * into v_payment
  from public.category_activation_payments
  where registration_id = v_registration.id
    and status in ('pending', 'successful')
  order by created_at desc
  limit 1
  for update;
  if found then
    if v_payment.status = 'successful' then
      perform private.activate_provider_category_registration_if_ready(v_registration.id);
      return jsonb_build_object(
        'status', 'payment_confirmed',
        'provider_tx_ref', v_payment.provider_tx_ref,
        'amount_minor_units', v_payment.amount_minor_units,
        'currency_code', v_payment.currency_code
      );
    end if;
    update public.provider_category_registrations
    set status = 'payment_pending',
        activation_status = 'payment_pending',
        updated_at = now()
    where id = v_registration.id
      and activation_status not in ('active', 'suspended');
    return jsonb_build_object(
      'status', 'pending',
      'provider_tx_ref', v_payment.provider_tx_ref,
      'amount_minor_units', v_payment.amount_minor_units,
      'currency_code', v_payment.currency_code
    );
  end if;

  perform pg_advisory_xact_lock(hashtextextended('payment-reference:' || p_tx_ref, 846201));
  if exists (
    select 1 from public.category_activation_payments
    where provider_tx_ref = p_tx_ref
  ) or exists (
    select 1 from public.provider_plan_payments
    where provider_tx_ref = p_tx_ref
  ) or exists (
    select 1 from public.transactions
    where provider_tx_ref = p_tx_ref
  ) then
    raise exception 'This payment reference is already in use.' using errcode = 'P0001';
  end if;

  insert into public.category_activation_payments (
    user_id, category_slug, identity_type, tier, amount_minor_units,
    currency_code, provider_tx_ref, registration_id
  ) values (
    v_user, p_category_slug, p_identity_type, v_price.tier,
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
  set status = 'payment_pending',
      activation_status = 'payment_pending',
      updated_at = now()
  where id = v_registration.id;

  return jsonb_build_object(
    'status', 'pending',
    'provider_tx_ref', v_payment.provider_tx_ref,
    'amount_minor_units', v_payment.amount_minor_units,
    'currency_code', v_payment.currency_code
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
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_payment public.category_activation_payments%rowtype;
  v_registration public.provider_category_registrations%rowtype;
  v_activated boolean;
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
  if v_payment.status in ('failed', 'cancelled', 'reversed') then
    raise exception 'This payment cannot activate a category.' using errcode = 'P0001';
  end if;
  if v_payment.registration_id is null then
    raise exception 'This payment is not linked to a category registration.'
      using errcode = 'P0001';
  end if;

  update public.category_activation_payments
  set status = 'successful',
      provider_tx_id = coalesce(provider_tx_id, p_provider_tx_id),
      webhook_verified_at = coalesce(webhook_verified_at, now()),
      updated_at = now()
  where id = v_payment.id;
  update public.transactions
  set status = 'successful',
      provider_tx_id = coalesce(provider_tx_id, p_provider_tx_id),
      webhook_verified_at = coalesce(webhook_verified_at, now()),
      updated_at = now()
  where provider_tx_ref = p_tx_ref;

  update public.provider_category_registrations
  set activation_status = case
        when activation_status = 'active' then 'active'
        else 'payment_confirmed'
      end,
      status = case
        when activation_status = 'active' then 'activation_active'
        else 'payment_confirmed'
      end,
      payment_confirmed_at = coalesce(payment_confirmed_at, now()),
      updated_at = now()
  where id = v_payment.registration_id
  returning * into v_registration;

  v_activated :=
    private.activate_provider_category_registration_if_ready(v_registration.id);

  return jsonb_build_object(
    'status', case when v_activated then 'confirmed' else 'payment_confirmed' end,
    'category_slug', v_payment.category_slug,
    'verification_status', v_registration.verification_status,
    'activation_status', case when v_activated then 'active' else 'payment_confirmed' end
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
language plpgsql security definer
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
  update public.provider_category_registrations
  set status = case
        when verification_status = 'approved' then 'verification_approved'
        when verification_status = 'pending' then 'verification_pending'
        when verification_status = 'rejected' then 'verification_rejected'
        when verification_status = 'changes_required' then 'verification_changes_required'
        else status
      end,
      activation_status = 'not_purchased',
      updated_at = now()
  where id = v_payment.registration_id
    and activation_status = 'payment_pending';
  return jsonb_build_object('status', p_status, 'provider_tx_ref', p_tx_ref);
end;
$$;
revoke all on function public.mark_category_activation_payment_closed(text, text, text)
  from public, anon, authenticated;
grant execute on function public.mark_category_activation_payment_closed(text, text, text)
  to service_role;

create or replace function public.activate_provider_category(
  p_category_slug text,
  p_identity_type text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  if p_identity_type not in ('individual', 'company') then
    raise exception 'Invalid provider identity.' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = auth.uid()
      and activation.category_slug = p_category_slug
      and activation.identity_type = p_identity_type
  ) then
    return jsonb_build_object(
      'status', 'already_activated', 'charged', false,
      'category_slug', p_category_slug
    );
  end if;
  raise exception 'Category activation requires a confirmed purchase and verification approval.'
    using errcode = 'P0215';
end;
$$;
revoke all on function public.activate_provider_category(text, text) from public, anon;
grant execute on function public.activate_provider_category(text, text) to authenticated;

create or replace function public.activate_provider_capability(p_capability_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_capability public.provider_capabilities%rowtype;
  v_category text;
  v_identity text;
  v_capability_type text;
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

  select selected.category_slug, selected.capability_type
  into v_category, v_capability_type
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

  if v_capability_type = 'service' and not exists (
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
revoke all on function public.activate_provider_capability(uuid) from public, anon;
grant execute on function public.activate_provider_capability(uuid) to authenticated;

create or replace function public.switch_provider_identity(
  p_category_slug text,
  p_to_identity text,
  p_presentation jsonb,
  p_confirm boolean
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_from text;
  v_result jsonb;
  v_capability public.provider_capabilities%rowtype;
  v_restored integer := 0;
  v_error_state text;
  v_error_message text;
begin
  if v_user is null then
    raise exception 'Not authenticated.' using errcode = '42501';
  end if;
  if p_confirm is distinct from true then
    raise exception 'Explicit confirmation is required to switch provider identity.'
      using errcode = 'P0216';
  end if;
  if p_to_identity not in ('individual', 'company') then
    raise exception 'Invalid provider identity.' using errcode = 'P0216';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 846201));
  select provider_type into v_from
  from public.provider_category_profiles
  where user_id = v_user and category_slug = p_category_slug
  for update;
  if v_from is null or v_from = p_to_identity then
    raise exception 'Identity switch is unavailable.' using errcode = 'P0216';
  end if;

  v_result := private.switch_provider_identity_internal(
    p_category_slug, p_to_identity, coalesce(p_presentation, '{}'::jsonb)
  );
  update public.provider_capabilities capability
  set is_active = false,
      activation_updated_at = now()
  from public.need_capabilities selected
  where selected.slug = capability.capability_slug
    and capability.user_id = v_user
    and selected.category_slug = p_category_slug
    and selected.capability_type = 'service';

  for v_capability in
    select capability.*
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    where capability.user_id = v_user
      and selected.category_slug = p_category_slug
      and selected.capability_type = 'service'
      and capability.identity_type = p_to_identity
      and capability.activation_status = 'active'
    order by capability.activated_at nulls last, capability.created_at, capability.id
    for update
  loop
    begin
      perform public.activate_provider_capability(v_capability.id);
      v_restored := v_restored + 1;
    exception
      when sqlstate 'P0215' or sqlstate 'P0202' then
        get stacked diagnostics
          v_error_state = returned_sqlstate,
          v_error_message = message_text;
        if v_error_state = 'P0215'
           or v_error_message ilike '%not enabled in your market%' then
          update public.provider_capabilities
          set is_active = false,
              activation_status = 'expired',
              deactivated_at = now(),
              deactivation_reason = 'identity_switch_eligibility_failed',
              activation_updated_at = now()
          where id = v_capability.id;
        else
          raise;
        end if;
    end;
  end loop;

  return v_result || jsonb_build_object(
    'restored_eligible_capabilities', v_restored
  );
end;
$$;
revoke all on function public.switch_provider_identity(text, text, jsonb, boolean)
  from public, anon;
grant execute on function public.switch_provider_identity(text, text, jsonb, boolean)
  to authenticated;

create or replace function private.provider_activation_missing(p_capability_id uuid)
returns jsonb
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
    return jsonb_build_object('status', 'missing', 'missing', jsonb_build_array('capability'));
  end if;

  select selected.category_slug into v_category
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

  if exists (
    select 1 from public.need_capabilities selected
    where selected.slug = v_capability.capability_slug
      and selected.capability_type = 'service'
  ) and not exists (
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

create or replace function private.require_eligible_provider_need_offer()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_need public.needs_requests%rowtype;
  v_provider_country text;
  v_capability public.provider_capabilities%rowtype;
  v_identity text;
  v_status jsonb;
  v_check jsonb;
  v_found boolean := false;
  v_last_missing jsonb := '[]'::jsonb;
  v_country_check jsonb;
  v_request_country_check jsonb;
begin
  if v_user is null then
    raise exception 'Authentication is required to make an offer.'
      using errcode = '42501';
  end if;
  if new.offer_maker_id is distinct from v_user then
    raise exception 'An offer can only be submitted for the authenticated user.'
      using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 846201));
  select * into v_need
  from public.needs_requests
  where request_id = new.need_id
  for update;
  if not found or v_need.requester_id is null
     or coalesce(v_need.request_type, '') not in ('general', 'loan', 'forex') then
    raise exception 'Offers can only be made on genuine marketplace requests.'
      using errcode = 'P0201';
  end if;
  if v_need.status <> 'active'
     or (v_need.expires_at is not null and v_need.expires_at <= now())
     or coalesce(v_need.admin_review_status, 'clear') <> 'clear' then
    raise exception 'This request is expired, matched, unavailable, or under review.'
      using errcode = 'P0202';
  end if;
  if v_need.requester_id = v_user then
    raise exception 'You cannot make an offer on your own request.' using errcode = 'P0205';
  end if;
  if exists (
    select 1 from public.user_blocks user_block
    where (user_block.blocker_id = v_user and user_block.blocked_id = v_need.requester_id)
       or (user_block.blocker_id = v_need.requester_id and user_block.blocked_id = v_user)
  ) then
    raise exception 'You cannot participate in this request because one participant has blocked the other.'
      using errcode = 'P0207';
  end if;
  select profile.country into v_provider_country
  from public.profiles profile
  where profile.id = v_user;
  if v_need.category_slug is null
     or not exists (
       select 1 from public.need_categories category
       where category.slug = v_need.category_slug and category.is_active
     )
     or not private.category_is_enabled_for_country(v_need.category_slug, v_need.country)
     or not private.category_is_enabled_for_country(v_need.category_slug, v_provider_country) then
    raise exception 'This category is not enabled in the request or provider market.'
      using errcode = 'P0215';
  end if;

  for v_capability in
    select capability.*
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    join public.provider_category_profiles category_profile
      on category_profile.user_id = capability.user_id
     and category_profile.category_slug = selected.category_slug
    where capability.user_id = v_user
      and capability.is_active
      and capability.activation_status = 'active'
      and coalesce(capability.identity_type, category_profile.provider_type)
        = category_profile.provider_type
      and (
        (v_need.capability_slug is not null
          and capability.capability_slug = v_need.capability_slug)
        or (v_need.capability_slug is null
          and selected.category_slug = v_need.category_slug)
      )
    order by capability.activated_at nulls last, capability.created_at
  loop
    v_found := true;
    select category_profile.provider_type into v_identity
    from public.provider_category_profiles category_profile
    join public.need_capabilities selected
      on selected.category_slug = category_profile.category_slug
    where category_profile.user_id = v_user
      and selected.slug = v_capability.capability_slug
    limit 1;
    if not private.provider_plan_is_active(v_user) then
      v_last_missing := jsonb_build_array('provider_plan_required');
      continue;
    end if;

    v_status := private.provider_offer_activation_status(v_capability.id);
    v_check := private.check_verification_requirement(
      v_user, 'need_offer', v_need.category_slug, v_capability.capability_slug
    );
    v_country_check := private.check_country_verification_requirements(
      v_user, v_provider_country, v_need.category_slug,
      v_capability.capability_slug, v_identity
    );
    if upper(coalesce(v_need.country, ''))
       <> upper(coalesce(v_provider_country, '')) then
      v_request_country_check := private.check_country_verification_requirements(
        v_user, v_need.country, v_need.category_slug,
        v_capability.capability_slug, v_identity
      );
    else
      v_request_country_check := '{"allowed":true,"missing":[]}'::jsonb;
    end if;
    if jsonb_array_length(v_status->'missing') = 0
       and coalesce((v_check->>'allowed')::boolean, false)
       and coalesce((v_country_check->>'allowed')::boolean, false)
       and coalesce((v_request_country_check->>'allowed')::boolean, false) then
      new.status := 'pending';
      new.accepted_at := null;
      new.terms_locked_at := now();
      return new;
    end if;
    v_last_missing := coalesce(v_status->'missing', '[]'::jsonb)
      || coalesce(v_check->'missing_requirements', '[]'::jsonb)
      || coalesce(v_country_check->'missing', '[]'::jsonb)
      || coalesce(v_request_country_check->'missing', '[]'::jsonb);
  end loop;

  if not v_found then
    raise exception 'An activated matching provider capability is required to make this offer.'
      using errcode = 'P0215';
  end if;
  raise exception 'Provider offer eligibility requirements are not satisfied: %',
    v_last_missing::text using errcode = 'P0215';
end;
$$;
revoke all on function private.require_eligible_provider_need_offer()
  from public, anon, authenticated;

create or replace function private.require_active_provider_plan_for_offer()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is null or new.offer_maker_id is distinct from auth.uid() then
    raise exception 'An offer can only be submitted by the authenticated provider.'
      using errcode = '42501';
  end if;
  if not private.provider_plan_is_active(auth.uid()) then
    raise exception 'An active Provider Plan is required to make offers.'
      using errcode = 'P0204';
  end if;
  return new;
end;
$$;
revoke all on function private.require_active_provider_plan_for_offer()
  from public, anon, authenticated;

create or replace function private.restore_provider_capabilities_for_active_plan(
  p_user_id uuid
) returns void
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_capability public.provider_capabilities%rowtype;
  v_status jsonb;
begin
  if p_user_id is null or not private.provider_plan_is_active(p_user_id) then
    return;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text, 846201));
  for v_capability in
    select capability.*
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    join public.provider_category_profiles category_profile
      on category_profile.user_id = capability.user_id
     and category_profile.category_slug = selected.category_slug
    where capability.user_id = p_user_id
      and capability.activation_status = 'expired'
      and capability.activated_at is not null
      and capability.identity_type = category_profile.provider_type
      and coalesce(capability.metadata->>'is_suspended', 'false') <> 'true'
      and coalesce(capability.metadata->>'is_paused', 'false') <> 'true'
    order by capability.activated_at, capability.created_at, capability.id
    for update of capability
  loop
    update public.provider_capabilities
    set is_active = true,
        activation_status = 'active',
        deactivated_at = null,
        deactivation_reason = null,
        activation_updated_at = now()
    where id = v_capability.id;
    v_status := private.provider_activation_missing(v_capability.id);
    if jsonb_array_length(coalesce(v_status->'missing', '[]'::jsonb)) > 0 then
      update public.provider_capabilities
      set is_active = false,
          activation_status = 'expired',
          deactivated_at = now(),
          deactivation_reason = 'plan_renewal_eligibility_failed',
          activation_updated_at = now()
      where id = v_capability.id;
    else
      insert into public.provider_activation_history(
        user_id, provider_capability_id, action, reason, performed_by
      ) values (
        p_user_id, v_capability.id, 'renewed',
        'renewed_provider_plan_with_category_activation', null
      );
    end if;
  end loop;
end;
$$;
revoke all on function private.restore_provider_capabilities_for_active_plan(uuid)
  from public, anon, authenticated;

create or replace function private.enforce_subscription_activation_lifecycle()
returns trigger
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
begin
  if tg_op = 'DELETE' then
    return old;
  end if;
  if new.plan::text = 'provider' then
    perform private.restore_provider_capabilities_for_active_plan(new.user_id);
  end if;
  return new;
end;
$$;

do $$
declare
  v_user_id uuid;
begin
  for v_user_id in
    select distinct subscription.user_id
    from public.subscriptions subscription
    where subscription.plan::text = 'provider'
      and subscription.status::text = 'active'
      and subscription.expires_at is not null
      and subscription.expires_at > now()
  loop
    perform private.restore_provider_capabilities_for_active_plan(v_user_id);
  end loop;
end;
$$;

drop trigger if exists trg_0_provider_plan_required on public.need_offers;
create trigger trg_0_provider_plan_required
before insert on public.need_offers
for each row execute function private.require_active_provider_plan_for_offer();

create or replace function public.admin_set_provider_category_activation_status(
  p_user_id uuid,
  p_category_slug text,
  p_identity_type text,
  p_status text,
  p_reason text
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_registration public.provider_category_registrations%rowtype;
begin
  if not private.is_admin() then
    raise exception 'Administrator access is required.' using errcode = '42501';
  end if;
  if p_status not in ('active', 'suspended') then
    raise exception 'Activation status must be active or suspended.'
      using errcode = '22023';
  end if;
  if p_status = 'suspended' and nullif(btrim(p_reason), '') is null then
    raise exception 'A reason is required to suspend category access.'
      using errcode = '22023';
  end if;

  select * into v_registration
  from public.provider_category_registrations
  where user_id = p_user_id
    and category_slug = p_category_slug
    and identity_type = p_identity_type
  for update;
  if not found then
    raise exception 'Provider category registration was not found.'
      using errcode = 'P0002';
  end if;
  if p_status = 'active' and not exists (
    select 1 from public.provider_category_activations activation
    where activation.user_id = p_user_id
      and activation.category_slug = p_category_slug
      and activation.identity_type = p_identity_type
  ) then
    raise exception 'A category cannot be restored without an existing activation.'
      using errcode = 'P0001';
  end if;

  update public.provider_category_registrations
  set activation_status = p_status,
      status = 'activation_active',
      verification_reason = case when p_status = 'suspended'
        then left(btrim(p_reason), 500) else verification_reason end,
      reviewed_by = auth.uid(),
      reviewed_at = now(),
      updated_at = now()
  where id = v_registration.id;

  insert into public.audit_logs(
    user_id, event_type, entity_type, action, old_values, new_values
  ) values (
    auth.uid(), 'admin_action', 'provider_category_activation',
    case when p_status = 'suspended' then 'suspend_category' else 'restore_category' end,
    jsonb_build_object('activation_status', v_registration.activation_status),
    jsonb_build_object(
      'provider_user_id', p_user_id,
      'category_slug', p_category_slug,
      'identity_type', p_identity_type,
      'activation_status', p_status,
      'reason', p_reason
    )
  );

  return jsonb_build_object(
    'category_slug', p_category_slug,
    'activation_status', p_status
  );
end;
$$;
revoke all on function public.admin_set_provider_category_activation_status(
  uuid, text, text, text, text
) from public, anon;
grant execute on function public.admin_set_provider_category_activation_status(
  uuid, text, text, text, text
) to authenticated;

create or replace function public.get_provider_activation_status(
  p_capability_id uuid
) returns jsonb
language plpgsql stable security definer
set search_path = public, private, pg_temp
as $$
declare
  v_capability public.provider_capabilities%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  select * into v_capability
  from public.provider_capabilities
  where id = p_capability_id and user_id = auth.uid();
  if not found then
    raise exception 'Registered provider service was not found.' using errcode = 'P0002';
  end if;
  return private.provider_activation_missing(p_capability_id)
    || jsonb_build_object(
      'activation_status', v_capability.activation_status,
      'activated_at', v_capability.activated_at
    );
end;
$$;
revoke all on function public.get_provider_activation_status(uuid)
  from public, anon;
grant execute on function public.get_provider_activation_status(uuid)
  to authenticated;

create or replace function private.auto_activate_no_proof_provider_services(
  p_user_id uuid
) returns void
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_capability public.provider_capabilities%rowtype;
  v_status jsonb;
begin
  if p_user_id is null then
    return;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text, 846201));
  for v_capability in
    select capability.*
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    where capability.user_id = p_user_id
      and capability.identity_type is not null
      and capability.activation_status = 'inactive'
      and capability.activated_at is null
      and selected.capability_type = 'service'
      and coalesce(selected.verification_policy, 'none') <> 'required_proof'
    order by capability.created_at, capability.id
    for update of capability
  loop
    v_status := private.provider_activation_missing(v_capability.id);
    if coalesce(v_status->'missing', '[]'::jsonb) = '[]'::jsonb then
      update public.provider_capabilities
      set is_active = true,
          activation_status = 'active',
          activated_at = now(),
          deactivated_at = null,
          deactivation_reason = null,
          activation_updated_at = now()
      where id = v_capability.id;
      insert into public.provider_activation_history(
        user_id, provider_capability_id, action, reason, performed_by
      ) values (
        p_user_id, v_capability.id, 'activated',
        'automatic_no_proof_category_activation', null
      );
    end if;
  end loop;
end;
$$;
revoke all on function private.auto_activate_no_proof_provider_services(uuid)
  from public, anon, authenticated;

create or replace function public.check_provider_need_offer_eligibility(
  p_need_id uuid
) returns jsonb
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_need public.needs_requests%rowtype;
  v_provider_country text;
  v_capability public.provider_capabilities%rowtype;
  v_identity text;
  v_status jsonb;
  v_check jsonb;
  v_country_check jsonb;
  v_request_country_check jsonb;
  v_found boolean := false;
  v_missing jsonb := '[]'::jsonb;
  v_reason text := 'not_registered';
begin
  if v_user is null then
    raise exception 'Authentication is required.' using errcode = '42501';
  end if;
  select * into v_need
  from public.needs_requests
  where request_id = p_need_id;
  if not found or v_need.requester_id is null
     or coalesce(v_need.request_type, '') not in ('general', 'loan', 'forex') then
    return jsonb_build_object('eligible', false, 'reason', 'unavailable');
  end if;
  if v_need.status <> 'active'
     or (v_need.expires_at is not null and v_need.expires_at <= now())
     or coalesce(v_need.admin_review_status, 'clear') <> 'clear'
     or v_need.requester_id = v_user then
    return jsonb_build_object('eligible', false, 'reason', 'unavailable');
  end if;

  select profile.country into v_provider_country
  from public.profiles profile
  where profile.id = v_user;
  for v_capability in
    select capability.*
    from public.provider_capabilities capability
    join public.need_capabilities selected
      on selected.slug = capability.capability_slug
    join public.provider_category_profiles category_profile
      on category_profile.user_id = capability.user_id
     and category_profile.category_slug = selected.category_slug
    where capability.user_id = v_user
      and selected.capability_type = 'service'
      and selected.category_slug = v_need.category_slug
      and (v_need.capability_slug is null
        or capability.capability_slug = v_need.capability_slug)
    order by capability.created_at
  loop
    v_found := true;
    select category_profile.provider_type into v_identity
    from public.provider_category_profiles category_profile
    where category_profile.user_id = v_user
      and category_profile.category_slug = v_need.category_slug;
    if not v_capability.is_active
       or v_capability.activation_status is distinct from 'active' then
      v_reason := case
        when v_capability.activation_status = 'suspended' then 'unavailable'
        else 'not_activated'
      end;
      continue;
    end if;
    if not private.provider_plan_is_active(v_user) then
      v_reason := 'subscription_expired';
      continue;
    end if;

    v_status := private.provider_offer_activation_status(v_capability.id);
    v_check := private.check_verification_requirement(
      v_user, 'need_offer', v_need.category_slug, v_capability.capability_slug
    );
    v_country_check := private.check_country_verification_requirements(
      v_user, v_provider_country, v_need.category_slug,
      v_capability.capability_slug, v_identity
    );
    if upper(coalesce(v_need.country, ''))
       <> upper(coalesce(v_provider_country, '')) then
      v_request_country_check := private.check_country_verification_requirements(
        v_user, v_need.country, v_need.category_slug,
        v_capability.capability_slug, v_identity
      );
    else
      v_request_country_check := '{"allowed":true,"missing":[]}'::jsonb;
    end if;

    if jsonb_array_length(v_status->'missing') = 0
       and coalesce((v_check->>'allowed')::boolean, false)
       and coalesce((v_country_check->>'allowed')::boolean, false)
       and coalesce((v_request_country_check->>'allowed')::boolean, false) then
      return jsonb_build_object('eligible', true, 'reason', 'eligible');
    end if;
    v_missing := coalesce(v_status->'missing', '[]'::jsonb)
      || coalesce(v_check->'missing_requirements', '[]'::jsonb)
      || coalesce(v_country_check->'missing', '[]'::jsonb)
      || coalesce(v_request_country_check->'missing', '[]'::jsonb);
    if v_missing ?| array[
      'capability_verification', 'identity_verification', 'company_verification'
    ] then
      v_reason := 'verification_pending';
    else
      v_reason := 'not_activated';
    end if;
  end loop;
  if not v_found then
    v_reason := 'not_registered';
  end if;
  return jsonb_build_object(
    'eligible', false, 'reason', v_reason, 'missing', v_missing
  );
end;
$$;
revoke all on function public.check_provider_need_offer_eligibility(uuid)
  from public, anon;
grant execute on function public.check_provider_need_offer_eligibility(uuid)
  to authenticated;

drop policy if exists provider_activation_policy_admin_read
  on public.provider_activation_policy;
drop policy if exists provider_activation_policy_admin_write
  on public.provider_activation_policy;
revoke all on public.provider_activation_policy
  from public, anon, authenticated;
revoke all on function public.get_provider_activation_policy()
  from public, anon, authenticated;

notify pgrst, 'reload schema';
commit;
