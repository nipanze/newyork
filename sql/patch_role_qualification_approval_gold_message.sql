-- Update the provider role qualification approval message to recommend using
-- GOLD for the approved work/service, rather than the professional title.
-- Safe to apply independently; this replaces only the approval message text
-- emitted by the existing admin review function.

begin;

create or replace function public.admin_review_provider_role_qualification(
  p_claim_id uuid,
  p_action text,
  p_reject_reason text default null,
  p_expires_at timestamptz default null
) returns boolean
language plpgsql security definer
set search_path = public, private, pg_temp
as $$
declare
  v_admin uuid := auth.uid();
  v_claim record;
  v_effective_expiry timestamptz := p_expires_at;
begin
  if not private.is_admin() then
    raise exception 'Unauthorized: Admin access required.' using errcode = '42501';
  end if;
  if p_action not in ('approve', 'reject', 'expire') then
    raise exception 'Action must be approve, reject, or expire.' using errcode = '22023';
  end if;
  select claim.*, pc.capability_slug, pc.user_id, rq.expires_after_days,
         nc.name as capability_name
  into v_claim
  from public.provider_role_qualification_claims claim
  join public.provider_capabilities pc on pc.id = claim.provider_capability_id
  join public.need_capabilities nc on nc.slug = pc.capability_slug
  join public.role_qualifications rq
    on rq.role_slug = claim.role_slug and rq.slug = claim.qualification_slug
  where claim.id = p_claim_id
  for update of claim;
  if not found then
    raise exception 'Provider role qualification claim not found.' using errcode = 'P0212';
  end if;
  if p_action = 'approve' and v_claim.status <> 'pending_review' then
    raise exception 'Only submitted qualification evidence can be approved.' using errcode = '22023';
  end if;
  if p_action = 'approve' and v_effective_expiry is null
     and v_claim.expires_after_days is not null then
    v_effective_expiry := now() + make_interval(days => v_claim.expires_after_days);
  end if;
  if p_action = 'approve' and v_effective_expiry is not null
     and v_effective_expiry <= now() then
    raise exception 'Evidence expiry must be in the future.' using errcode = '22023';
  end if;
  update public.provider_role_qualification_claims
  set status = case when p_action = 'approve' then 'verified'
                    when p_action = 'reject' then 'rejected' else 'expired' end,
      reject_reason = case when p_action = 'reject' then coalesce(p_reject_reason, '') else null end,
      expires_at = case when p_action = 'approve' then v_effective_expiry else expires_at end,
      reviewed_by = v_admin, reviewed_at = now(), updated_at = now()
  where id = p_claim_id;

  if p_action = 'approve' then
    insert into public.notifications(user_id, type, title, body, data)
    values (
      v_claim.user_id,
      'system',
      'Role qualification approved',
      'Your proof was approved for this work/service. Use GOLD for this service, not as a professional title.',
      jsonb_build_object(
        'kind', 'provider_role_qualification_approved',
        'capability_slug', v_claim.capability_slug,
        'role_slug', v_claim.role_slug,
        'qualification_slug', v_claim.qualification_slug,
        'claim_id', p_claim_id
      )
    );
  elsif p_action = 'reject' then
    insert into public.notifications(user_id, type, title, body, data)
    values (
      v_claim.user_id,
      'system',
      'Role qualification rejected',
      'Your qualification for ' || coalesce(nullif(btrim(v_claim.capability_name), ''), v_claim.capability_slug) || ' was rejected' ||
        case when nullif(btrim(p_reject_reason), '') is not null
          then ': ' || left(btrim(p_reject_reason), 180)
          else '.' end,
      jsonb_build_object(
        'kind', 'provider_role_qualification_rejected',
        'capability_slug', v_claim.capability_slug,
        'role_slug', v_claim.role_slug,
        'qualification_slug', v_claim.qualification_slug,
        'claim_id', p_claim_id,
        'reject_reason', p_reject_reason
      )
    );
  end if;

  insert into public.audit_logs
    (user_id, event_type, entity_type, entity_id, action, new_values)
  values
    (v_admin, 'admin_action', 'provider_role_qualification_claim', p_claim_id,
     'review_provider_role_qualification', jsonb_build_object(
       'action', p_action, 'provider_capability_id', v_claim.provider_capability_id,
       'capability_slug', v_claim.capability_slug, 'role_slug', v_claim.role_slug,
       'qualification_slug', v_claim.qualification_slug,
       'reject_reason', p_reject_reason, 'expires_at', v_effective_expiry));
  return true;
end;
$$;
revoke all on function public.admin_review_provider_role_qualification(uuid, text, text, timestamptz)
  from public, anon;
grant execute on function public.admin_review_provider_role_qualification(uuid, text, text, timestamptz)
  to authenticated;

commit;
