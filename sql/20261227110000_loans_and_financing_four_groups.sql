-- Normalize Loans and Financing provider services to the four canonical
-- selectable groups without deleting catalogue, provider, evidence, or loan
-- product matching records. Apply once to the shared Supabase project.
begin;

alter table public.need_capabilities
  add column if not exists service_group_slug text,
  add column if not exists service_group_name text,
  add column if not exists service_sort_order integer not null default 1000;

update public.need_categories
set name = 'Loans and Financing'
where slug = 'financial_services'
  and name is distinct from 'Loans and Financing';

with canonical_groups(slug, group_slug, group_name, sort_order) as (
  values
    ('personal_financing', 'personal_financing', 'Personal Financing', 10),
    ('personal_loan_services', 'personal_financing', 'Personal Financing', 20),
    ('emergency_loan_services', 'personal_financing', 'Personal Financing', 30),
    ('salary_loan_services', 'personal_financing', 'Personal Financing', 40),
    ('medical_financing', 'personal_financing', 'Personal Financing', 50),
    ('agricultural_loan_services', 'personal_financing', 'Personal Financing', 60),
    ('livestock_financing', 'personal_financing', 'Personal Financing', 70),
    ('crop_financing', 'personal_financing', 'Personal Financing', 80),
    ('farm_equipment_financing', 'personal_financing', 'Personal Financing', 90),
    ('school_fees_financing', 'personal_financing', 'Personal Financing', 100),
    ('university_financing', 'personal_financing', 'Personal Financing', 110),
    ('education_loan_services', 'personal_financing', 'Personal Financing', 120),
    ('travel_financing', 'personal_financing', 'Personal Financing', 130),
    ('wedding_financing', 'personal_financing', 'Personal Financing', 140),
    ('other_lifestyle_financing', 'personal_financing', 'Personal Financing', 150),
    ('loan_services', 'personal_financing', 'Personal Financing', 160),
    ('bank_loan_agent', 'personal_financing', 'Personal Financing', 170),
    ('money_lender_private_lender', 'personal_financing', 'Personal Financing', 180),
    ('other_financial_services', 'personal_financing', 'Personal Financing', 190),
    ('business_financing', 'business_financing', 'Business Financing', 10),
    ('business_startup_financing', 'business_financing', 'Business Financing', 20),
    ('working_capital_financing', 'business_financing', 'Business Financing', 30),
    ('business_expansion_financing', 'business_financing', 'Business Financing', 40),
    ('sme_financing', 'business_financing', 'Business Financing', 50),
    ('asset_financing', 'asset_financing', 'Asset Financing', 10),
    ('boda_boda_financing', 'asset_financing', 'Asset Financing', 20),
    ('car_financing', 'asset_financing', 'Asset Financing', 30),
    ('tuk_tuk_financing', 'asset_financing', 'Asset Financing', 40),
    ('motorcycle_financing', 'asset_financing', 'Asset Financing', 50),
    ('smartphone_financing', 'asset_financing', 'Asset Financing', 60),
    ('laptop_financing', 'asset_financing', 'Asset Financing', 70),
    ('heavy_machinery_financing', 'asset_financing', 'Asset Financing', 80),
    ('equipment_financing', 'asset_financing', 'Asset Financing', 90),
    ('property_financing', 'property_financing', 'Property Financing', 10),
    ('mortgage_financing', 'property_financing', 'Property Financing', 20),
    ('land_financing', 'property_financing', 'Property Financing', 30),
    ('property_development_financing', 'property_financing', 'Property Financing', 40)
)
update public.need_capabilities capability
set name = canonical.group_name,
    service_group_slug = canonical.group_slug,
    service_group_name = canonical.group_name,
    service_sort_order = canonical.sort_order
from canonical_groups canonical
where capability.category_slug = 'financial_services'
  and capability.slug = canonical.slug
  and (
    capability.name is distinct from canonical.group_name
    or
    capability.service_group_slug is distinct from canonical.group_slug
    or capability.service_group_name is distinct from canonical.group_name
    or capability.service_sort_order is distinct from canonical.sort_order
  );

commit;
