-- Align Supabase-served capability labels and newly generated loan agreements
-- with the public Provider terminology.

begin;

update public.need_capabilities
set name = 'Private Financing Provider'
where slug = 'money_lender_private_lender'
  and name <> 'Private Financing Provider';

create or replace function public.fn_generate_locked_contract_text(
  p_borrower_name text,
  p_lender_name text,
  p_loan_amount bigint,
  p_interest_rate_pct numeric,
  p_total_repayment bigint,
  p_repayment_frequency text,
  p_installment_amount bigint,
  p_duration_months integer,
  p_late_fee_pct numeric,
  p_currency_code text default 'UGX'
)
returns text
language plpgsql
stable
as $$
begin
  return format(
'LOAN AGREEMENT

PARTIES
Borrower: %s
Provider: %s

LOCKED TERMS
Loan amount: %s %s
Interest rate: %s%%
Total repayment amount: %s %s
Repayment schedule: %s
Installment amount: %s %s
Duration: %s months
Start date: %s
End date: %s

LATE PAYMENT RULE
A %s%% penalty applies only to a missed installment amount, not to the total loan balance.

DISCLAIMER
Nipanze provides this agreement for convenience only. The final obligation is solely between borrower and provider. Nipanze does not enforce repayment or hold funds.

Audit timestamp: %s',
    coalesce(p_borrower_name, 'Borrower'),
    coalesce(p_lender_name, 'Provider'),
    p_currency_code,
    p_loan_amount,
    p_interest_rate_pct,
    p_currency_code,
    p_total_repayment,
    p_repayment_frequency,
    p_currency_code,
    p_installment_amount,
    p_duration_months,
    current_date,
    current_date + (p_duration_months || ' months')::interval,
    p_late_fee_pct,
    now()
  );
end;
$$;

commit;
