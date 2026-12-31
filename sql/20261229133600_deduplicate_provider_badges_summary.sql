-- Deduplicated provider badges summary view.
-- Preserves public.v_provider_badges (per-slug rows used for matching/filtering)
-- while collapsing grouped capability names (e.g. the 37 Loans and Financing
-- slugs mapped to 4 canonical group names) into one badge per user/category/name/level.
begin;

create or replace view public.v_provider_badges_grouped
with (security_invoker = true)
as
select
  b.user_id,
  b.category_slug,
  b.category_name,
  b.category_icon,
  b.capability_name,
  case
    when bool_or(b.verification_level = 'provider_verified') then 'provider_verified'
    else max(b.verification_level)
  end as verification_level,
  bool_or(b.kyc_verified) as kyc_verified,
  bool_or(b.phone_verified) as phone_verified,
  count(*)::bigint as item_count,
  array_agg(b.capability_slug order by b.capability_slug) as capability_slugs
from public.v_provider_badges b
group by
  b.user_id,
  b.category_slug,
  b.category_name,
  b.category_icon,
  b.capability_name;

grant select on public.v_provider_badges_grouped to authenticated;

commit;
