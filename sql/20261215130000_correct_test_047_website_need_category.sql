-- Correct seeded sample requests whose subject belongs to another category.
update public.needs_requests
set category = (select name from public.need_categories where slug = 'procurement_sourcing'),
    category_slug = 'procurement_sourcing',
    capability_slug = 'bulk_procurement',
    details = jsonb_build_object('item_needed', 'Maternity ward supplies')
where title like '%Maternity Ward Supplies%'
  and specification like 'Delivery kits, sterilisation supplies, and washable sheets for a rural maternity ward.%';

update public.needs_requests
set category = (select name from public.need_categories where slug = 'technology_digital'),
    category_slug = 'technology_digital',
    capability_slug = null,
    details = jsonb_build_object('service_needed', 'Graphic design')
where title like '[TEST %] Business logo and brand guide'
  and category_slug = 'business_professional_services'
  and specification like 'Seeking a designer for a logo and a short brand usage guide.%';

update public.needs_requests
set category = (select name from public.need_categories where slug = 'technology_digital'),
    category_slug = 'technology_digital',
    capability_slug = 'website_development',
    details = jsonb_build_object('system_type', 'Website development')
where title = '[TEST 047] Website setup for local cafe'
  and category_slug = 'business_professional_services'
  and specification like 'Need a simple mobile-friendly website with menu and contact details.%';

update public.needs_requests
set category = (select name from public.need_categories where slug = 'construction_building'),
    category_slug = 'construction_building',
    capability_slug = 'electrical_works',
    details = jsonb_build_object('project_type', 'Electrical inspection', 'project_size', 'Rental units')
where title like '[TEST %] Electrical inspection for rental units'
  and category_slug = 'business_professional_services'
  and specification like 'Need an electrician to inspect wiring and provide a safety report.%';

update public.needs_requests
set category = (select name from public.need_categories where slug = 'construction_building'),
    category_slug = 'construction_building',
    capability_slug = 'surveying_services',
    details = jsonb_build_object('project_type', 'Land survey', 'project_size', 'Family plot')
where title like '[TEST %] Land survey for family plot'
  and category_slug = 'business_professional_services'
  and specification like 'Looking for a licensed surveyor to mark plot boundaries.%';

-- Bookkeeping posts must match the Accounting & Tax provider capability,
-- not the generic Company Registration capability used by older seed data.
update public.needs_requests
set capability_slug = 'accounting_tax'
where title like '[TEST %] Bookkeeping support for small business'
  and category_slug = 'business_professional_services'
  and specification like 'Need monthly bookkeeping and a simple income and expense report.%';

update public.needs_requests
set capability_slug = 'accounting_tax'
where title like '[TEST %] Tax return preparation'
  and category_slug = 'business_professional_services'
  and specification like 'Need an accountant to prepare a small business tax return.%';

update public.needs_requests
set capability_slug = 'accounting_tax'
where title like '[TEST %] Bookkeeping cleanup'
  and category_slug = 'business_professional_services'
  and specification like 'Need help organizing six months of receipts and sales records.%';

update public.needs_requests
set capability_slug = 'architecture_services'
where title like '[TEST %] Architectural plan review'
  and category_slug = 'business_professional_services'
  and specification like 'Seeking a qualified architect to review house plans before construction.%';

update public.needs_requests
set capability_slug = 'legal_services'
where title like '[TEST %] Employment contract review'
  and category_slug = 'business_professional_services'
  and specification like 'Looking for a legal professional to review a draft employment contract.%';

update public.needs_requests
set capability_slug = 'company_registration'
where title like '[TEST %] Company registration guidance'
  and category_slug = 'business_professional_services'
  and specification like 'Looking for help preparing and submitting a small company registration.%';
