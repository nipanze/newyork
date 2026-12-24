begin;

grant usage on schema public to anon, authenticated, service_role;

grant all on table public.provider_plan_options to service_role;
grant all on table public.provider_plan_payments to service_role;
grant all on table public.pro_membership_options to service_role;
grant all on table public.pro_memberships to service_role;

grant select on table public.provider_plan_options to anon, authenticated;
grant select on table public.pro_membership_options to anon, authenticated;
grant select on table public.provider_plan_payments to authenticated;
grant select on table public.pro_memberships to authenticated;

commit;
