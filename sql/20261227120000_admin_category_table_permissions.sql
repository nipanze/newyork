begin;

-- Restore explicit admin and service-role access after later pricing migrations
-- revoke broad client grants. Reads and writes are still protected by RLS.
alter table public.marketplace_activation_tiers enable row level security;
alter table public.marketplace_activation_prices enable row level security;
alter table public.marketplace_activation_category_overrides enable row level security;
alter table public.provider_category_registrations enable row level security;
alter table public.category_activation_payments enable row level security;

revoke all on
  public.marketplace_activation_tiers,
  public.marketplace_activation_prices,
  public.marketplace_activation_category_overrides,
  public.provider_category_registrations,
  public.category_activation_payments
  from public, anon, authenticated;

grant select on public.marketplace_activation_tiers,
  public.marketplace_activation_prices,
  public.marketplace_activation_category_overrides
  to authenticated, service_role;
grant update on public.marketplace_activation_tiers to service_role;
grant select on
  public.provider_category_registrations,
  public.category_activation_payments
  to authenticated;
grant select, insert, update, delete on
  public.provider_category_registrations,
  public.category_activation_payments
  to service_role;

drop policy if exists marketplace_activation_tiers_admin_read
  on public.marketplace_activation_tiers;
create policy marketplace_activation_tiers_admin_read
  on public.marketplace_activation_tiers
  for select to authenticated
  using (private.is_admin());

drop policy if exists marketplace_activation_prices_admin_read
  on public.marketplace_activation_prices;
create policy marketplace_activation_prices_admin_read
  on public.marketplace_activation_prices
  for select to authenticated
  using (private.is_admin());

drop policy if exists marketplace_activation_overrides_admin_read
  on public.marketplace_activation_category_overrides;
create policy marketplace_activation_overrides_admin_read
  on public.marketplace_activation_category_overrides
  for select to authenticated
  using (private.is_admin());

drop policy if exists provider_category_registrations_owner_read
  on public.provider_category_registrations;
create policy provider_category_registrations_owner_read
  on public.provider_category_registrations
  for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

drop policy if exists provider_category_registrations_admin_manage
  on public.provider_category_registrations;
create policy provider_category_registrations_admin_manage
  on public.provider_category_registrations
  for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

drop policy if exists category_activation_payments_admin_manage
  on public.category_activation_payments;
create policy category_activation_payments_admin_manage
  on public.category_activation_payments
  for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

commit;
