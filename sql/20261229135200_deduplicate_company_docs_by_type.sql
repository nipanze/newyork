-- ============================================================================
-- Nipanze – Keep 1 company verification submission per
-- (user_id, category_slug, document_type)
-- ============================================================================
-- Removes older duplicate uploads for the same user, category, and document
-- type (e.g. two approved "Business registration certificate" rows for
-- Construction & Building with different timestamps/file names).
--
-- Keeps the best row per (user_id, category_slug, document_type), preferring:
--   1. status: approved > pending > rejected
--   2. latest coalesce(reviewed_at, updated_at, created_at)
--
-- Temporarily disables trg_cleanup_provider_company_document_object because
-- Supabase blocks direct DELETE from storage.objects inside SQL triggers
-- (protect_delete error 42501).
-- ============================================================================

begin;

do $$
declare
  v_deleted integer := 0;
begin
  if to_regclass('public.provider_company_verification_submissions') is null then
    raise notice 'Table public.provider_company_verification_submissions does not exist.';
    return;
  end if;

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

  with ranked as (
    select
      id,
      row_number() over (
        partition by user_id, category_slug, document_type
        order by
          case status
            when 'approved' then 1
            when 'pending' then 2
            when 'rejected' then 3
            else 4
          end asc,
          coalesce(reviewed_at, updated_at, created_at) desc,
          id asc
      ) as rn
    from public.provider_company_verification_submissions
  )
  delete from public.provider_company_verification_submissions s
  using ranked r
  where s.id = r.id
    and r.rn > 1;

  get diagnostics v_deleted = row_count;
  raise notice 'Deleted % older duplicate company document rows.', v_deleted;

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
end $$;

commit;
