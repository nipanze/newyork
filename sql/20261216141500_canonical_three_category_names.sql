-- Canonical names and slugs for the three added marketplace categories.

do $$
begin
  if to_regclass('public.need_categories') is null then
    raise exception 'Apply the core Need category schema before this patch.';
  end if;
end;
$$;

insert into public.need_categories (slug, name, icon, sort_order, is_active)
values
  ('domestic_household', 'Domestic & Household', '🏠', 16, false),
  ('health_medical', 'Health & Medical', '⚕️', 17, false),
  ('traditional_cultural', 'Traditional & Cultural', '🪘', 18, false)
on conflict (slug) do update
set name = excluded.name,
    icon = excluded.icon,
    sort_order = excluded.sort_order;

do $$
begin
  if to_regclass('public.needs_requests') is not null then
    update public.needs_requests as requests
    set category = categories.name
    from public.need_categories as categories
    where requests.category_slug = categories.slug
      and requests.category_slug in (
        'domestic_household',
        'health_medical',
        'traditional_cultural'
      );
  end if;
end;
$$;
