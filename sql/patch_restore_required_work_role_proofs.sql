-- Restore required_proof policy on exclusive work roles (e.g. security_specialist)
-- so they render pale until their qualification proof is approved in backend
-- and golden once verified, without blocking initial capability declaration.
-- Safe to rerun in the Supabase SQL editor.

begin;

with required_role_proofs(role_slug, qualification_slug, capability_slug) as (
  values
    ('security_specialist', 'cissp_cism', 'work_security_specialist'),
    ('accountant_finance_officer', 'practising_certificate', 'work_accountant_finance_officer'),
    ('lawyer_legal_officer', 'bar_admission_practising_certificate', 'work_lawyer_legal_officer'),
    ('engineer', 'registered_with_engineers_board', 'work_engineer'),
    ('architect_designer', 'registered_architect', 'work_architect_designer'),
    ('teacher_tutor', 'registered_with_teaching_board', 'work_teacher_tutor'),
    ('vocational_trainer', 'trade_certificate', 'work_vocational_trainer'),
    ('site_manager', 'safety_certification_osha', 'work_site_manager'),
    ('foreman_supervisor', 'trade_test_certificate', 'work_foreman_supervisor'),
    ('skilled_tradesperson', 'trade_test_grade_i_ii_iii', 'work_skilled_tradesperson'),
    ('surveyor', 'registered_surveyor', 'work_surveyor'),
    ('solar_electrical_technician', 'electrical_licence', 'work_solar_electrical_technician'),
    ('energy_engineer', 'registered_engineer', 'work_energy_engineer'),
    ('driver', 'valid_driving_licence_class', 'work_driver'),
    ('driving_instructor', 'instructor_licence', 'work_driving_instructor'),
    ('machine_operator', 'operator_licence_certificate', 'work_machine_operator'),
    ('equipment_mechanic', 'mechanic_trade_certificate', 'work_equipment_mechanic'),
    ('site_supervisor', 'safety_certification', 'work_site_supervisor'),
    ('veterinary_livestock_officer', 'veterinary_licence', 'work_veterinary_livestock_officer'),
    ('clearing_customs_agent', 'customs_clearing_licence', 'work_clearing_customs_agent'),
    ('visa_assistance_specialist', 'travel_agency_licence', 'work_visa_assistance_specialist'),
    ('tour_guide', 'tourism_board_guide_licence', 'work_tour_guide'),
    ('driver_guide', 'valid_driving_licence_class', 'work_driver_guide'),
    ('house_help', 'national_id', 'work_house_help'),
    ('nanny', 'police_clearance', 'work_nanny'),
    ('home_carer', 'caregiving_certificate', 'work_home_carer'),
    ('home_cook', 'food_handler_certificate', 'work_home_cook'),
    ('doctor', 'council_registration', 'work_doctor'),
    ('nurse', 'council_registration', 'work_nurse'),
    ('clinician', 'practising_licence', 'work_clinician'),
    ('medical_specialist', 'specialist_registration', 'work_medical_specialist'),
    ('optometrist', 'optometry_registration', 'work_optometrist'),
    ('dentist', 'dental_council_registration', 'work_dentist'),
    ('pharmacist', 'pharmacy_board_registration', 'work_pharmacist'),
    ('lab_technician', 'lab_council_registration', 'work_lab_technician'),
    ('physiotherapist', 'physiotherapy_registration', 'work_physiotherapist'),
    ('counsellor', 'professional_registration', 'work_counsellor'),
    ('nursing_assistant', 'assistant_certificate', 'work_nursing_assistant'),
    ('hiv_counsellor', 'facility_authorisation', 'work_hiv_counsellor'),
    ('caterer_chef', 'food_handler_certificate', 'work_caterer_chef'),
    ('massage_therapist', 'massage_therapy_certificate', 'work_massage_therapist'),
    ('spa_therapist', 'cosmetology_spa_certificate', 'work_spa_therapist'),
    ('traditional_healer', 'association_registration', 'work_traditional_healer'),
    ('duwah_practitioner', 'endorsement', 'work_duwah_practitioner'),
    ('ceremony_officiant', 'endorsement', 'work_ceremony_officiant'),
    ('angel_investor', 'identity_verification', 'work_angel_investor')
)
update public.role_qualifications q
set is_evidence = true,
    is_required_proof = true
from required_role_proofs r
where q.role_slug = r.role_slug
  and q.slug = r.qualification_slug;

with required_role_proofs(role_slug, qualification_slug, capability_slug) as (
  values
    ('security_specialist', 'cissp_cism', 'work_security_specialist'),
    ('accountant_finance_officer', 'practising_certificate', 'work_accountant_finance_officer'),
    ('lawyer_legal_officer', 'bar_admission_practising_certificate', 'work_lawyer_legal_officer'),
    ('engineer', 'registered_with_engineers_board', 'work_engineer'),
    ('architect_designer', 'registered_architect', 'work_architect_designer'),
    ('teacher_tutor', 'registered_with_teaching_board', 'work_teacher_tutor'),
    ('vocational_trainer', 'trade_certificate', 'work_vocational_trainer'),
    ('site_manager', 'safety_certification_osha', 'work_site_manager'),
    ('foreman_supervisor', 'trade_test_certificate', 'work_foreman_supervisor'),
    ('skilled_tradesperson', 'trade_test_grade_i_ii_iii', 'work_skilled_tradesperson'),
    ('surveyor', 'registered_surveyor', 'work_surveyor'),
    ('solar_electrical_technician', 'electrical_licence', 'work_solar_electrical_technician'),
    ('energy_engineer', 'registered_engineer', 'work_energy_engineer'),
    ('driver', 'valid_driving_licence_class', 'work_driver'),
    ('driving_instructor', 'instructor_licence', 'work_driving_instructor'),
    ('machine_operator', 'operator_licence_certificate', 'work_machine_operator'),
    ('equipment_mechanic', 'mechanic_trade_certificate', 'work_equipment_mechanic'),
    ('site_supervisor', 'safety_certification', 'work_site_supervisor'),
    ('veterinary_livestock_officer', 'veterinary_licence', 'work_veterinary_livestock_officer'),
    ('clearing_customs_agent', 'customs_clearing_licence', 'work_clearing_customs_agent'),
    ('visa_assistance_specialist', 'travel_agency_licence', 'work_visa_assistance_specialist'),
    ('tour_guide', 'tourism_board_guide_licence', 'work_tour_guide'),
    ('driver_guide', 'valid_driving_licence_class', 'work_driver_guide'),
    ('house_help', 'national_id', 'work_house_help'),
    ('nanny', 'police_clearance', 'work_nanny'),
    ('home_carer', 'caregiving_certificate', 'work_home_carer'),
    ('home_cook', 'food_handler_certificate', 'work_home_cook'),
    ('doctor', 'council_registration', 'work_doctor'),
    ('nurse', 'council_registration', 'work_nurse'),
    ('clinician', 'practising_licence', 'work_clinician'),
    ('medical_specialist', 'specialist_registration', 'work_medical_specialist'),
    ('optometrist', 'optometry_registration', 'work_optometrist'),
    ('dentist', 'dental_council_registration', 'work_dentist'),
    ('pharmacist', 'pharmacy_board_registration', 'work_pharmacist'),
    ('lab_technician', 'lab_council_registration', 'work_lab_technician'),
    ('physiotherapist', 'physiotherapy_registration', 'work_physiotherapist'),
    ('counsellor', 'professional_registration', 'work_counsellor'),
    ('nursing_assistant', 'assistant_certificate', 'work_nursing_assistant'),
    ('hiv_counsellor', 'facility_authorisation', 'work_hiv_counsellor'),
    ('caterer_chef', 'food_handler_certificate', 'work_caterer_chef'),
    ('massage_therapist', 'massage_therapy_certificate', 'work_massage_therapist'),
    ('spa_therapist', 'cosmetology_spa_certificate', 'work_spa_therapist'),
    ('traditional_healer', 'association_registration', 'work_traditional_healer'),
    ('duwah_practitioner', 'endorsement', 'work_duwah_practitioner'),
    ('ceremony_officiant', 'endorsement', 'work_ceremony_officiant'),
    ('angel_investor', 'identity_verification', 'work_angel_investor')
)
update public.need_capabilities c
set verification_policy = 'required_proof'
from required_role_proofs r
where c.slug = r.capability_slug;

commit;
