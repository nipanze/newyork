begin;

-- Admins can manage monetisation records directly; RLS keeps provider writes
-- blocked while preserving existing owner/public read policies.
alter table public.provider_plan_options enable row level security;
alter table public.provider_plan_payments enable row level security;
alter table public.pro_membership_options enable row level security;
alter table public.pro_memberships enable row level security;
alter table public.category_activation_prices_by_category enable row level security;
alter table public.provider_category_registrations enable row level security;
alter table public.category_activation_payments enable row level security;
alter table public.provider_category_activations enable row level security;

grant select, insert, update, delete on
  public.provider_plan_options,
  public.provider_plan_payments,
  public.pro_membership_options,
  public.pro_memberships,
  public.category_activation_prices_by_category,
  public.provider_category_registrations,
  public.category_activation_payments,
  public.provider_category_activations
to authenticated;

drop policy if exists provider_plan_options_admin_manage
  on public.provider_plan_options;
create policy provider_plan_options_admin_manage
  on public.provider_plan_options for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

drop policy if exists provider_plan_payments_admin_manage
  on public.provider_plan_payments;
create policy provider_plan_payments_admin_manage
  on public.provider_plan_payments for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

drop policy if exists pro_membership_options_admin_manage
  on public.pro_membership_options;
create policy pro_membership_options_admin_manage
  on public.pro_membership_options for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

drop policy if exists pro_memberships_admin_manage
  on public.pro_memberships;
create policy pro_memberships_admin_manage
  on public.pro_memberships for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

drop policy if exists category_activation_prices_admin_manage
  on public.category_activation_prices_by_category;
create policy category_activation_prices_admin_manage
  on public.category_activation_prices_by_category for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

drop policy if exists provider_category_registrations_admin_manage
  on public.provider_category_registrations;
create policy provider_category_registrations_admin_manage
  on public.provider_category_registrations for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

drop policy if exists category_activation_payments_admin_manage
  on public.category_activation_payments;
create policy category_activation_payments_admin_manage
  on public.category_activation_payments for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

drop policy if exists provider_category_activations_admin_manage
  on public.provider_category_activations;
create policy provider_category_activations_admin_manage
  on public.provider_category_activations for all to authenticated
  using (private.is_admin())
  with check (private.is_admin());

commit;
