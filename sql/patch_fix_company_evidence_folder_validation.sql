begin;

create or replace function private.validate_provider_capability_evidence_object()
returns trigger language plpgsql security definer
set search_path = public, private, storage, pg_temp as $$
declare
  v_user uuid;
  v_slug text;
  v_category_slug text;
  v_identity_type text;
  v_owner text;
  v_size bigint;
  v_mime text;
begin
  select pc.user_id, pc.capability_slug, nc.category_slug,
         coalesce(pc.identity_type, 'both')
    into v_user, v_slug, v_category_slug, v_identity_type
  from public.provider_capabilities pc
  join public.need_capabilities nc on nc.slug = pc.capability_slug
  where pc.id = new.provider_capability_id;
  if not found then
    raise exception 'Provider capability not found.' using errcode = 'P0212';
  end if;

  if new.file_url not like 'evidence/' || v_user::text || '/' || v_slug || '/%'
     and not (
       v_identity_type = 'company'
       and new.file_url like 'evidence/' || v_user::text || '/' || v_category_slug || '/company/%'
     ) then
    raise exception 'Evidence must use the provider capability folder.' using errcode = 'P0205';
  end if;

  select o.owner_id, (o.metadata->>'size')::bigint,
         lower(coalesce(o.metadata->>'mimetype', ''))
    into v_owner, v_size, v_mime
  from storage.objects o
  where o.bucket_id = 'provider-evidence' and o.name = new.file_url;
  if not found or v_owner is distinct from v_user::text then
    raise exception 'Evidence file is not owned by the capability provider.' using errcode = 'P0205';
  end if;
  if v_size is null or v_size < 1 or v_size > 5242880
     or v_mime not in ('image/jpeg', 'image/png', 'application/pdf') then
    raise exception 'Evidence must be JPG, PNG, or PDF and no larger than 5 MB.' using errcode = 'P0205';
  end if;
  return new;
end;
$$;

commit;
