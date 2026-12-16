-- Rename the category key while preserving existing Needs and provider links.
-- Run once on databases created before the procurement_sourcing slug change.
begin;

insert into public.need_categories (slug, name, icon, sort_order, is_active)
select 'procurement_sourcing', 'Procurement & Sourcing', icon, sort_order, is_active
from public.need_categories
where slug = 'specialized_products'
on conflict (slug) do update
set name = excluded.name,
    icon = excluded.icon,
    sort_order = excluded.sort_order,
    is_active = excluded.is_active;

-- Existing requests and provider registrations must retain their current
-- market availability even when the renamed slug is not enabled for posting.
ALTER TABLE public.needs_requests
  DISABLE TRIGGER zz_enforce_need_category_market;
ALTER TABLE public.need_offers
  DISABLE TRIGGER zz_enforce_need_offer_category_market;
ALTER TABLE public.provider_capabilities
  DISABLE TRIGGER zz_enforce_provider_service_category_market;

do $$
declare
  column_record record;
begin
  -- Update every conventional category reference after the replacement row
  -- exists, so foreign keys remain valid throughout the migration.
  for column_record in
    select c.table_schema, c.table_name, c.column_name
    from information_schema.columns c
    join information_schema.tables t
      on t.table_schema = c.table_schema
     and t.table_name = c.table_name
    where c.table_schema = 'public'
      and t.table_type = 'BASE TABLE'
      and c.column_name in ('category_slug', 'need_category_slug')
  loop
    execute format(
      'update %I.%I set %I = %L where %I = %L',
      column_record.table_schema,
      column_record.table_name,
      column_record.column_name,
      'procurement_sourcing',
      column_record.column_name,
      'specialized_products'
    );
  end loop;
end;
$$;

ALTER TABLE public.needs_requests
  ENABLE TRIGGER zz_enforce_need_category_market;
ALTER TABLE public.need_offers
  ENABLE TRIGGER zz_enforce_need_offer_category_market;
ALTER TABLE public.provider_capabilities
  ENABLE TRIGGER zz_enforce_provider_service_category_market;

update public.system_settings
set setting_key = 'needs_default_duration_procurement_sourcing_days'
where setting_key = 'needs_default_duration_specialized_products_days'
  and not exists (
    select 1 from public.system_settings existing
    where existing.setting_key = 'needs_default_duration_procurement_sourcing_days'
  );

delete from public.need_categories
where slug = 'specialized_products';

commit;
