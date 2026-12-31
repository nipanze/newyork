-- ============================================================================
-- Nipanze – Deduplicate provider_capability_evidence rows
-- ============================================================================
-- After merging duplicate provider_capabilities rows, identical evidence rows
-- (same provider_capability_id, requirement_key, file_url, status) can share
-- the same capability ID and appear multiple times in the Admin review table.
--
-- Keeps the newest / most recently reviewed row per
-- (provider_capability_id, requirement_key, file_url, status).
--
-- Optional read-only dry run before executing:
--   select provider_capability_id, requirement_key, file_url, status, count(*)
--   from public.provider_capability_evidence
--   group by 1, 2, 3, 4
--   having count(*) > 1
--   order by count(*) desc;
-- ============================================================================

begin;

do $$
declare
  v_deleted integer := 0;
begin
  with ranked as (
    select
      id,
      row_number() over (
        partition by
          provider_capability_id,
          requirement_key,
          lower(btrim(coalesce(file_url, ''))),
          status
        order by
          coalesce(reviewed_at, updated_at, created_at) desc,
          id asc
      ) as rn
    from public.provider_capability_evidence
  )
  delete from public.provider_capability_evidence e
  using ranked r
  where e.id = r.id
    and r.rn > 1;

  get diagnostics v_deleted = row_count;
  raise notice 'Deleted % duplicate provider_capability_evidence rows.', v_deleted;
end $$;

commit;
