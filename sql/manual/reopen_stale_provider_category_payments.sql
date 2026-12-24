-- Reopen only verification-approved registrations with a stale payment_pending
-- status and no pending/successful payment or existing category activation.
begin;

with stale_approved_registrations as (
  select registration.id
  from public.provider_category_registrations registration
  where registration.status = 'payment_pending'
    and not exists (
      select 1
      from public.category_activation_payments payment
      where payment.user_id = registration.user_id
        and payment.category_slug = registration.category_slug
        and payment.identity_type = registration.identity_type
        and payment.status in ('pending', 'successful')
    )
    and not exists (
      select 1
      from public.category_activation_payments payment
      join public.transactions txn
        on txn.provider_tx_ref = payment.provider_tx_ref
      where payment.user_id = registration.user_id
        and payment.category_slug = registration.category_slug
        and payment.identity_type = registration.identity_type
        and txn.status = 'successful'
    )
    and not exists (
      select 1
      from public.provider_category_activations activation
      where activation.user_id = registration.user_id
        and activation.category_slug = registration.category_slug
        and activation.identity_type = registration.identity_type
    )
  for update of registration
),
reopened as (
  update public.provider_category_registrations registration
  set status = 'verification_approved',
      updated_at = now()
  from stale_approved_registrations stale
  where registration.id = stale.id
  returning registration.id, registration.registration_reference,
            registration.user_id, registration.category_slug,
            registration.identity_type, registration.status
)
select * from reopened order by category_slug, user_id;

commit;
