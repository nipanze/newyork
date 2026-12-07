-- Give a missing uploaded role-evidence object its own error code.
-- P0213 is reserved for the evidence upload rate limit and has a matching
-- user-facing app message. Keep this RPC body in sync with sql/patch.sql.
begin;

create or replace function public.submit_provider_role_qualification_evidence(
  p_provider_capability_id uuid,
  p_role_slug text,
  p_qualification_slug text,
  p_evidence_object_path text
)
returns uuid
language plpgsql
security definer
set search_path = public, private, storage
as $$
declare
  v_user_id uuid := auth.uid();
  v_capability_slug text;
  v_claim_id uuid;
  v_claim_status text;
begin
  if v_user_id is null then
    raise exception 'Not authenticated.' using errcode = '42501';
  end if;

  select pc.capability_slug, claim.id, claim.status
  into v_capability_slug, v_claim_id, v_claim_status
  from public.provider_capabilities pc
  join public.provider_role_qualification_claims claim
    on claim.provider_capability_id = pc.id
  join public.role_qualifications rq
    on rq.role_slug = claim.role_slug
   and rq.slug = claim.qualification_slug
  where pc.id = p_provider_capability_id
    and pc.user_id = v_user_id
    and claim.role_slug = p_role_slug
    and claim.qualification_slug = p_qualification_slug
    and claim.is_claimed
    and rq.is_evidence
  for update of claim;

  if not found then
    raise exception 'Claim not found or this qualification does not accept evidence.'
      using errcode = 'P0212';
  end if;
  if v_claim_status = 'verified' then
    raise exception 'Approved qualification evidence cannot be replaced.'
      using errcode = 'P0206';
  end if;

  if p_evidence_object_path is null
     or position('..' in p_evidence_object_path) > 0
     or left(
       p_evidence_object_path,
       length('evidence/' || v_user_id::text || '/' || v_capability_slug || '/')
     ) <> ('evidence/' || v_user_id::text || '/' || v_capability_slug || '/') then
    raise exception 'Evidence must be stored in the provider''s private capability folder.'
      using errcode = '22023';
  end if;

  if not exists (
    select 1
    from storage.objects so
    where so.bucket_id = 'provider-evidence'
      and so.name = p_evidence_object_path
  ) then
    raise exception 'Uploaded provider evidence was not found in private storage.'
      using errcode = 'P0220';
  end if;

  update public.provider_role_qualification_claims
  set status = 'pending_review',
      evidence_object_path = p_evidence_object_path,
      reject_reason = null,
      expires_at = null,
      reviewed_by = null,
      reviewed_at = null,
      updated_at = now()
  where id = v_claim_id;

  return v_claim_id;
end;
$$;

revoke all on function public.submit_provider_role_qualification_evidence(uuid, text, text, text)
  from public, anon;
grant execute on function public.submit_provider_role_qualification_evidence(uuid, text, text, text)
  to authenticated;

commit;
