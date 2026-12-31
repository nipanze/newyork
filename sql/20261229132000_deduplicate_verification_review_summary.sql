-- Deduplicated verification review summary view for Step 4 and admin UIs.
-- Underlying provider_capabilities, need_capabilities, evidence, and matching
-- records (including the 37 Loans and Financing slugs mapped to 4 group names)
-- are preserved intact.
begin;

create or replace view public.v_my_verification_review_summary
with (security_invoker = true)
as
with company_docs as (
  select
    s.user_id,
    s.category_slug,
    'company'::text as identity_type,
    'company_document'::text as item_kind,
    case
      when nullif(btrim(coalesce(s.file_name, '')), '') is not null
        then initcap(replace(s.document_type, '_', ' ')) || ' · ' || btrim(s.file_name)
      else initcap(replace(s.document_type, '_', ' '))
    end as display_title,
    s.status as review_status,
    nullif(btrim(coalesce(s.reject_reason, '')), '') as reject_reason,
    1::bigint as item_count,
    s.created_at as first_created_at
  from public.provider_company_verification_submissions s
),
capability_proofs_raw as (
  select
    v.user_id,
    v.category_slug,
    coalesce(pc.identity_type, 'individual') as identity_type,
    'capability_proof'::text as item_kind,
    coalesce(nullif(btrim(v.capability_name), ''), v.capability_slug) as display_title,
    case
      when v.pending_evidence_count > 0 or v.capability_status = 'pending_review'
        then 'pending'
      when v.rejected_evidence_count > 0 or v.capability_status = 'rejected'
        then 'rejected'
      when v.approved_evidence_count > 0 or v.capability_status = 'verified'
        then 'approved'
      when v.expired_evidence_count > 0
        then 'expired'
      when coalesce(v.pending_evidence_count, 0)
         + coalesce(v.approved_evidence_count, 0)
         + coalesce(v.rejected_evidence_count, 0)
         + coalesce(v.expired_evidence_count, 0) > 0
        then 'uploaded'
      else 'not_submitted'
    end as review_status,
    nullif(btrim(coalesce(v.latest_reject_reason, '')), '') as reject_reason,
    v.created_at
  from public.v_my_capability_policy_status v
  join public.provider_capabilities pc
    on pc.id = v.provider_capability_id
  where (
      v.verification_policy = 'required_proof'
      or coalesce(v.pending_evidence_count, 0)
       + coalesce(v.approved_evidence_count, 0)
       + coalesce(v.rejected_evidence_count, 0)
       + coalesce(v.expired_evidence_count, 0) > 0
      or v.capability_status in ('pending_review', 'rejected', 'verified')
    )
    and coalesce(v.capability_type, 'service') <> 'work'
),
capability_proofs_grouped as (
  select
    user_id,
    category_slug,
    identity_type,
    item_kind,
    display_title,
    review_status,
    reject_reason,
    count(*)::bigint as item_count,
    min(created_at) as first_created_at
  from capability_proofs_raw
  group by
    user_id,
    category_slug,
    identity_type,
    item_kind,
    display_title,
    review_status,
    reject_reason
)
select
  user_id,
  category_slug,
  identity_type,
  item_kind,
  display_title,
  review_status,
  reject_reason,
  item_count,
  first_created_at
from company_docs
union all
select
  user_id,
  category_slug,
  identity_type,
  item_kind,
  display_title,
  review_status,
  reject_reason,
  item_count,
  first_created_at
from capability_proofs_grouped;

grant select on public.v_my_verification_review_summary to authenticated;

commit;
