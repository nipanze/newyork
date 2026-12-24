do $patch$
declare
  v_function regprocedure :=
    'private.save_company_category_internal(text,text[],text[],jsonb,jsonb)'::regprocedure;
  v_definition text;
  v_old text := 'if v_count + cardinality(v_services) > v_limit then';
  v_new text := $replacement$
if v_count + cardinality(v_services) > v_limit
     and v_count + cardinality(v_services) >
       v_count + (
         select count(*)
         from public.provider_capabilities pc
         join public.need_capabilities nc on nc.slug = pc.capability_slug
         where pc.user_id = v_user
           and nc.category_slug = p_category_slug
           and nc.capability_type = 'service'
           and (pc.identity_type = 'company' or pc.identity_type is null)
       ) then
$replacement$;
begin
  select pg_get_functiondef(v_function) into v_definition;

  if strpos(v_definition, v_old) > 0 then
    execute replace(v_definition, v_old, v_new);
    raise notice 'Company-category save limit check patched.';
  elsif strpos(v_definition, v_new) > 0 then
    raise notice 'Patch already applied.';
  else
    raise exception
      'Expected limit check was not found. No changes were made; the database function differs from this patch.';
  end if;
end
$patch$;