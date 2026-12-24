begin;

update public.need_categories
set name = 'Domestic & Household'
where slug = 'domestic_household';

update public.need_categories
set name = 'Health & Medical'
where slug = 'health_medical';

update public.need_categories
set name = 'Traditional & Cultural'
where slug = 'traditional_cultural';

commit;
