-- Universal verification policy: every activity requires a verified phone.
-- Tier A categories are open after phone verification. Tier B and Tier C
-- categories require approved identity KYC as well. Capability-level
-- credential checks remain separate and may add stricter requirements.

begin;

-- Phone verification applies to every configured verification rule, including
-- activity and capability overrides.
update public.verification_requirements
set phone_required = true,
    updated_at = now()
where is_active = true
  and phone_required = false;

-- Keep the global fallback phone-gated and identity-gated. Tier A's explicit
-- category rules below override the global identity requirement.
update public.verification_requirements
set phone_required = true,
    updated_at = now()
where scope_type = 'global'
  and is_active = true;

with tier_rules(scope_id, tier) as (values
  ('marketing_promotion', 'A'),
  ('photo_video_music_talent', 'A'),
  ('photo_video_talent', 'A'),
  ('music_video', 'A'),
  ('beauty_fashion_styling', 'A'),
  ('beauty_fashion', 'A'),
  ('events_production', 'A'),
  ('events_celebrations', 'A'),
  ('weddings_celebrations', 'A'),
  ('domestic_household', 'A'),
  ('traditional_cultural', 'A'),
  ('education_training', 'A'),
  ('business_professional_services', 'B'),
  ('technology_digital', 'B'),
  ('construction_building', 'B'),
  ('machinery_equipment', 'B'),
  ('transport_logistics', 'B'),
  ('agriculture_agribusiness', 'B'),
  ('energy_utilities', 'B'),
  ('procurement_sourcing', 'B'),
  ('pets_animal_services', 'B'),
  ('financial_services', 'C'),
  ('investment_services', 'C'),
  ('investment_opportunities', 'C'),
  ('forex_money_services', 'C'),
  ('savings_cooperatives', 'C'),
  ('property_real_estate', 'C'),
  ('health_medical', 'C'),
  ('travel_international', 'C'),
  ('business_investment', 'C')
)
update public.verification_requirements r
set identity_required = (t.tier <> 'A'),
    phone_required = true,
    provider_verification_required = case
      when t.tier = 'A' then false
      else r.provider_verification_required
    end,
    is_active = true,
    updated_at = now()
from tier_rules t
where r.scope_type = 'category'
  and r.scope_id = t.scope_id;

with tier_rules(scope_id, tier) as (values
  ('marketing_promotion', 'A'),
  ('photo_video_music_talent', 'A'),
  ('photo_video_talent', 'A'),
  ('music_video', 'A'),
  ('beauty_fashion_styling', 'A'),
  ('beauty_fashion', 'A'),
  ('events_production', 'A'),
  ('events_celebrations', 'A'),
  ('weddings_celebrations', 'A'),
  ('domestic_household', 'A'),
  ('traditional_cultural', 'A'),
  ('education_training', 'A'),
  ('business_professional_services', 'B'),
  ('technology_digital', 'B'),
  ('construction_building', 'B'),
  ('machinery_equipment', 'B'),
  ('transport_logistics', 'B'),
  ('agriculture_agribusiness', 'B'),
  ('energy_utilities', 'B'),
  ('procurement_sourcing', 'B'),
  ('pets_animal_services', 'B'),
  ('financial_services', 'C'),
  ('investment_services', 'C'),
  ('investment_opportunities', 'C'),
  ('forex_money_services', 'C'),
  ('savings_cooperatives', 'C'),
  ('property_real_estate', 'C'),
  ('health_medical', 'C'),
  ('travel_international', 'C'),
  ('business_investment', 'C')
)
insert into public.verification_requirements
  (scope_type, scope_id, identity_required, phone_required,
   provider_verification_required, evidence_requirements, is_active)
select 'category', t.scope_id, (t.tier <> 'A'), true, false, '[]'::jsonb, true
from tier_rules t
where not exists (
  select 1 from public.verification_requirements r
  where r.scope_type = 'category'
    and r.scope_id = t.scope_id
);

commit;
