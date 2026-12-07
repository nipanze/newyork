-- Raise the provider evidence upload throttle for cloud testing.
-- Run this in the Supabase SQL editor for cloud testing.
begin;

do $$
declare
  v_function regprocedure := to_regprocedure(
    'private.save_company_category_internal(text,text[],text[],jsonb,jsonb)'
  );
  v_definition text;
begin
  if v_function is null then
    raise exception 'private.save_company_category_internal was not found.';
  end if;

  v_definition := pg_get_functiondef(v_function);

  if position('v_recent_uploads >= 10000' in v_definition) > 0 then
    return;
  end if;
  if position('v_recent_uploads >= 20' in v_definition) = 0
     and position('v_recent_uploads >= 100' in v_definition) = 0 then
    raise exception 'Expected upload limit check was not found; no change applied.';
  end if;

  if position('v_recent_uploads >= 20' in v_definition) > 0 then
    execute replace(
      v_definition,
      'v_recent_uploads >= 20',
      'v_recent_uploads >= 10000'
    );
  else
    execute replace(
      v_definition,
      'v_recent_uploads >= 100',
      'v_recent_uploads >= 10000'
    );
  end if;
end;
$$;

commit;
