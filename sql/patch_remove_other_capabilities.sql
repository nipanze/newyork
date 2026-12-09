-- Permanently remove generic catch-all service capabilities from every
-- category except Loans & Financing. Capability references use ON DELETE
-- CASCADE, so dependent declarations and offers for these catch-all rows are
-- removed with the catalog rows.
begin;

delete from public.need_capabilities
where category_slug <> 'financial_services'
  and capability_type = 'service'
  and (
    lower(name) ~ '^other( |$|:| -)'
    or lower(slug) ~ '^other(_|$)'
  );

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
