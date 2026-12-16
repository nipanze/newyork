-- Rename the Business & Professional Services category slug and retain all
-- existing Needs, provider, and category references.
begin;

insert into public.need_categories (slug, name, icon, sort_order, is_active)
select
  'business_professional_services',
  'Business & Professional Services',
  icon,
  sort_order,
  is_active
from public.need_categories
where slug = 'professional_services'
on conflict (slug) do update
set name = excluded.name,
    icon = excluded.icon,
    sort_order = excluded.sort_order,
    is_active = excluded.is_active;

-- Preserve existing records even if this category is disabled in some markets.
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
      'business_professional_services',
      column_record.column_name,
      'professional_services'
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
set setting_key = 'needs_default_duration_business_professional_services_days'
where setting_key = 'needs_default_duration_professional_services_days'
  and not exists (
    select 1 from public.system_settings existing
    where existing.setting_key = 'needs_default_duration_business_professional_services_days'
  );

delete from public.need_categories
where slug = 'professional_services';

commit;
