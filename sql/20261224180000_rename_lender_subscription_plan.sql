-- Rename only the subscription-plan identifier. Loan-party fields and
-- lender terminology in loan workflows are intentionally unchanged.
-- Legacy admin setting keys are retained so existing configured limits keep
-- working. Run in Supabase Cloud after the Provider monetisation migrations.

begin;

do $$
declare
  v_has_lender boolean;
  v_has_provider boolean;
begin
  select exists (
    select 1
    from pg_type t
    join pg_namespace n on n.oid = t.typnamespace
    join pg_enum e on e.enumtypid = t.oid
    where n.nspname = 'public'
      and t.typname = 'subscription_plan_enum'
      and e.enumlabel = 'lender'
  ) into v_has_lender;

  select exists (
    select 1
    from pg_type t
    join pg_namespace n on n.oid = t.typnamespace
    join pg_enum e on e.enumtypid = t.oid
    where n.nspname = 'public'
      and t.typname = 'subscription_plan_enum'
      and e.enumlabel = 'provider'
  ) into v_has_provider;

  if v_has_lender and v_has_provider then
    raise exception 'subscription_plan_enum contains both lender and provider; resolve duplicate plan values before renaming.';
  elsif v_has_lender then
    alter type public.subscription_plan_enum rename value 'lender' to 'provider';
  elsif not v_has_provider then
    raise exception 'subscription_plan_enum has neither lender nor provider; no plan rename was applied.';
  end if;
end;
$$;

-- Update stored routine bodies after the enum rename. Match plan predicates,
-- plan CASE expressions, subscription INSERT values, and plan-based setting
-- key suffixes. Loan-party fields and JSON keys named lender remain intact.
do $$
declare
  v_routine record;
  v_definition text;
  v_updated text;
begin
  for v_routine in
    select p.oid
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and p.prokind = 'f'
      and p.prosrc ilike '%plan%'
  loop
    v_definition := pg_get_functiondef(v_routine.oid);
    v_updated := regexp_replace(
      v_definition,
      '((([[:alnum:]_]+[.])?)(v_)?plan[[:space:]]*(=|<>|!=|not[[:space:]]+in|in)[[:space:]]*[(]?[[:space:]]*)''lender''',
      '\1''provider''',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '((([[:alnum:]_]+[.])?)(v_)?plan[[:space:]]*::[[:space:]]*text[[:space:]]*(=|<>|!=|not[[:space:]]+in|in)[[:space:]]*[(]?[[:space:]]*)''lender''',
      '\1''provider''',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '((case[[:space:]]+(([[:alnum:]_]+[.])?)(v_)?plan[[:space:]]+when[[:space:]]*))''lender''',
      '\1''provider''',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '(when[[:space:]]*)''lender''([[:space:]]+then[[:space:]]+8)',
      '\1''provider''\2',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '''lender''[[:space:]]*,[[:space:]]*''provider''',
      '''provider''',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '''free''[[:space:]]*,[[:space:]]*''lender''',
      '''free'', ''provider''',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '(''max_active_requests_''[[:space:]]*\|\|[[:space:]]*)v_plan([[:space:]]*::[[:space:]]*text)?',
      '\1CASE v_plan WHEN ''provider'' THEN ''lender'' ELSE v_plan::text END',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '(''loan_products_max_active_''[[:space:]]*\|\|[[:space:]]*)v_plan([[:space:]]*::[[:space:]]*text)?',
      '\1CASE v_plan WHEN ''provider'' THEN ''lender'' ELSE v_plan::text END',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '(''loan_products_max_featured_''[[:space:]]*\|\|[[:space:]]*)v_plan([[:space:]]*::[[:space:]]*text)?',
      '\1CASE v_plan WHEN ''provider'' THEN ''lender'' ELSE v_plan::text END',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '(user_id[[:space:]]*,[[:space:]]*)''lender''([[:space:]]*,[[:space:]]*''active'')',
      '\1''provider''\2',
      'gi'
    );
    v_updated := regexp_replace(
      v_updated,
      '''first_lender_or_pro_subscription''',
      '''first_provider_or_pro_subscription''',
      'gi'
    );
    v_updated := replace(
      v_updated,
      'free, lender, and pro',
      'free, provider, and pro'
    );

    if v_updated is distinct from v_definition then
      execute v_updated;
    end if;
  end loop;
end;
$$;

alter table public.need_categories
  drop constraint if exists chk_need_categories_allowed_plans;
update public.need_categories
set allowed_plans = array_replace(allowed_plans, 'lender', 'provider')
where array_position(allowed_plans, 'lender') is not null;
alter table public.need_categories
  alter column allowed_plans set default ARRAY['free', 'provider', 'pro']::text[],
  add constraint chk_need_categories_allowed_plans
    check (allowed_plans <@ ARRAY['free', 'provider', 'pro']::text[]);

update public.referral_campaigns
set eligible_plans = array_replace(eligible_plans, 'lender', 'provider')
where array_position(eligible_plans, 'lender') is not null;
alter table public.referral_campaigns
  alter column eligible_plans set default ARRAY['free', 'provider', 'pro']::text[];

update public.provider_activation_policy
set individual_plan = 'provider'
where individual_plan = 'lender';
alter table public.provider_activation_policy
  alter column individual_plan set default 'provider';

notify pgrst, 'reload schema';

commit;
