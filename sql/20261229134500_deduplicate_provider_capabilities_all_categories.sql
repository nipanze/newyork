-- ============================================================================
-- Nipanze – Deduplicate provider_capabilities across ALL users & categories
-- ============================================================================
-- Keeps ONE canonical row per (user_id, category_slug, identity_type,
-- normalized display name), re-points all FK references (evidence, role claims,
-- loan_products, activation history) to the kept row, and deletes redundant
-- duplicate rows atomically.
--
-- Optional read-only dry run before executing (run outside this transaction):
--   select pc.user_id, nc.category_slug,
--          coalesce(pc.identity_type, 'individual') as identity_type,
--          lower(btrim(coalesce(nc.name, pc.capability_slug))) as group_key,
--          count(*) as row_count,
--          array_agg(pc.capability_slug order by pc.created_at) as slugs
--   from public.provider_capabilities pc
--   join public.need_capabilities nc on nc.slug = pc.capability_slug
--   group by 1, 2, 3, 4
--   having count(*) > 1
--   order by row_count desc, pc.user_id;
-- ============================================================================

begin;

do $$
declare
  v_dup_count integer := 0;
  v_evidence_moved integer := 0;
  v_claims_moved integer := 0;
  v_loans_moved integer := 0;
  v_history_moved integer := 0;
  v_deleted_caps integer := 0;
  v_deleted_docs integer := 0;
begin
  create temp table _cap_dedupe_map (
    old_id uuid primary key,
    keep_id uuid not null
  ) on commit drop;

  with ranked as (
    select
      pc.id,
      pc.user_id,
      nc.category_slug,
      coalesce(pc.identity_type, 'individual') as identity_type,
      lower(btrim(coalesce(nc.name, pc.capability_slug))) as group_key,
      first_value(pc.id) over (
        partition by
          pc.user_id,
          nc.category_slug,
          coalesce(pc.identity_type, 'individual'),
          lower(btrim(coalesce(nc.name, pc.capability_slug)))
        order by
          (exists (
            select 1 from public.loan_products lp
            where lp.provider_capability_id = pc.id
          )) desc,
          (pc.verification_level = 'provider_verified') desc,
          (pc.activation_status = 'active' and pc.is_active) desc,
          (exists (
            select 1 from public.provider_capability_evidence e
            where e.provider_capability_id = pc.id
          )) desc,
          (exists (
            select 1 from public.provider_role_qualification_claims c
            where c.provider_capability_id = pc.id
          )) desc,
          (pc.capability_slug = nc.service_group_slug) desc,
          pc.created_at asc,
          pc.id asc
      ) as keep_id
    from public.provider_capabilities pc
    join public.need_capabilities nc
      on nc.slug = pc.capability_slug
  )
  insert into _cap_dedupe_map (old_id, keep_id)
  select r.id, r.keep_id
  from ranked r
  where r.id <> r.keep_id;

  select count(*) into v_dup_count from _cap_dedupe_map;
  raise notice 'Found % duplicate provider_capabilities rows to merge.', v_dup_count;

  -- Re-point provider_capability_evidence rows to keep_id
  if to_regclass('public.provider_capability_evidence') is not null then
    update public.provider_capability_evidence e
    set provider_capability_id = m.keep_id
    from _cap_dedupe_map m
    where e.provider_capability_id = m.old_id;
    get diagnostics v_evidence_moved = row_count;
    raise notice 'Re-pointed % provider_capability_evidence rows.', v_evidence_moved;
  end if;

  -- Re-point provider_role_qualification_claims (skip unique collisions)
  if to_regclass('public.provider_role_qualification_claims') is not null then
    update public.provider_role_qualification_claims c
    set provider_capability_id = m.keep_id
    from _cap_dedupe_map m
    where c.provider_capability_id = m.old_id
      and not exists (
        select 1
        from public.provider_role_qualification_claims existing
        where existing.provider_capability_id = m.keep_id
          and existing.role_slug = c.role_slug
          and existing.qualification_slug = c.qualification_slug
      );
    get diagnostics v_claims_moved = row_count;
    raise notice 'Re-pointed % provider_role_qualification_claims rows.', v_claims_moved;
  end if;

  -- Re-point loan_products (FK is on delete restrict)
  if to_regclass('public.loan_products') is not null then
    update public.loan_products lp
    set provider_capability_id = m.keep_id
    from _cap_dedupe_map m
    where lp.provider_capability_id = m.old_id;
    get diagnostics v_loans_moved = row_count;
    raise notice 'Re-pointed % loan_products rows.', v_loans_moved;
  end if;

  -- Re-point provider_activation_history
  if to_regclass('public.provider_activation_history') is not null then
    update public.provider_activation_history h
    set provider_capability_id = m.keep_id
    from _cap_dedupe_map m
    where h.provider_capability_id = m.old_id;
    get diagnostics v_history_moved = row_count;
    raise notice 'Re-pointed % provider_activation_history rows.', v_history_moved;
  end if;

  -- Delete redundant duplicate provider_capabilities rows
  delete from public.provider_capabilities pc
  using _cap_dedupe_map m
  where pc.id = m.old_id
    and not exists (
      select 1 from public.loan_products lp
      where lp.provider_capability_id = pc.id
    );
  get diagnostics v_deleted_caps = row_count;
  raise notice 'Deleted % duplicate provider_capabilities rows.', v_deleted_caps;

  -- Remove exact duplicate company verification submission rows.
  -- Temporarily disable trg_cleanup_provider_company_document_object because
  -- Supabase blocks direct DELETE from storage.objects inside SQL triggers
  -- (protect_delete error 42501).
  if to_regclass('public.provider_company_verification_submissions') is not null then
    if exists (
      select 1
      from pg_trigger
      where tgrelid = 'public.provider_company_verification_submissions'::regclass
        and tgname = 'trg_cleanup_provider_company_document_object'
        and not tgisinternal
    ) then
      alter table public.provider_company_verification_submissions
        disable trigger trg_cleanup_provider_company_document_object;
    end if;

    with ranked_docs as (
      select
        id,
        row_number() over (
          partition by
            user_id,
            category_slug,
            document_type,
            lower(btrim(coalesce(file_name, ''))),
            status
          order by
            coalesce(reviewed_at, updated_at, created_at) desc,
            id asc
        ) as rn
      from public.provider_company_verification_submissions
    )
    delete from public.provider_company_verification_submissions s
    using ranked_docs r
    where s.id = r.id
      and r.rn > 1;
    get diagnostics v_deleted_docs = row_count;
    raise notice 'Deleted % exact duplicate company verification document rows.', v_deleted_docs;

    if exists (
      select 1
      from pg_trigger
      where tgrelid = 'public.provider_company_verification_submissions'::regclass
        and tgname = 'trg_cleanup_provider_company_document_object'
        and not tgisinternal
    ) then
      alter table public.provider_company_verification_submissions
        enable trigger trg_cleanup_provider_company_document_object;
    end if;
  end if;
end $$;

commit;
