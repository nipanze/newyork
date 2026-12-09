-- Permanently remove generic catch-all service capabilities from every
-- category except Loans & Financing. Capability references use ON DELETE
-- CASCADE, so dependent declarations and offers for these catch-all rows are
-- removed with the catalog rows.
begin;

-- Restore the complete documented Events & Celebrations service set if any
-- catalog rows were missing or inactive. This category has 10 services.
insert into public.need_capabilities
  (slug, category_slug, name, is_active, ui_group_slug, sort_order,
   service_group_slug, service_group_name, service_sort_order,
   capability_type, policy, verification_policy)
values
  ('event_planning', 'events_production', 'Event Planning', true, 'events_celebrations', 5101, 'planning_styling', 'Planning & Styling', 1, 'service', 'open', 'open'),
  ('event_decoration', 'events_production', 'Decoration', true, 'events_celebrations', 5102, 'planning_styling', 'Planning & Styling', 2, 'service', 'open', 'open'),
  ('celebration_cakes', 'events_production', 'Cakes', true, 'events_celebrations', 5103, 'planning_styling', 'Planning & Styling', 3, 'service', 'open', 'open'),
  ('celebration_catering', 'events_production', 'Catering', true, 'events_celebrations', 5104, 'planning_styling', 'Planning & Styling', 4, 'service', 'open', 'open'),
  ('tent_hire', 'events_production', 'Tents', true, 'events_celebrations', 5201, 'equipment_venue', 'Equipment & Venue', 1, 'service', 'open', 'open'),
  ('event_equipment', 'events_production', 'Event Equipment', true, 'events_celebrations', 5202, 'equipment_venue', 'Equipment & Venue', 2, 'service', 'open', 'open'),
  ('sound_systems', 'events_production', 'Sound Systems', true, 'events_celebrations', 5203, 'equipment_venue', 'Equipment & Venue', 3, 'service', 'open', 'open'),
  ('lighting_hire', 'events_production', 'Lighting', true, 'events_celebrations', 5204, 'equipment_venue', 'Equipment & Venue', 4, 'service', 'open', 'open'),
  ('celebration_mc_dj', 'events_production', 'DJs / MCs', true, 'events_celebrations', 5301, 'entertainment_transport', 'Entertainment & Transport', 1, 'service', 'open', 'open'),
  ('event_transport', 'events_production', 'Event Transport', true, 'events_celebrations', 5302, 'entertainment_transport', 'Entertainment & Transport', 2, 'service', 'open', 'open')
on conflict (slug) do update set
  category_slug = excluded.category_slug,
  name = excluded.name,
  is_active = true,
  ui_group_slug = excluded.ui_group_slug,
  sort_order = excluded.sort_order,
  service_group_slug = excluded.service_group_slug,
  service_group_name = excluded.service_group_name,
  service_sort_order = excluded.service_sort_order,
  capability_type = excluded.capability_type,
  policy = excluded.policy,
  verification_policy = excluded.verification_policy;

delete from public.need_capabilities
where category_slug <> 'financial_services'
  and capability_type = 'service'
  and (
    lower(name) ~ '^other( |$|:| -)'
    or lower(slug) ~ '^other(_|$)'
  );

-- Remove duplicate service rows with the same normalized name in a category.
-- Retain the oldest slug in lexical order; cascading references are removed.
with duplicates as (
  select slug,
         row_number() over (
           partition by category_slug,
             lower(regexp_replace(name, '[[:space:][:punct:]]+', ' ', 'g'))
           order by slug
         ) as duplicate_number
  from public.need_capabilities
  where capability_type = 'service'
    and category_slug <> 'financial_services'
)
delete from public.need_capabilities as capability
using duplicates
where capability.slug = duplicates.slug
  and duplicates.duplicate_number > 1;

commit;

-- Catalog audit queries: duplicate service names within a category.
select category_slug, lower(regexp_replace(name, '[[:space:][:punct:]]+', ' ', 'g')) as normalized_name,
       array_agg(slug order by slug) as capability_slugs, count(*) as copies
from public.need_capabilities
where capability_type = 'service'
  and category_slug <> 'financial_services'
group by category_slug, normalized_name
having count(*) > 1
order by category_slug, normalized_name;

-- Confirm there are no generic Other service rows outside financing.
select category_slug, slug, name
from public.need_capabilities
where capability_type = 'service'
  and category_slug <> 'financial_services'
  and (lower(name) ~ '^other( |$|:| -)' or lower(slug) ~ '^other(_|$)')
order by category_slug, sort_order, name;
