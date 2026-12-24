begin;

-- Keep the public category label aligned with the app category used by Forex posts.
update public.need_categories
set name = 'Forex and Money Services'
where slug = 'forex_money_services';

-- Legacy installs may still store Forex requests under the combined loans category.
-- Move only Forex and money transfer capabilities so loan posts remain under Loans and Financing.
update public.needs_requests request
set category_slug = 'forex_money_services'
where request.category_slug = 'financial_services'
  and request.capability_slug in (
    'forex_currency_exchange',
    'forex_trading_training',
    'forex_trading_brokerage',
    'money_transfer'
  );

commit;
