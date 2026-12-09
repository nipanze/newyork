-- Align the loan catalog with the four Loans & Financing services shown to
-- providers. Existing products and capability coverage are migrated before
-- the extra catalog categories are retired.

begin;

alter table public.loan_product_categories
  add column if not exists request_picker_name text;

insert into public.loan_product_categories
  (slug, name, sort_order, request_picker_name)
values
  ('personal', 'Personal Financing', 10, 'Personal Financing'),
  ('business', 'Business Financing', 20, 'Business Financing'),
  ('asset_financing', 'Asset Financing', 30, 'Asset Financing'),
  ('property', 'Property Financing', 40, 'Property Financing')
on conflict (slug) do update
set name = excluded.name,
    sort_order = excluded.sort_order,
    request_picker_name = excluded.request_picker_name;

insert into public.loan_product_purposes
  (category_slug, slug, name, sort_order, is_active)
select
  case
    when purpose.category_slug = 'agricultural'
      and purpose.slug = 'agricultural_equipment' then 'asset_financing'
    when purpose.category_slug = 'agricultural' then 'business'
    else 'personal'
  end,
  purpose.slug,
  purpose.name,
  purpose.sort_order + case purpose.category_slug
    when 'agricultural' then 100
    when 'education' then 200
    else 300
  end,
  purpose.is_active
from public.loan_product_purposes as purpose
where purpose.category_slug in ('agricultural', 'education', 'lifestyle')
on conflict (category_slug, slug) do nothing;

insert into public.financial_capability_loan_product_coverage
  (capability_slug, category_slug, purpose_slug)
select
  coverage.capability_slug,
  case
    when coverage.category_slug = 'agricultural'
      and coverage.purpose_slug = 'agricultural_equipment' then 'asset_financing'
    when coverage.category_slug = 'agricultural' then 'business'
    else 'personal'
  end,
  coverage.purpose_slug
from public.financial_capability_loan_product_coverage as coverage
where coverage.category_slug in ('agricultural', 'education', 'lifestyle')
on conflict do nothing;

update public.loan_products
set category_slug = case
      when category_slug = 'agricultural'
        and purpose_slug = 'agricultural_equipment' then 'asset_financing'
      when category_slug = 'agricultural' then 'business'
      else 'personal'
    end
where category_slug in ('agricultural', 'education', 'lifestyle');

delete from public.financial_capability_loan_product_coverage
where category_slug in ('agricultural', 'education', 'lifestyle');

update public.loan_product_purposes
set is_active = false
where category_slug in ('agricultural', 'education', 'lifestyle');

update public.loan_product_categories
set is_active = false
where slug in ('agricultural', 'education', 'lifestyle');

-- Retire the old picker rows completely after products and coverage have been
-- moved. Leaving inactive rows in the public lookup tables still exposes
-- duplicate categories to clients that do not filter is_active consistently.
delete from public.loan_product_purposes
where category_slug in ('agricultural', 'education', 'lifestyle');

delete from public.loan_product_categories
where slug in ('agricultural', 'education', 'lifestyle');

notify pgrst, 'reload schema';
commit;
