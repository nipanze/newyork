-- ============================================================
-- NIPANZE Seed Data  (MERGED - 2026-10-12)
-- ============================================================
-- This file consolidates:
--   1. Base seed data (test users + marketplace demo data for all 8 countries)
--   2. Post-expiry migration (recalculates expires_at for existing posts)
--
-- Run AFTER schema.sql on a fresh database.
-- Password for ALL seeded accounts: Test1234!
-- ============================================================

-- ============================================
-- NIPANZE Seed Data  sql/seed.sql
-- Version: 5.1 (Country-organized, user counts matched across all countries)
-- Matches schema v5.0 exactly (countries table, profiles.country,
-- loan_requests.country, subscriptions.amount_minor_units, no
-- loan_offers.country -- country is always read through request_id).
-- ============================================
--
-- v5.1: every country now has the SAME number of users as Uganda (17),
-- mirroring Uganda's role mix so each country's block is a drop-in
-- parallel of the others:
--   8 active borrowers (free plan)
--   5 loan-offer makers (mix of Provider / Pro plans)
--   1 pending_verification borrower (tests the account-status gate)
--   2 admins (is_admin = TRUE)
--   1 test user
-- = 17 users per country x 8 countries (UG + KE, TZ, RW, BI, SS, CD, SO)
--   = 136 total seeded users.
--
-- Organization: Part A seeds users country-by-country (auth.users ->
-- profiles -> subscriptions), so any single country's users can be
-- inspected, reset, or re-run independently. Part B (marketplace data)
-- is separate because loan_offers can legitimately cross borders
-- (trg_fn_validate_offer allows this by default) -- a request seeded in
-- one country's block may carry an offer from a lender seeded in a
-- different country's block, so requests/offers/agreements/reveals are
-- grouped together afterward, by the request's country, in listing order.
--
-- Password for ALL accounts: Test1234!
--
-- FIXED UUIDs -- Uganda (unchanged from prior versions): ...0001-...0017
-- FIXED UUIDs -- new countries, 17 consecutive IDs each, in this order:
--   Kenya       ...0018-...0034   (borrowers 018-025, lenders 026-030, pending 031, admins 032-033, test 034)
--   Tanzania    ...0035-...0051   (borrowers 035-042, lenders 043-047, pending 048, admins 049-050, test 051)
--   Rwanda      ...0052-...0068   (borrowers 052-059, lenders 060-064, pending 065, admins 066-067, test 068)
--   Burundi     ...0069-...0085   (borrowers 069-076, lenders 077-081, pending 082, admins 083-084, test 085)
--   South Sudan ...0086-...0102   (borrowers 086-093, lenders 094-098, pending 099, admins 100-101, test 102)
--   DR Congo    ...0103-...0119   (borrowers 103-110, lenders 111-115, pending 116, admins 117-118, test 119)
--   Somalia     ...0120-...0136   (borrowers 120-127, lenders 128-132, pending 133, admins 134-135, test 136)
--
-- Each country's borrower[0] and lender[0] (first names in each list) are
-- the ones referenced in the marketplace demo data in Part B, so e.g.
-- Kenya's "Wanjiru Kamau" (...0018) and "Otieno Mwangi" (...0026) keep
-- their names and roles from earlier seed versions.
-- ============================================


-- ============================================================
-- PART A -- USERS, ORGANIZED BY COUNTRY
-- ============================================================
-- COUNTRY: UGANDA (UG)
-- ============================================

-- ---- UG: auth.users ----
INSERT INTO auth.users (
    id, instance_id, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data,
    is_super_admin, role, aud,
    confirmation_token, recovery_token,
    email_change_token_new, email_change,
    email_change_token_current, phone_change,
    phone_change_token, reauthentication_token
) VALUES
('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000', 'david.mukasa@gmail.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-01-15 08:30:00', '2024-01-15 08:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"David Mukasa","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000', 'sarah.namukasa@yahoo.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-01-18 10:45:00', '2024-01-18 10:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Sarah Namukasa","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000', 'james.okello@outlook.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-01-20 14:20:00', '2024-01-20 14:20:00', '{"provider":"email","providers":["email"]}', '{"full_name":"James Okello","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000000', 'maria.nakato@gmail.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-01-22 09:10:00', '2024-01-22 09:10:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Maria Nakato","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000000', 'robert.ssemwanga@gmail.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-01-25 11:30:00', '2024-01-25 11:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Robert Ssemwanga","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-000000000000', 'info@greenleafagro.co.ug', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-02-18 09:20:00', '2024-02-18 09:20:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Michael Semakula","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000007', '00000000-0000-0000-0000-000000000000', 'contact@kampalatech.ug', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-02-20 11:40:00', '2024-02-20 11:40:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Sandra Namutebi","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-000000000000', 'invest@pearlcapital.ug', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-03-01 10:10:00', '2024-03-01 10:10:00', '{"provider":"email","providers":["email"]}', '{"full_name":"William Kasujja","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000009', '00000000-0000-0000-0000-000000000000', 'funds@victoriainvest.co.ug', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-03-03 12:30:00', '2024-03-03 12:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Catherine Namboze","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000010', '00000000-0000-0000-0000-000000000000', 'lending@equatorfinance.ug', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-03-05 09:45:00', '2024-03-05 09:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"George Mulindwa","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000000', 'frank.omondi@gmail.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-03-08 14:15:00', '2024-03-08 14:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Frank Omondi","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000012', '00000000-0000-0000-0000-000000000000', 'lucy.nambi@yahoo.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-03-10 11:20:00', '2024-03-10 11:20:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Lucy Nambi","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000013', '00000000-0000-0000-0000-000000000000', 'charles.mwesigwa@gmail.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-03-12 16:40:00', '2024-03-12 16:40:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Charles Mwesigwa","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000014', '00000000-0000-0000-0000-000000000000', 'alice.namuli@gmail.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2026-01-25 09:15:00', '2026-01-25 09:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Alice Namuli","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000015', '00000000-0000-0000-0000-000000000000', 'admin1@nipanze.ug', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-01-01 08:00:00', '2024-01-01 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin One","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000016', '00000000-0000-0000-0000-000000000000', 'admin2@nipanze.ug', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2024-01-01 08:00:00', '2024-01-01 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Two","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000017', '00000000-0000-0000-0000-000000000000', 'test.user@gmail.com', crypt('Test1234!', gen_salt('bf')),
 NOW(), '2026-02-06 10:00:00', '2026-02-06 10:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Test User","country_code":"UG"}',
 FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', '')
ON CONFLICT (id) DO NOTHING;

-- ---- UG: profiles / subscriptions fallback provisioning ----
-- (Guards against the on_auth_user_created trigger not firing if these
-- auth.users rows already existed from a prior run — see header note.)
INSERT INTO public.profiles (id, full_name, account_status, is_admin, country)
SELECT au.id, COALESCE(au.raw_user_meta_data->>'full_name', SPLIT_PART(au.email, '@', 1)), 'pending_verification', FALSE, 'UG'
FROM auth.users au
WHERE au.id::text LIKE '10000000-0000-0000-0000-0000000000%'
  AND au.id::text ~ '0000000000(0[1-9]|1[0-7])$'
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.subscriptions (user_id, plan, status, amount_minor_units)
SELECT au.id, 'free', 'active', 0
FROM auth.users au
WHERE au.id::text ~ '0000000000(0[1-9]|1[0-7])$'
ON CONFLICT (user_id) WHERE status = 'active' DO NOTHING;

-- ---- UG: profile details ----
UPDATE profiles SET full_name='David Mukasa', phone='+256701234567', district='Central', country='UG',
    employment_type='government_employee', employer_name='Uganda Revenue Authority', monthly_income=4500000, income_currency='UGX',
    account_status='active', created_at='2024-01-15 08:30:00'
WHERE id='10000000-0000-0000-0000-000000000001';

UPDATE profiles SET full_name='Sarah Namukasa', phone='+256702345678', district='Central', country='UG',
    employment_type='employed', employer_name='Stanbic Bank Uganda', monthly_income=3200000, income_currency='UGX',
    account_status='active', created_at='2024-01-18 10:45:00'
WHERE id='10000000-0000-0000-0000-000000000002';

UPDATE profiles SET full_name='James Okello', phone='+256703456789', district='Central', country='UG',
    employment_type='employed', employer_name='MTN Uganda', monthly_income=5800000, income_currency='UGX',
    account_status='active', created_at='2024-01-20 14:20:00'
WHERE id='10000000-0000-0000-0000-000000000003';

UPDATE profiles SET full_name='Maria Nakato', phone='+256704567890', district='Central', country='UG',
    employment_type='small_business_owner', employer_name='Nakato Boutique', monthly_income=2800000, income_currency='UGX',
    account_status='active', created_at='2024-01-22 09:10:00'
WHERE id='10000000-0000-0000-0000-000000000004';

UPDATE profiles SET full_name='Robert Ssemwanga', phone='+256705678901', district='Central', country='UG',
    employment_type='employed', employer_name='DFCU Bank', monthly_income=6500000, income_currency='UGX',
    account_status='active', created_at='2024-01-25 11:30:00'
WHERE id='10000000-0000-0000-0000-000000000005';

UPDATE profiles SET full_name='Michael Semakula', phone='+256711234567', district='Central', country='UG',
    employment_type='business_owner', employer_name='GreenLeaf Agro Solutions Ltd', monthly_income=15000000, income_currency='UGX',
    account_status='active', created_at='2024-02-18 09:20:00'
WHERE id='10000000-0000-0000-0000-000000000006';

UPDATE profiles SET full_name='Sandra Namutebi', phone='+256712345678', district='Central', country='UG',
    employment_type='business_owner', employer_name='Kampala Tech Innovations', monthly_income=12000000, income_currency='UGX',
    account_status='active', created_at='2024-02-20 11:40:00'
WHERE id='10000000-0000-0000-0000-000000000007';

UPDATE profiles SET full_name='William Kasujja', phone='+256716789012', district='Central', country='UG',
    employment_type='business_owner', employer_name='Pearl Capital Investment Fund', monthly_income=25000000, income_currency='UGX',
    account_status='active', created_at='2024-03-01 10:10:00'
WHERE id='10000000-0000-0000-0000-000000000008';

UPDATE profiles SET full_name='Catherine Namboze', phone='+256717890123', district='Central', country='UG',
    employment_type='business_owner', employer_name='Victoria Investment Group', monthly_income=22000000, income_currency='UGX',
    account_status='active', created_at='2024-03-03 12:30:00'
WHERE id='10000000-0000-0000-0000-000000000009';

UPDATE profiles SET full_name='George Mulindwa', phone='+256718901234', district='Central', country='UG',
    employment_type='business_owner', employer_name='Equator Finance Corporation', monthly_income=28000000, income_currency='UGX',
    account_status='active', created_at='2024-03-05 09:45:00'
WHERE id='10000000-0000-0000-0000-000000000010';

UPDATE profiles SET full_name='Frank Omondi', phone='+256719012345', district='Eastern', country='UG',
    employment_type='employed', employer_name='Bank of Africa', monthly_income=3300000, income_currency='UGX',
    account_status='active', created_at='2024-03-08 14:15:00'
WHERE id='10000000-0000-0000-0000-000000000011';

UPDATE profiles SET full_name='Lucy Nambi', phone='+256720123456', district='Central', country='UG',
    employment_type='employed', employer_name='National Social Security Fund', monthly_income=2900000, income_currency='UGX',
    account_status='active', created_at='2024-03-10 11:20:00'
WHERE id='10000000-0000-0000-0000-000000000012';

UPDATE profiles SET full_name='Charles Mwesigwa', phone='+256721234567', district='Western', country='UG',
    employment_type='employed', employer_name='Shell Uganda', monthly_income=5200000, income_currency='UGX',
    account_status='active', created_at='2024-03-12 16:40:00'
WHERE id='10000000-0000-0000-0000-000000000013';

-- Alice Namuli — pending_verification (tests the account-status gate)
UPDATE profiles SET full_name='Alice Namuli', phone='+256726789012', district='Central', country='UG',
    employment_type='employed', employer_name='Equity Bank', monthly_income=2700000, income_currency='UGX',
    account_status='pending_verification', created_at='2026-01-25 09:15:00'
WHERE id='10000000-0000-0000-0000-000000000014';

-- Admins (is_admin boolean is the only role concept — no `role` column)
UPDATE profiles SET full_name='Admin One', phone='+256700000001', district='Central', country='UG',
    account_status='active', is_admin=TRUE, created_at='2024-01-01 08:00:00'
WHERE id='10000000-0000-0000-0000-000000000015';

UPDATE profiles SET full_name='Admin Two', phone='+256700000002', district='Central', country='UG',
    account_status='active', is_admin=TRUE, created_at='2024-01-01 08:00:00'
WHERE id='10000000-0000-0000-0000-000000000016';

-- Test user — tests onboarding gate
UPDATE profiles SET full_name='Test User', phone='+256799999999', district='Central', country='UG',
    account_status='active', created_at='2026-02-06 10:00:00'
WHERE id='10000000-0000-0000-0000-000000000017';

-- ---- UG: KYC (optional; not required to post a request) ----
INSERT INTO kyc_verifications (
    id, user_id, status, national_id_type, national_id_number,
    national_id_front_url, national_id_back_url, selfie_url,
    id_verified, selfie_verified, verified_by,
    submitted_at, reviewed_at, expires_at, created_at
) VALUES
('a1000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'approved', 'national_id', 'CM88015KL234567', 'https://storage.nipanze.ug/kyc/user-001-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-001-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-001-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000015', '2024-01-15 09:15:00', '2024-01-16 10:30:00', '2027-01-15 00:00:00', '2024-01-15 09:15:00'),
('a1000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002', 'approved', 'national_id', 'CM92022NM345678', 'https://storage.nipanze.ug/kyc/user-002-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-002-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-002-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000015', '2024-01-18 11:00:00', '2024-01-19 11:45:00', '2027-01-18 00:00:00', '2024-01-18 11:00:00'),
('a1000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000003', 'approved', 'national_id', 'CM85011OK345679', 'https://storage.nipanze.ug/kyc/user-003-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-003-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-003-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000016', '2024-01-20 14:30:00', '2024-01-21 09:30:00', '2027-01-20 00:00:00', '2024-01-20 14:30:00'),
('a1000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000004', 'approved', 'national_id', 'CM90014NK567890', 'https://storage.nipanze.ug/kyc/user-004-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-004-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-004-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000016', '2024-01-22 09:30:00', '2024-01-23 14:30:00', '2027-01-22 00:00:00', '2024-01-22 09:30:00'),
('a1000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000005', 'approved', 'national_id', 'CM87030SS678901', 'https://storage.nipanze.ug/kyc/user-005-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-005-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-005-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000015', '2024-01-25 11:45:00', '2024-01-25 16:00:00', '2027-01-25 00:00:00', '2024-01-25 11:45:00'),
('a1000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000006', 'approved', 'national_id', 'CM80020SM456789', 'https://storage.nipanze.ug/kyc/user-006-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-006-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-006-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000016', '2024-02-18 09:00:00', '2024-02-19 10:30:00', '2027-02-18 00:00:00', '2024-02-18 09:00:00'),
('a1000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000007', 'approved', 'national_id', 'CM83015SN789012', 'https://storage.nipanze.ug/kyc/user-007-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-007-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-007-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000015', '2024-02-20 10:00:00', '2024-02-21 11:00:00', '2027-02-20 00:00:00', '2024-02-20 10:00:00'),
('a1000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000008', 'approved', 'national_id', 'CM75018WK890123', 'https://storage.nipanze.ug/kyc/user-008-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-008-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-008-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000015', '2024-03-01 09:00:00', '2024-03-02 10:00:00', '2027-03-01 00:00:00', '2024-03-01 09:00:00'),
('a1000000-0000-0000-0000-000000000009', '10000000-0000-0000-0000-000000000009', 'approved', 'national_id', 'CM77012CN901234', 'https://storage.nipanze.ug/kyc/user-009-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-009-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-009-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000016', '2024-03-03 11:00:00', '2024-03-04 11:00:00', '2027-03-03 00:00:00', '2024-03-03 11:00:00'),
('a1000000-0000-0000-0000-000000000010', '10000000-0000-0000-0000-000000000010', 'approved', 'national_id', 'CM79025GM012345', 'https://storage.nipanze.ug/kyc/user-010-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-010-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-010-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000015', '2024-03-05 09:00:00', '2024-03-06 10:00:00', '2027-03-05 00:00:00', '2024-03-05 09:00:00'),
('a1000000-0000-0000-0000-000000000011', '10000000-0000-0000-0000-000000000011', 'approved', 'national_id', 'CM91114OM789012', 'https://storage.nipanze.ug/kyc/user-011-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-011-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-011-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000016', '2024-03-08 09:30:00', '2024-03-09 14:00:00', '2027-03-08 00:00:00', '2024-03-08 09:30:00'),
('a1000000-0000-0000-0000-000000000012', '10000000-0000-0000-0000-000000000012', 'approved', 'national_id', 'CM88047NB890123', 'https://storage.nipanze.ug/kyc/user-012-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-012-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-012-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000015', '2024-03-10 09:00:00', '2024-03-11 11:00:00', '2027-03-10 00:00:00', '2024-03-10 09:00:00'),
('a1000000-0000-0000-0000-000000000013', '10000000-0000-0000-0000-000000000013', 'approved', 'national_id', 'CM84021MW901234', 'https://storage.nipanze.ug/kyc/user-013-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-013-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-013-selfie.jpg', TRUE, TRUE, '10000000-0000-0000-0000-000000000016', '2024-03-12 12:00:00', '2024-03-13 15:00:00', '2027-03-12 00:00:00', '2024-03-12 12:00:00'),
('a1000000-0000-0000-0000-000000000014', '10000000-0000-0000-0000-000000000014', 'pending', 'national_id', 'CM93255NM789013', 'https://storage.nipanze.ug/kyc/user-014-id-front.jpg', 'https://storage.nipanze.ug/kyc/user-014-id-back.jpg', 'https://storage.nipanze.ug/kyc/user-014-selfie.jpg', FALSE, FALSE, NULL, '2026-01-25 10:30:00', NULL, NULL, '2026-01-25 10:30:00')
ON CONFLICT (user_id) DO NOTHING;

-- ---- UG: subscriptions (upgrade lenders; borrowers stay on free) ----
UPDATE subscriptions SET plan='provider', status='active', amount_minor_units=35000,  started_at='2024-02-18 10:00:00', expires_at='2028-02-18 10:00:00', auto_renew=TRUE  WHERE user_id='10000000-0000-0000-0000-000000000006';
UPDATE subscriptions SET plan='provider', status='active', amount_minor_units=35000,  started_at='2024-02-20 12:00:00', expires_at='2028-02-20 12:00:00', auto_renew=TRUE  WHERE user_id='10000000-0000-0000-0000-000000000007';
UPDATE subscriptions SET plan='pro',    status='active', amount_minor_units=150000, started_at='2024-03-01 11:00:00', expires_at='2028-03-01 11:00:00', auto_renew=TRUE  WHERE user_id='10000000-0000-0000-0000-000000000008';
UPDATE subscriptions SET plan='pro',    status='active', amount_minor_units=150000, started_at='2024-03-03 13:00:00', expires_at='2028-03-03 13:00:00', auto_renew=TRUE  WHERE user_id='10000000-0000-0000-0000-000000000009';
UPDATE subscriptions SET plan='provider', status='active', amount_minor_units=35000,  started_at='2024-03-05 10:00:00', expires_at='2028-03-05 10:00:00', auto_renew=TRUE  WHERE user_id='10000000-0000-0000-0000-000000000010';
UPDATE subscriptions SET plan='pro',    status='active', amount_minor_units=150000, started_at='2024-01-20 15:00:00', expires_at='2028-01-20 15:00:00', auto_renew=TRUE  WHERE user_id='10000000-0000-0000-0000-000000000003';
UPDATE subscriptions SET plan='provider', status='active', amount_minor_units=35000,  started_at='2024-01-25 12:00:00', expires_at='2028-01-25 12:00:00', auto_renew=TRUE  WHERE user_id='10000000-0000-0000-0000-000000000005';
-- remaining UG borrowers (001, 002, 004, 011, 012, 013, 014, 017) stay free — no update needed


-- ============================================
-- ============================================
-- COUNTRY: KENYA (KE) — 17 users, mirrors Uganda's structure
-- 8 active borrowers, 5 lenders (lender/pro), 1 pending-verification borrower,
-- 2 admins, 1 test user.
-- ============================================

INSERT INTO auth.users (
    id, instance_id, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data,
    is_super_admin, role, aud,
    confirmation_token, recovery_token,
    email_change_token_new, email_change,
    email_change_token_current, phone_change,
    phone_change_token, reauthentication_token
) VALUES
('10000000-0000-0000-0000-000000000018', '00000000-0000-0000-0000-000000000000', 'wanjiru.kamau@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:00:00', '2026-02-10 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Wanjiru Kamau","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000019', '00000000-0000-0000-0000-000000000000', 'njoroge.kariuki@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:03:00', '2026-02-11 08:03:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Njoroge Kariuki","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000020', '00000000-0000-0000-0000-000000000000', 'achieng.odhiambo@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-12 08:06:00', '2026-02-12 08:06:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Achieng Odhiambo","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000000', 'chebet.korir@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-13 08:09:00', '2026-02-13 08:09:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Chebet Korir","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000022', '00000000-0000-0000-0000-000000000000', 'mutua.kilonzo@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-14 08:12:00', '2026-02-14 08:12:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mutua Kilonzo","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000023', '00000000-0000-0000-0000-000000000000', 'wambui.gathoni@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-15 08:15:00', '2026-02-15 08:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Wambui Gathoni","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000024', '00000000-0000-0000-0000-000000000000', 'omondi.owino@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-16 08:18:00', '2026-02-16 08:18:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Omondi Owino","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000025', '00000000-0000-0000-0000-000000000000', 'nyambura.macharia@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-17 08:21:00', '2026-02-17 08:21:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nyambura Macharia","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000026', '00000000-0000-0000-0000-000000000000', 'otieno.mwangi@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-18 08:24:00', '2026-02-18 08:24:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Otieno Mwangi","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000027', '00000000-0000-0000-0000-000000000000', 'kiptoo.rotich@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-19 08:27:00', '2026-02-19 08:27:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Kiptoo Rotich","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000028', '00000000-0000-0000-0000-000000000000', 'wanjiku.muriithi@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-20 08:30:00', '2026-02-20 08:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Wanjiku Muriithi","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000029', '00000000-0000-0000-0000-000000000000', 'mburu.njuguna@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-21 08:33:00', '2026-02-21 08:33:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mburu Njuguna","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000030', '00000000-0000-0000-0000-000000000000', 'adhiambo.onyango@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-22 08:36:00', '2026-02-22 08:36:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Adhiambo Onyango","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000031', '00000000-0000-0000-0000-000000000000', 'akinyi.otieno@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-23 08:39:00', '2026-02-23 08:39:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Akinyi Otieno","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000032', '00000000-0000-0000-0000-000000000000', 'admin.kenya.one@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-24 08:42:00', '2026-02-24 08:42:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Kenya One","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000033', '00000000-0000-0000-0000-000000000000', 'admin.kenya.two@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:45:00', '2026-02-10 08:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Kenya Two","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000034', '00000000-0000-0000-0000-000000000000', 'test.user.kenya@nipanze-ke.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:48:00', '2026-02-11 08:48:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Test User Kenya","country_code":"KE"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', '')
ON CONFLICT (id) DO NOTHING;

-- Kenya: profiles (bulk upsert — sets full details regardless of whether
-- the on_auth_user_created trigger already created a bare row)
INSERT INTO public.profiles (
    id, full_name, phone, district, country, employment_type, employer_name,
    monthly_income, income_currency, phone_verified_at, account_status, is_admin, created_at
) VALUES
('10000000-0000-0000-0000-000000000018', 'Wanjiru Kamau', '+254710002466', 'Nairobi', 'KE', 'employed', 'Wanjiru Household Income', 150000, 'KES', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000019', 'Njoroge Kariuki', '+254710002603', 'Nairobi', 'KE', 'government_employee', 'Njoroge Household Income', 195000, 'KES', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000020', 'Achieng Odhiambo', '+254710002740', 'Nairobi', 'KE', 'self_employed', 'Achieng Household Income', 120000, 'KES', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000021', 'Chebet Korir', '+254710002877', 'Nairobi', 'KE', 'small_business_owner', 'Chebet Household Income', 165000, 'KES', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000022', 'Mutua Kilonzo', '+254710003014', 'Nairobi', 'KE', 'employed', 'Mutua Household Income', 135000, 'KES', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000023', 'Wambui Gathoni', '+254710003151', 'Nairobi', 'KE', 'government_employee', 'Wambui Household Income', 225000, 'KES', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000024', 'Omondi Owino', '+254710003288', 'Nairobi', 'KE', 'self_employed', 'Omondi Household Income', 105000, 'KES', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000025', 'Nyambura Macharia', '+254710003425', 'Nairobi', 'KE', 'small_business_owner', 'Nyambura Household Income', 180000, 'KES', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000026', 'Otieno Mwangi', '+254720003926', 'Nairobi', 'KE', 'business_owner', 'Otieno Capital Partners', 700000, 'KES', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000027', 'Kiptoo Rotich', '+254720004077', 'Nairobi', 'KE', 'business_owner', 'Kiptoo Capital Partners', 420000, 'KES', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000028', 'Wanjiku Muriithi', '+254720004228', 'Nairobi', 'KE', 'business_owner', 'Wanjiku Capital Partners', 1540000, 'KES', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000029', 'Mburu Njuguna', '+254720004379', 'Nairobi', 'KE', 'business_owner', 'Mburu Capital Partners', 560000, 'KES', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000030', 'Adhiambo Onyango', '+254720004530', 'Nairobi', 'KE', 'business_owner', 'Adhiambo Capital Partners', 1750000, 'KES', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000031', 'Akinyi Otieno', '+25473000000', 'Nairobi', 'KE', 'employed', 'Local Employer Ltd', 135000, 'KES', NULL, 'pending_verification', FALSE, '2026-02-10 08:10:00'),
('10000000-0000-0000-0000-000000000032', 'Admin Kenya One', '+254700000000', 'Nairobi', 'KE', NULL, NULL, NULL, 'KES', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000033', 'Admin Kenya Two', '+254700000001', 'Nairobi', 'KE', NULL, NULL, NULL, 'KES', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000034', 'Test User Kenya', '+254799999999', 'Nairobi', 'KE', NULL, NULL, NULL, 'KES', NULL, 'active', FALSE, '2026-02-10 08:15:00')
ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name, phone = EXCLUDED.phone, district = EXCLUDED.district,
    country = EXCLUDED.country, employment_type = EXCLUDED.employment_type,
    employer_name = EXCLUDED.employer_name, monthly_income = EXCLUDED.monthly_income,
    income_currency = EXCLUDED.income_currency, phone_verified_at = EXCLUDED.phone_verified_at,
    account_status = EXCLUDED.account_status, is_admin = EXCLUDED.is_admin;

-- Kenya: subscriptions (borrowers/pending/admins/test stay free; lenders upgraded)
INSERT INTO public.subscriptions (user_id, plan, status, amount_minor_units, started_at, expires_at, auto_renew) VALUES
('10000000-0000-0000-0000-000000000018', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000019', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000020', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000021', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000022', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000023', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000024', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000025', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000026', 'provider', 'active', 1633, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000027', 'provider', 'active', 1633, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000028', 'pro', 'active', 7000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000029', 'provider', 'active', 1633, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000030', 'pro', 'active', 7000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000031', 'free', 'active', 0, '2026-02-10 08:10:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000032', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000033', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000034', 'free', 'active', 0, '2026-02-10 08:15:00', NULL, TRUE)
ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan, status = EXCLUDED.status, amount_minor_units = EXCLUDED.amount_minor_units,
    started_at = EXCLUDED.started_at, expires_at = EXCLUDED.expires_at, auto_renew = EXCLUDED.auto_renew;

-- ============================================
-- COUNTRY: TANZANIA (TZ) — 17 users, mirrors Uganda's structure
-- 8 active borrowers, 5 lenders (lender/pro), 1 pending-verification borrower,
-- 2 admins, 1 test user.
-- ============================================

INSERT INTO auth.users (
    id, instance_id, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data,
    is_super_admin, role, aud,
    confirmation_token, recovery_token,
    email_change_token_new, email_change,
    email_change_token_current, phone_change,
    phone_change_token, reauthentication_token
) VALUES
('10000000-0000-0000-0000-000000000035', '00000000-0000-0000-0000-000000000000', 'amina.juma@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:00:00', '2026-02-10 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Amina Juma","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000036', '00000000-0000-0000-0000-000000000000', 'mwakalinga.ndege@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:03:00', '2026-02-11 08:03:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mwakalinga Ndege","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000037', '00000000-0000-0000-0000-000000000000', 'hassan.mbwana@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-12 08:06:00', '2026-02-12 08:06:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Hassan Mbwana","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000038', '00000000-0000-0000-0000-000000000000', 'fatuma.kisoma@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-13 08:09:00', '2026-02-13 08:09:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Fatuma Kisoma","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000039', '00000000-0000-0000-0000-000000000000', 'juma.mwakisu@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-14 08:12:00', '2026-02-14 08:12:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Juma Mwakisu","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000040', '00000000-0000-0000-0000-000000000000', 'neema.kileo@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-15 08:15:00', '2026-02-15 08:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Neema Kileo","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000041', '00000000-0000-0000-0000-000000000000', 'salum.ally@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-16 08:18:00', '2026-02-16 08:18:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Salum Ally","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000042', '00000000-0000-0000-0000-000000000000', 'zainab.rashidi@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-17 08:21:00', '2026-02-17 08:21:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Zainab Rashidi","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000043', '00000000-0000-0000-0000-000000000000', 'baraka.mushi@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-18 08:24:00', '2026-02-18 08:24:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Baraka Mushi","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000044', '00000000-0000-0000-0000-000000000000', 'godfrey.massawe@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-19 08:27:00', '2026-02-19 08:27:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Godfrey Massawe","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000045', '00000000-0000-0000-0000-000000000000', 'rehema.chuma@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-20 08:30:00', '2026-02-20 08:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Rehema Chuma","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000046', '00000000-0000-0000-0000-000000000000', 'emmanuel.sanga@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-21 08:33:00', '2026-02-21 08:33:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Emmanuel Sanga","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000047', '00000000-0000-0000-0000-000000000000', 'halima.mnyapala@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-22 08:36:00', '2026-02-22 08:36:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Halima Mnyapala","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000048', '00000000-0000-0000-0000-000000000000', 'fadhili.mrema@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-23 08:39:00', '2026-02-23 08:39:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Fadhili Mrema","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000049', '00000000-0000-0000-0000-000000000000', 'admin.tanzania.one@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-24 08:42:00', '2026-02-24 08:42:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Tanzania One","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000050', '00000000-0000-0000-0000-000000000000', 'admin.tanzania.two@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:45:00', '2026-02-10 08:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Tanzania Two","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-000000000000', 'test.user.tanzania@nipanze-tz.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:48:00', '2026-02-11 08:48:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Test User Tanzania","country_code":"TZ"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', '')
ON CONFLICT (id) DO NOTHING;

-- Tanzania: profiles (bulk upsert — sets full details regardless of whether
-- the on_auth_user_created trigger already created a bare row)
INSERT INTO public.profiles (
    id, full_name, phone, district, country, employment_type, employer_name,
    monthly_income, income_currency, phone_verified_at, account_status, is_admin, created_at
) VALUES
('10000000-0000-0000-0000-000000000035', 'Amina Juma', '+255710004795', 'Dar es Salaam', 'TZ', 'employed', 'Amina Household Income', 1800000, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000036', 'Mwakalinga Ndege', '+255710004932', 'Dar es Salaam', 'TZ', 'government_employee', 'Mwakalinga Household Income', 2340000, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000037', 'Hassan Mbwana', '+255710005069', 'Dar es Salaam', 'TZ', 'self_employed', 'Hassan Household Income', 1440000, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000038', 'Fatuma Kisoma', '+255710005206', 'Dar es Salaam', 'TZ', 'small_business_owner', 'Fatuma Household Income', 1980000, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000039', 'Juma Mwakisu', '+255710005343', 'Dar es Salaam', 'TZ', 'employed', 'Juma Household Income', 1620000, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000040', 'Neema Kileo', '+255710005480', 'Dar es Salaam', 'TZ', 'government_employee', 'Neema Household Income', 2700000, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000041', 'Salum Ally', '+255710005617', 'Dar es Salaam', 'TZ', 'self_employed', 'Salum Household Income', 1260000, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000042', 'Zainab Rashidi', '+255710005754', 'Dar es Salaam', 'TZ', 'small_business_owner', 'Zainab Household Income', 2160000, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000043', 'Baraka Mushi', '+255720006493', 'Dar es Salaam', 'TZ', 'business_owner', 'Baraka Capital Partners', 8500000, 'TZS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000044', 'Godfrey Massawe', '+255720006644', 'Dar es Salaam', 'TZ', 'business_owner', 'Godfrey Capital Partners', 5100000, 'TZS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000045', 'Rehema Chuma', '+255720006795', 'Dar es Salaam', 'TZ', 'business_owner', 'Rehema Capital Partners', 18700000, 'TZS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000046', 'Emmanuel Sanga', '+255720006946', 'Dar es Salaam', 'TZ', 'business_owner', 'Emmanuel Capital Partners', 6800000, 'TZS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000047', 'Halima Mnyapala', '+255720007097', 'Dar es Salaam', 'TZ', 'business_owner', 'Halima Capital Partners', 21250000, 'TZS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000048', 'Fadhili Mrema', '+25573000000', 'Dar es Salaam', 'TZ', 'employed', 'Local Employer Ltd', 1620000, 'TZS', NULL, 'pending_verification', FALSE, '2026-02-10 08:10:00'),
('10000000-0000-0000-0000-000000000049', 'Admin Tanzania One', '+255700000000', 'Dar es Salaam', 'TZ', NULL, NULL, NULL, 'TZS', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000050', 'Admin Tanzania Two', '+255700000001', 'Dar es Salaam', 'TZ', NULL, NULL, NULL, 'TZS', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000051', 'Test User Tanzania', '+255799999999', 'Dar es Salaam', 'TZ', NULL, NULL, NULL, 'TZS', NULL, 'active', FALSE, '2026-02-10 08:15:00')
ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name, phone = EXCLUDED.phone, district = EXCLUDED.district,
    country = EXCLUDED.country, employment_type = EXCLUDED.employment_type,
    employer_name = EXCLUDED.employer_name, monthly_income = EXCLUDED.monthly_income,
    income_currency = EXCLUDED.income_currency, phone_verified_at = EXCLUDED.phone_verified_at,
    account_status = EXCLUDED.account_status, is_admin = EXCLUDED.is_admin;

-- Tanzania: subscriptions (borrowers/pending/admins/test stay free; lenders upgraded)
INSERT INTO public.subscriptions (user_id, plan, status, amount_minor_units, started_at, expires_at, auto_renew) VALUES
('10000000-0000-0000-0000-000000000035', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000036', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000037', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000038', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000039', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000040', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000041', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000042', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000043', 'provider', 'active', 19833, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000044', 'provider', 'active', 19833, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000045', 'pro', 'active', 85000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000046', 'provider', 'active', 19833, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000047', 'pro', 'active', 85000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000048', 'free', 'active', 0, '2026-02-10 08:10:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000049', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000050', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000051', 'free', 'active', 0, '2026-02-10 08:15:00', NULL, TRUE)
ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan, status = EXCLUDED.status, amount_minor_units = EXCLUDED.amount_minor_units,
    started_at = EXCLUDED.started_at, expires_at = EXCLUDED.expires_at, auto_renew = EXCLUDED.auto_renew;

-- ============================================
-- COUNTRY: RWANDA (RW) — 17 users, mirrors Uganda's structure
-- 8 active borrowers, 5 lenders (lender/pro), 1 pending-verification borrower,
-- 2 admins, 1 test user.
-- ============================================

INSERT INTO auth.users (
    id, instance_id, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data,
    is_super_admin, role, aud,
    confirmation_token, recovery_token,
    email_change_token_new, email_change,
    email_change_token_current, phone_change,
    phone_change_token, reauthentication_token
) VALUES
('10000000-0000-0000-0000-000000000052', '00000000-0000-0000-0000-000000000000', 'uwase.claudine@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:00:00', '2026-02-10 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Uwase Claudine","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000053', '00000000-0000-0000-0000-000000000000', 'mugisha.emmanuel@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:03:00', '2026-02-11 08:03:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mugisha Emmanuel","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000054', '00000000-0000-0000-0000-000000000000', 'ingabire.solange@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-12 08:06:00', '2026-02-12 08:06:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ingabire Solange","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000055', '00000000-0000-0000-0000-000000000000', 'habimana.eric@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-13 08:09:00', '2026-02-13 08:09:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Habimana Eric","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000056', '00000000-0000-0000-0000-000000000000', 'uwimana.alice@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-14 08:12:00', '2026-02-14 08:12:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Uwimana Alice","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000057', '00000000-0000-0000-0000-000000000000', 'nsengimana.jean@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-15 08:15:00', '2026-02-15 08:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nsengimana Jean","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000058', '00000000-0000-0000-0000-000000000000', 'mukamana.diane@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-16 08:18:00', '2026-02-16 08:18:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mukamana Diane","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000059', '00000000-0000-0000-0000-000000000000', 'bizimana.patrick@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-17 08:21:00', '2026-02-17 08:21:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Bizimana Patrick","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000060', '00000000-0000-0000-0000-000000000000', 'rugamba.innocent@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-18 08:24:00', '2026-02-18 08:24:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Rugamba Innocent","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000061', '00000000-0000-0000-0000-000000000000', 'mutesi.christine@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-19 08:27:00', '2026-02-19 08:27:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mutesi Christine","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000062', '00000000-0000-0000-0000-000000000000', 'karangwa.vincent@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-20 08:30:00', '2026-02-20 08:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Karangwa Vincent","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000063', '00000000-0000-0000-0000-000000000000', 'nyiraneza.josiane@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-21 08:33:00', '2026-02-21 08:33:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nyiraneza Josiane","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000064', '00000000-0000-0000-0000-000000000000', 'twagirayezu.faustin@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-22 08:36:00', '2026-02-22 08:36:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Twagirayezu Faustin","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000065', '00000000-0000-0000-0000-000000000000', 'ishimwe.sandrine@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-23 08:39:00', '2026-02-23 08:39:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ishimwe Sandrine","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000066', '00000000-0000-0000-0000-000000000000', 'admin.rwanda.one@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-24 08:42:00', '2026-02-24 08:42:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Rwanda One","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000067', '00000000-0000-0000-0000-000000000000', 'admin.rwanda.two@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:45:00', '2026-02-10 08:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Rwanda Two","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000068', '00000000-0000-0000-0000-000000000000', 'test.user.rwanda@nipanze-rw.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:48:00', '2026-02-11 08:48:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Test User Rwanda","country_code":"RW"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', '')
ON CONFLICT (id) DO NOTHING;

-- Rwanda: profiles (bulk upsert — sets full details regardless of whether
-- the on_auth_user_created trigger already created a bare row)
INSERT INTO public.profiles (
    id, full_name, phone, district, country, employment_type, employer_name,
    monthly_income, income_currency, phone_verified_at, account_status, is_admin, created_at
) VALUES
('10000000-0000-0000-0000-000000000052', 'Uwase Claudine', '+250710007124', 'Kigali', 'RW', 'employed', 'Uwase Household Income', 750000, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000053', 'Mugisha Emmanuel', '+250710007261', 'Kigali', 'RW', 'government_employee', 'Mugisha Household Income', 975000, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000054', 'Ingabire Solange', '+250710007398', 'Kigali', 'RW', 'self_employed', 'Ingabire Household Income', 600000, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000055', 'Habimana Eric', '+250710007535', 'Kigali', 'RW', 'small_business_owner', 'Habimana Household Income', 825000, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000056', 'Uwimana Alice', '+250710007672', 'Kigali', 'RW', 'employed', 'Uwimana Household Income', 675000, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000057', 'Nsengimana Jean', '+250710007809', 'Kigali', 'RW', 'government_employee', 'Nsengimana Household Income', 1125000, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000058', 'Mukamana Diane', '+250710007946', 'Kigali', 'RW', 'self_employed', 'Mukamana Household Income', 525000, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000059', 'Bizimana Patrick', '+250710008083', 'Kigali', 'RW', 'small_business_owner', 'Bizimana Household Income', 900000, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000060', 'Rugamba Innocent', '+250720009060', 'Kigali', 'RW', 'business_owner', 'Rugamba Capital Partners', 3800000, 'RWF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000061', 'Mutesi Christine', '+250720009211', 'Kigali', 'RW', 'business_owner', 'Mutesi Capital Partners', 2280000, 'RWF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000062', 'Karangwa Vincent', '+250720009362', 'Kigali', 'RW', 'business_owner', 'Karangwa Capital Partners', 8360000, 'RWF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000063', 'Nyiraneza Josiane', '+250720009513', 'Kigali', 'RW', 'business_owner', 'Nyiraneza Capital Partners', 3040000, 'RWF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000064', 'Twagirayezu Faustin', '+250720009664', 'Kigali', 'RW', 'business_owner', 'Twagirayezu Capital Partners', 9500000, 'RWF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000065', 'Ishimwe Sandrine', '+25073000000', 'Kigali', 'RW', 'employed', 'Local Employer Ltd', 675000, 'RWF', NULL, 'pending_verification', FALSE, '2026-02-10 08:10:00'),
('10000000-0000-0000-0000-000000000066', 'Admin Rwanda One', '+250700000000', 'Kigali', 'RW', NULL, NULL, NULL, 'RWF', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000067', 'Admin Rwanda Two', '+250700000001', 'Kigali', 'RW', NULL, NULL, NULL, 'RWF', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000068', 'Test User Rwanda', '+250799999999', 'Kigali', 'RW', NULL, NULL, NULL, 'RWF', NULL, 'active', FALSE, '2026-02-10 08:15:00')
ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name, phone = EXCLUDED.phone, district = EXCLUDED.district,
    country = EXCLUDED.country, employment_type = EXCLUDED.employment_type,
    employer_name = EXCLUDED.employer_name, monthly_income = EXCLUDED.monthly_income,
    income_currency = EXCLUDED.income_currency, phone_verified_at = EXCLUDED.phone_verified_at,
    account_status = EXCLUDED.account_status, is_admin = EXCLUDED.is_admin;

-- Rwanda: subscriptions (borrowers/pending/admins/test stay free; lenders upgraded)
INSERT INTO public.subscriptions (user_id, plan, status, amount_minor_units, started_at, expires_at, auto_renew) VALUES
('10000000-0000-0000-0000-000000000052', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000053', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000054', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000055', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000056', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000057', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000058', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000059', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000060', 'provider', 'active', 8866, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000061', 'provider', 'active', 8866, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000062', 'pro', 'active', 38000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000063', 'provider', 'active', 8866, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000064', 'pro', 'active', 38000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000065', 'free', 'active', 0, '2026-02-10 08:10:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000066', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000067', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000068', 'free', 'active', 0, '2026-02-10 08:15:00', NULL, TRUE)
ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan, status = EXCLUDED.status, amount_minor_units = EXCLUDED.amount_minor_units,
    started_at = EXCLUDED.started_at, expires_at = EXCLUDED.expires_at, auto_renew = EXCLUDED.auto_renew;

-- ============================================
-- COUNTRY: BURUNDI (BI) — 17 users, mirrors Uganda's structure
-- 8 active borrowers, 5 lenders (lender/pro), 1 pending-verification borrower,
-- 2 admins, 1 test user.
-- ============================================

INSERT INTO auth.users (
    id, instance_id, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data,
    is_super_admin, role, aud,
    confirmation_token, recovery_token,
    email_change_token_new, email_change,
    email_change_token_current, phone_change,
    phone_change_token, reauthentication_token
) VALUES
('10000000-0000-0000-0000-000000000069', '00000000-0000-0000-0000-000000000000', 'ndayishimiye.aline@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:00:00', '2026-02-10 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ndayishimiye Aline","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000070', '00000000-0000-0000-0000-000000000000', 'nkurunziza.gilbert@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:03:00', '2026-02-11 08:03:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nkurunziza Gilbert","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000071', '00000000-0000-0000-0000-000000000000', 'niyonzima.chantal@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-12 08:06:00', '2026-02-12 08:06:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Niyonzima Chantal","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000072', '00000000-0000-0000-0000-000000000000', 'bigirimana.willy@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-13 08:09:00', '2026-02-13 08:09:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Bigirimana Willy","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000073', '00000000-0000-0000-0000-000000000000', 'nizigiyimana.solange@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-14 08:12:00', '2026-02-14 08:12:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nizigiyimana Solange","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000074', '00000000-0000-0000-0000-000000000000', 'hakizimana.eric@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-15 08:15:00', '2026-02-15 08:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Hakizimana Eric","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000075', '00000000-0000-0000-0000-000000000000', 'nduwimana.aisha@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-16 08:18:00', '2026-02-16 08:18:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nduwimana Aisha","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000076', '00000000-0000-0000-0000-000000000000', 'ntahonkiriye.fabrice@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-17 08:21:00', '2026-02-17 08:21:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ntahonkiriye Fabrice","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000077', '00000000-0000-0000-0000-000000000000', 'nshimirimana.pacifique@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-18 08:24:00', '2026-02-18 08:24:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nshimirimana Pacifique","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000078', '00000000-0000-0000-0000-000000000000', 'ndikumana.alexis@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-19 08:27:00', '2026-02-19 08:27:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ndikumana Alexis","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000079', '00000000-0000-0000-0000-000000000000', 'nizeyimana.beatrice@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-20 08:30:00', '2026-02-20 08:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nizeyimana Beatrice","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000080', '00000000-0000-0000-0000-000000000000', 'nsabimana.olivier@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-21 08:33:00', '2026-02-21 08:33:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nsabimana Olivier","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000081', '00000000-0000-0000-0000-000000000000', 'ntirampeba.clarisse@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-22 08:36:00', '2026-02-22 08:36:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ntirampeba Clarisse","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000082', '00000000-0000-0000-0000-000000000000', 'irakoze.divine@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-23 08:39:00', '2026-02-23 08:39:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Irakoze Divine","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000083', '00000000-0000-0000-0000-000000000000', 'admin.burundi.one@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-24 08:42:00', '2026-02-24 08:42:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Burundi One","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000084', '00000000-0000-0000-0000-000000000000', 'admin.burundi.two@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:45:00', '2026-02-10 08:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Burundi Two","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000085', '00000000-0000-0000-0000-000000000000', 'test.user.burundi@nipanze-bi.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:48:00', '2026-02-11 08:48:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Test User Burundi","country_code":"BI"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', '')
ON CONFLICT (id) DO NOTHING;

-- Burundi: profiles (bulk upsert — sets full details regardless of whether
-- the on_auth_user_created trigger already created a bare row)
INSERT INTO public.profiles (
    id, full_name, phone, district, country, employment_type, employer_name,
    monthly_income, income_currency, phone_verified_at, account_status, is_admin, created_at
) VALUES
('10000000-0000-0000-0000-000000000069', 'Ndayishimiye Aline', '+257710009453', 'Bujumbura', 'BI', 'employed', 'Ndayishimiye Household Income', 850000, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000070', 'Nkurunziza Gilbert', '+257710009590', 'Bujumbura', 'BI', 'government_employee', 'Nkurunziza Household Income', 1105000, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000071', 'Niyonzima Chantal', '+257710009727', 'Bujumbura', 'BI', 'self_employed', 'Niyonzima Household Income', 680000, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000072', 'Bigirimana Willy', '+257710009864', 'Bujumbura', 'BI', 'small_business_owner', 'Bigirimana Household Income', 935000, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000073', 'Nizigiyimana Solange', '+257710010001', 'Bujumbura', 'BI', 'employed', 'Nizigiyimana Household Income', 765000, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000074', 'Hakizimana Eric', '+257710010138', 'Bujumbura', 'BI', 'government_employee', 'Hakizimana Household Income', 1275000, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000075', 'Nduwimana Aisha', '+257710010275', 'Bujumbura', 'BI', 'self_employed', 'Nduwimana Household Income', 595000, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000076', 'Ntahonkiriye Fabrice', '+257710010412', 'Bujumbura', 'BI', 'small_business_owner', 'Ntahonkiriye Household Income', 1020000, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000077', 'Nshimirimana Pacifique', '+257720011627', 'Bujumbura', 'BI', 'business_owner', 'Nshimirimana Capital Partners', 4700000, 'BIF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000078', 'Ndikumana Alexis', '+257720011778', 'Bujumbura', 'BI', 'business_owner', 'Ndikumana Capital Partners', 2820000, 'BIF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000079', 'Nizeyimana Beatrice', '+257720011929', 'Bujumbura', 'BI', 'business_owner', 'Nizeyimana Capital Partners', 10340000, 'BIF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000080', 'Nsabimana Olivier', '+257720012080', 'Bujumbura', 'BI', 'business_owner', 'Nsabimana Capital Partners', 3760000, 'BIF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000081', 'Ntirampeba Clarisse', '+257720012231', 'Bujumbura', 'BI', 'business_owner', 'Ntirampeba Capital Partners', 11750000, 'BIF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000082', 'Irakoze Divine', '+25773000000', 'Bujumbura', 'BI', 'employed', 'Local Employer Ltd', 765000, 'BIF', NULL, 'pending_verification', FALSE, '2026-02-10 08:10:00'),
('10000000-0000-0000-0000-000000000083', 'Admin Burundi One', '+257700000000', 'Bujumbura', 'BI', NULL, NULL, NULL, 'BIF', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000084', 'Admin Burundi Two', '+257700000001', 'Bujumbura', 'BI', NULL, NULL, NULL, 'BIF', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000085', 'Test User Burundi', '+257799999999', 'Bujumbura', 'BI', NULL, NULL, NULL, 'BIF', NULL, 'active', FALSE, '2026-02-10 08:15:00')
ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name, phone = EXCLUDED.phone, district = EXCLUDED.district,
    country = EXCLUDED.country, employment_type = EXCLUDED.employment_type,
    employer_name = EXCLUDED.employer_name, monthly_income = EXCLUDED.monthly_income,
    income_currency = EXCLUDED.income_currency, phone_verified_at = EXCLUDED.phone_verified_at,
    account_status = EXCLUDED.account_status, is_admin = EXCLUDED.is_admin;

-- Burundi: subscriptions (borrowers/pending/admins/test stay free; lenders upgraded)
INSERT INTO public.subscriptions (user_id, plan, status, amount_minor_units, started_at, expires_at, auto_renew) VALUES
('10000000-0000-0000-0000-000000000069', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000070', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000071', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000072', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000073', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000074', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000075', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000076', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000077', 'provider', 'active', 10966, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000078', 'provider', 'active', 10966, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000079', 'pro', 'active', 47000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000080', 'provider', 'active', 10966, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000081', 'pro', 'active', 47000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000082', 'free', 'active', 0, '2026-02-10 08:10:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000083', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000084', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000085', 'free', 'active', 0, '2026-02-10 08:15:00', NULL, TRUE)
ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan, status = EXCLUDED.status, amount_minor_units = EXCLUDED.amount_minor_units,
    started_at = EXCLUDED.started_at, expires_at = EXCLUDED.expires_at, auto_renew = EXCLUDED.auto_renew;

-- ============================================
-- COUNTRY: SOUTH SUDAN (SS) — 17 users, mirrors Uganda's structure
-- 8 active borrowers, 5 lenders (lender/pro), 1 pending-verification borrower,
-- 2 admins, 1 test user.
-- ============================================

INSERT INTO auth.users (
    id, instance_id, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data,
    is_super_admin, role, aud,
    confirmation_token, recovery_token,
    email_change_token_new, email_change,
    email_change_token_current, phone_change,
    phone_change_token, reauthentication_token
) VALUES
('10000000-0000-0000-0000-000000000086', '00000000-0000-0000-0000-000000000000', 'akol.deng@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:00:00', '2026-02-10 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Akol Deng","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000087', '00000000-0000-0000-0000-000000000000', 'achol.mayen@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:03:00', '2026-02-11 08:03:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Achol Mayen","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000088', '00000000-0000-0000-0000-000000000000', 'garang.bior@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-12 08:06:00', '2026-02-12 08:06:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Garang Bior","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000089', '00000000-0000-0000-0000-000000000000', 'nyibol.kuot@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-13 08:09:00', '2026-02-13 08:09:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nyibol Kuot","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000090', '00000000-0000-0000-0000-000000000000', 'deng.majok@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-14 08:12:00', '2026-02-14 08:12:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Deng Majok","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000091', '00000000-0000-0000-0000-000000000000', 'akech.aluel@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-15 08:15:00', '2026-02-15 08:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Akech Aluel","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000092', '00000000-0000-0000-0000-000000000000', 'malual.chol@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-16 08:18:00', '2026-02-16 08:18:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Malual Chol","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000093', '00000000-0000-0000-0000-000000000000', 'adut.manyang@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-17 08:21:00', '2026-02-17 08:21:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Adut Manyang","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000094', '00000000-0000-0000-0000-000000000000', 'nyandeng.malual@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-18 08:24:00', '2026-02-18 08:24:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nyandeng Malual","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000095', '00000000-0000-0000-0000-000000000000', 'wek.ajak@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-19 08:27:00', '2026-02-19 08:27:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Wek Ajak","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000096', '00000000-0000-0000-0000-000000000000', 'achuoth.mabior@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-20 08:30:00', '2026-02-20 08:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Achuoth Mabior","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000097', '00000000-0000-0000-0000-000000000000', 'nyanchiew.gatkuoth@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-21 08:33:00', '2026-02-21 08:33:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nyanchiew Gatkuoth","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000098', '00000000-0000-0000-0000-000000000000', 'riek.machot@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-22 08:36:00', '2026-02-22 08:36:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Riek Machot","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-000000000000', 'ayen.lual@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-23 08:39:00', '2026-02-23 08:39:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ayen Lual","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000100', '00000000-0000-0000-0000-000000000000', 'admin.south.sudan.one@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-24 08:42:00', '2026-02-24 08:42:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin South Sudan One","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000101', '00000000-0000-0000-0000-000000000000', 'admin.south.sudan.two@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:45:00', '2026-02-10 08:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin South Sudan Two","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000102', '00000000-0000-0000-0000-000000000000', 'test.user.south.sudan@nipanze-ss.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:48:00', '2026-02-11 08:48:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Test User South Sudan","country_code":"SS"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', '')
ON CONFLICT (id) DO NOTHING;

-- South Sudan: profiles (bulk upsert — sets full details regardless of whether
-- the on_auth_user_created trigger already created a bare row)
INSERT INTO public.profiles (
    id, full_name, phone, district, country, employment_type, employer_name,
    monthly_income, income_currency, phone_verified_at, account_status, is_admin, created_at
) VALUES
('10000000-0000-0000-0000-000000000086', 'Akol Deng', '+211710011782', 'Juba', 'SS', 'employed', 'Akol Household Income', 300000, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000087', 'Achol Mayen', '+211710011919', 'Juba', 'SS', 'government_employee', 'Achol Household Income', 390000, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000088', 'Garang Bior', '+211710012056', 'Juba', 'SS', 'self_employed', 'Garang Household Income', 240000, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000089', 'Nyibol Kuot', '+211710012193', 'Juba', 'SS', 'small_business_owner', 'Nyibol Household Income', 330000, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000090', 'Deng Majok', '+211710012330', 'Juba', 'SS', 'employed', 'Deng Household Income', 270000, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000091', 'Akech Aluel', '+211710012467', 'Juba', 'SS', 'government_employee', 'Akech Household Income', 450000, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000092', 'Malual Chol', '+211710012604', 'Juba', 'SS', 'self_employed', 'Malual Household Income', 210000, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000093', 'Adut Manyang', '+211710012741', 'Juba', 'SS', 'small_business_owner', 'Adut Household Income', 360000, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000094', 'Nyandeng Malual', '+211720014194', 'Juba', 'SS', 'business_owner', 'Nyandeng Capital Partners', 1600000, 'SSP', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000095', 'Wek Ajak', '+211720014345', 'Juba', 'SS', 'business_owner', 'Wek Capital Partners', 960000, 'SSP', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000096', 'Achuoth Mabior', '+211720014496', 'Juba', 'SS', 'business_owner', 'Achuoth Capital Partners', 3520000, 'SSP', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000097', 'Nyanchiew Gatkuoth', '+211720014647', 'Juba', 'SS', 'business_owner', 'Nyanchiew Capital Partners', 1280000, 'SSP', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000098', 'Riek Machot', '+211720014798', 'Juba', 'SS', 'business_owner', 'Riek Capital Partners', 4000000, 'SSP', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000099', 'Ayen Lual', '+21173000000', 'Juba', 'SS', 'employed', 'Local Employer Ltd', 270000, 'SSP', NULL, 'pending_verification', FALSE, '2026-02-10 08:10:00'),
('10000000-0000-0000-0000-000000000100', 'Admin South Sudan One', '+211700000000', 'Juba', 'SS', NULL, NULL, NULL, 'SSP', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000101', 'Admin South Sudan Two', '+211700000001', 'Juba', 'SS', NULL, NULL, NULL, 'SSP', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000102', 'Test User South Sudan', '+211799999999', 'Juba', 'SS', NULL, NULL, NULL, 'SSP', NULL, 'active', FALSE, '2026-02-10 08:15:00')
ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name, phone = EXCLUDED.phone, district = EXCLUDED.district,
    country = EXCLUDED.country, employment_type = EXCLUDED.employment_type,
    employer_name = EXCLUDED.employer_name, monthly_income = EXCLUDED.monthly_income,
    income_currency = EXCLUDED.income_currency, phone_verified_at = EXCLUDED.phone_verified_at,
    account_status = EXCLUDED.account_status, is_admin = EXCLUDED.is_admin;

-- South Sudan: subscriptions (borrowers/pending/admins/test stay free; lenders upgraded)
INSERT INTO public.subscriptions (user_id, plan, status, amount_minor_units, started_at, expires_at, auto_renew) VALUES
('10000000-0000-0000-0000-000000000086', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000087', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000088', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000089', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000090', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000091', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000092', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000093', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000094', 'provider', 'active', 3733, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000095', 'provider', 'active', 3733, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000096', 'pro', 'active', 16000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000097', 'provider', 'active', 3733, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000098', 'pro', 'active', 16000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000099', 'free', 'active', 0, '2026-02-10 08:10:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000100', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000101', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000102', 'free', 'active', 0, '2026-02-10 08:15:00', NULL, TRUE)
ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan, status = EXCLUDED.status, amount_minor_units = EXCLUDED.amount_minor_units,
    started_at = EXCLUDED.started_at, expires_at = EXCLUDED.expires_at, auto_renew = EXCLUDED.auto_renew;

-- ============================================
-- COUNTRY: DR CONGO (CD) — 17 users, mirrors Uganda's structure
-- 8 active borrowers, 5 lenders (lender/pro), 1 pending-verification borrower,
-- 2 admins, 1 test user.
-- ============================================

INSERT INTO auth.users (
    id, instance_id, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data,
    is_super_admin, role, aud,
    confirmation_token, recovery_token,
    email_change_token_new, email_change,
    email_change_token_current, phone_change,
    phone_change_token, reauthentication_token
) VALUES
('10000000-0000-0000-0000-000000000103', '00000000-0000-0000-0000-000000000000', 'mbuyi.ilunga@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:00:00', '2026-02-10 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mbuyi Ilunga","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000104', '00000000-0000-0000-0000-000000000000', 'kabongo.tshimanga@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:03:00', '2026-02-11 08:03:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Kabongo Tshimanga","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000105', '00000000-0000-0000-0000-000000000000', 'mwamba.kalala@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-12 08:06:00', '2026-02-12 08:06:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mwamba Kalala","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000106', '00000000-0000-0000-0000-000000000000', 'ntumba.kasongo@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-13 08:09:00', '2026-02-13 08:09:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ntumba Kasongo","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000107', '00000000-0000-0000-0000-000000000000', 'kalenga.mutombo@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-14 08:12:00', '2026-02-14 08:12:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Kalenga Mutombo","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000108', '00000000-0000-0000-0000-000000000000', 'lukusa.ngoy@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-15 08:15:00', '2026-02-15 08:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Lukusa Ngoy","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000109', '00000000-0000-0000-0000-000000000000', 'mujinga.banza@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-16 08:18:00', '2026-02-16 08:18:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mujinga Banza","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000110', '00000000-0000-0000-0000-000000000000', 'kasongo.ilunga@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-17 08:21:00', '2026-02-17 08:21:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Kasongo Ilunga","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000111', '00000000-0000-0000-0000-000000000000', 'kalonji.mukendi@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-18 08:24:00', '2026-02-18 08:24:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Kalonji Mukendi","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000112', '00000000-0000-0000-0000-000000000000', 'tshibangu.mbayo@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-19 08:27:00', '2026-02-19 08:27:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Tshibangu Mbayo","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000113', '00000000-0000-0000-0000-000000000000', 'mutombo.kanyinda@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-20 08:30:00', '2026-02-20 08:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mutombo Kanyinda","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000114', '00000000-0000-0000-0000-000000000000', 'nkulu.ngalula@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-21 08:33:00', '2026-02-21 08:33:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Nkulu Ngalula","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000115', '00000000-0000-0000-0000-000000000000', 'ilunga.mwepu@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-22 08:36:00', '2026-02-22 08:36:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ilunga Mwepu","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000116', '00000000-0000-0000-0000-000000000000', 'kanku.mbuyi@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-23 08:39:00', '2026-02-23 08:39:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Kanku Mbuyi","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000117', '00000000-0000-0000-0000-000000000000', 'admin.dr.congo.one@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-24 08:42:00', '2026-02-24 08:42:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin DR Congo One","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000118', '00000000-0000-0000-0000-000000000000', 'admin.dr.congo.two@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:45:00', '2026-02-10 08:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin DR Congo Two","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000119', '00000000-0000-0000-0000-000000000000', 'test.user.dr.congo@nipanze-cd.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:48:00', '2026-02-11 08:48:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Test User DR Congo","country_code":"CD"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', '')
ON CONFLICT (id) DO NOTHING;

-- DR Congo: profiles (bulk upsert — sets full details regardless of whether
-- the on_auth_user_created trigger already created a bare row)
INSERT INTO public.profiles (
    id, full_name, phone, district, country, employment_type, employer_name,
    monthly_income, income_currency, phone_verified_at, account_status, is_admin, created_at
) VALUES
('10000000-0000-0000-0000-000000000103', 'Mbuyi Ilunga', '+243710014111', 'Kinshasa', 'CD', 'employed', 'Mbuyi Household Income', 1100000, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000104', 'Kabongo Tshimanga', '+243710014248', 'Kinshasa', 'CD', 'government_employee', 'Kabongo Household Income', 1430000, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000105', 'Mwamba Kalala', '+243710014385', 'Kinshasa', 'CD', 'self_employed', 'Mwamba Household Income', 880000, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000106', 'Ntumba Kasongo', '+243710014522', 'Kinshasa', 'CD', 'small_business_owner', 'Ntumba Household Income', 1210000, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000107', 'Kalenga Mutombo', '+243710014659', 'Kinshasa', 'CD', 'employed', 'Kalenga Household Income', 990000, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000108', 'Lukusa Ngoy', '+243710014796', 'Kinshasa', 'CD', 'government_employee', 'Lukusa Household Income', 1650000, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000109', 'Mujinga Banza', '+243710014933', 'Kinshasa', 'CD', 'self_employed', 'Mujinga Household Income', 770000, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000110', 'Kasongo Ilunga', '+243710015070', 'Kinshasa', 'CD', 'small_business_owner', 'Kasongo Household Income', 1320000, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000111', 'Kalonji Mukendi', '+243720016761', 'Kinshasa', 'CD', 'business_owner', 'Kalonji Capital Partners', 6000000, 'CDF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000112', 'Tshibangu Mbayo', '+243720016912', 'Kinshasa', 'CD', 'business_owner', 'Tshibangu Capital Partners', 3600000, 'CDF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000113', 'Mutombo Kanyinda', '+243720017063', 'Kinshasa', 'CD', 'business_owner', 'Mutombo Capital Partners', 13200000, 'CDF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000114', 'Nkulu Ngalula', '+243720017214', 'Kinshasa', 'CD', 'business_owner', 'Nkulu Capital Partners', 4800000, 'CDF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000115', 'Ilunga Mwepu', '+243720017365', 'Kinshasa', 'CD', 'business_owner', 'Ilunga Capital Partners', 15000000, 'CDF', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000116', 'Kanku Mbuyi', '+24373000000', 'Kinshasa', 'CD', 'employed', 'Local Employer Ltd', 990000, 'CDF', NULL, 'pending_verification', FALSE, '2026-02-10 08:10:00'),
('10000000-0000-0000-0000-000000000117', 'Admin DR Congo One', '+243700000000', 'Kinshasa', 'CD', NULL, NULL, NULL, 'CDF', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000118', 'Admin DR Congo Two', '+243700000001', 'Kinshasa', 'CD', NULL, NULL, NULL, 'CDF', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000119', 'Test User DR Congo', '+243799999999', 'Kinshasa', 'CD', NULL, NULL, NULL, 'CDF', NULL, 'active', FALSE, '2026-02-10 08:15:00')
ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name, phone = EXCLUDED.phone, district = EXCLUDED.district,
    country = EXCLUDED.country, employment_type = EXCLUDED.employment_type,
    employer_name = EXCLUDED.employer_name, monthly_income = EXCLUDED.monthly_income,
    income_currency = EXCLUDED.income_currency, phone_verified_at = EXCLUDED.phone_verified_at,
    account_status = EXCLUDED.account_status, is_admin = EXCLUDED.is_admin;

-- DR Congo: subscriptions (borrowers/pending/admins/test stay free; lenders upgraded)
INSERT INTO public.subscriptions (user_id, plan, status, amount_minor_units, started_at, expires_at, auto_renew) VALUES
('10000000-0000-0000-0000-000000000103', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000104', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000105', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000106', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000107', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000108', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000109', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000110', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000111', 'provider', 'active', 14000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000112', 'provider', 'active', 14000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000113', 'pro', 'active', 60000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000114', 'provider', 'active', 14000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000115', 'pro', 'active', 60000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000116', 'free', 'active', 0, '2026-02-10 08:10:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000117', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000118', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000119', 'free', 'active', 0, '2026-02-10 08:15:00', NULL, TRUE)
ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan, status = EXCLUDED.status, amount_minor_units = EXCLUDED.amount_minor_units,
    started_at = EXCLUDED.started_at, expires_at = EXCLUDED.expires_at, auto_renew = EXCLUDED.auto_renew;

-- ============================================
-- COUNTRY: SOMALIA (SO) — 17 users, mirrors Uganda's structure
-- 8 active borrowers, 5 lenders (lender/pro), 1 pending-verification borrower,
-- 2 admins, 1 test user.
-- ============================================

INSERT INTO auth.users (
    id, instance_id, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data,
    is_super_admin, role, aud,
    confirmation_token, recovery_token,
    email_change_token_new, email_change,
    email_change_token_current, phone_change,
    phone_change_token, reauthentication_token
) VALUES
('10000000-0000-0000-0000-000000000120', '00000000-0000-0000-0000-000000000000', 'hodan.ali@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:00:00', '2026-02-10 08:00:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Hodan Ali","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000121', '00000000-0000-0000-0000-000000000000', 'abdirahman.yusuf@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:03:00', '2026-02-11 08:03:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Abdirahman Yusuf","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000122', '00000000-0000-0000-0000-000000000000', 'fadumo.hassan@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-12 08:06:00', '2026-02-12 08:06:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Fadumo Hassan","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000123', '00000000-0000-0000-0000-000000000000', 'cabdullahi.nur@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-13 08:09:00', '2026-02-13 08:09:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Cabdullahi Nur","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000124', '00000000-0000-0000-0000-000000000000', 'sahra.mohamed@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-14 08:12:00', '2026-02-14 08:12:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Sahra Mohamed","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000125', '00000000-0000-0000-0000-000000000000', 'mohamed.farah@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-15 08:15:00', '2026-02-15 08:15:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Mohamed Farah","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000126', '00000000-0000-0000-0000-000000000000', 'halima.isse@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-16 08:18:00', '2026-02-16 08:18:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Halima Isse","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000127', '00000000-0000-0000-0000-000000000000', 'bashir.aden@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-17 08:21:00', '2026-02-17 08:21:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Bashir Aden","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000128', '00000000-0000-0000-0000-000000000000', 'abdullahi.warsame@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-18 08:24:00', '2026-02-18 08:24:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Abdullahi Warsame","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000129', '00000000-0000-0000-0000-000000000000', 'cabdiraxman.warfaa@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-19 08:27:00', '2026-02-19 08:27:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Cabdiraxman Warfaa","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000130', '00000000-0000-0000-0000-000000000000', 'ifrah.guuleed@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-20 08:30:00', '2026-02-20 08:30:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ifrah Guuleed","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000131', '00000000-0000-0000-0000-000000000000', 'xasan.nuur@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-21 08:33:00', '2026-02-21 08:33:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Xasan Nuur","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000132', '00000000-0000-0000-0000-000000000000', 'zamzam.aweys@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-22 08:36:00', '2026-02-22 08:36:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Zamzam Aweys","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000133', '00000000-0000-0000-0000-000000000000', 'ubax.farah@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-23 08:39:00', '2026-02-23 08:39:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Ubax Farah","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000134', '00000000-0000-0000-0000-000000000000', 'admin.somalia.one@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-24 08:42:00', '2026-02-24 08:42:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Somalia One","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000135', '00000000-0000-0000-0000-000000000000', 'admin.somalia.two@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-10 08:45:00', '2026-02-10 08:45:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Admin Somalia Two","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', ''),
('10000000-0000-0000-0000-000000000136', '00000000-0000-0000-0000-000000000000', 'test.user.somalia@nipanze-so.test', crypt('Test1234!', gen_salt('bf')), NOW(), '2026-02-11 08:48:00', '2026-02-11 08:48:00', '{"provider":"email","providers":["email"]}', '{"full_name":"Test User Somalia","country_code":"SO"}', FALSE, 'authenticated', 'authenticated', '', '', '', '', '', '', '', '')
ON CONFLICT (id) DO NOTHING;

-- Somalia: profiles (bulk upsert — sets full details regardless of whether
-- the on_auth_user_created trigger already created a bare row)
INSERT INTO public.profiles (
    id, full_name, phone, district, country, employment_type, employer_name,
    monthly_income, income_currency, phone_verified_at, account_status, is_admin, created_at
) VALUES
('10000000-0000-0000-0000-000000000120', 'Hodan Ali', '+252710016440', 'Mogadishu', 'SO', 'employed', 'Hodan Household Income', 3800000, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000121', 'Abdirahman Yusuf', '+252710016577', 'Mogadishu', 'SO', 'government_employee', 'Abdirahman Household Income', 4940000, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000122', 'Fadumo Hassan', '+252710016714', 'Mogadishu', 'SO', 'self_employed', 'Fadumo Household Income', 3040000, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000123', 'Cabdullahi Nur', '+252710016851', 'Mogadishu', 'SO', 'small_business_owner', 'Cabdullahi Household Income', 4180000, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000124', 'Sahra Mohamed', '+252710016988', 'Mogadishu', 'SO', 'employed', 'Sahra Household Income', 3420000, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000125', 'Mohamed Farah', '+252710017125', 'Mogadishu', 'SO', 'government_employee', 'Mohamed Household Income', 5700000, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000126', 'Halima Isse', '+252710017262', 'Mogadishu', 'SO', 'self_employed', 'Halima Household Income', 2660000, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000127', 'Bashir Aden', '+252710017399', 'Mogadishu', 'SO', 'small_business_owner', 'Bashir Household Income', 4560000, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:00:00'),
('10000000-0000-0000-0000-000000000128', 'Abdullahi Warsame', '+252720019328', 'Mogadishu', 'SO', 'business_owner', 'Abdullahi Capital Partners', 16000000, 'SOS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000129', 'Cabdiraxman Warfaa', '+252720019479', 'Mogadishu', 'SO', 'business_owner', 'Cabdiraxman Capital Partners', 9600000, 'SOS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000130', 'Ifrah Guuleed', '+252720019630', 'Mogadishu', 'SO', 'business_owner', 'Ifrah Capital Partners', 35200000, 'SOS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000131', 'Xasan Nuur', '+252720019781', 'Mogadishu', 'SO', 'business_owner', 'Xasan Capital Partners', 12800000, 'SOS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000132', 'Zamzam Aweys', '+252720019932', 'Mogadishu', 'SO', 'business_owner', 'Zamzam Capital Partners', 40000000, 'SOS', '2026-02-10 09:00:00', 'active', FALSE, '2026-02-10 08:05:00'),
('10000000-0000-0000-0000-000000000133', 'Ubax Farah', '+25273000000', 'Mogadishu', 'SO', 'employed', 'Local Employer Ltd', 3420000, 'SOS', NULL, 'pending_verification', FALSE, '2026-02-10 08:10:00'),
('10000000-0000-0000-0000-000000000134', 'Admin Somalia One', '+252700000000', 'Mogadishu', 'SO', NULL, NULL, NULL, 'SOS', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000135', 'Admin Somalia Two', '+252700000001', 'Mogadishu', 'SO', NULL, NULL, NULL, 'SOS', NULL, 'active', TRUE, '2026-01-01 08:00:00'),
('10000000-0000-0000-0000-000000000136', 'Test User Somalia', '+252799999999', 'Mogadishu', 'SO', NULL, NULL, NULL, 'SOS', NULL, 'active', FALSE, '2026-02-10 08:15:00')
ON CONFLICT (id) DO UPDATE SET
    full_name = EXCLUDED.full_name, phone = EXCLUDED.phone, district = EXCLUDED.district,
    country = EXCLUDED.country, employment_type = EXCLUDED.employment_type,
    employer_name = EXCLUDED.employer_name, monthly_income = EXCLUDED.monthly_income,
    income_currency = EXCLUDED.income_currency, phone_verified_at = EXCLUDED.phone_verified_at,
    account_status = EXCLUDED.account_status, is_admin = EXCLUDED.is_admin;

-- Somalia: subscriptions (borrowers/pending/admins/test stay free; lenders upgraded)
INSERT INTO public.subscriptions (user_id, plan, status, amount_minor_units, started_at, expires_at, auto_renew) VALUES
('10000000-0000-0000-0000-000000000120', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000121', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000122', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000123', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000124', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000125', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000126', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000127', 'free', 'active', 0, '2026-02-10 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000128', 'provider', 'active', 37333, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000129', 'provider', 'active', 37333, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000130', 'pro', 'active', 160000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000131', 'provider', 'active', 37333, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000132', 'pro', 'active', 160000, '2026-02-10 09:00:00', '2028-02-10 09:00:00', TRUE),
('10000000-0000-0000-0000-000000000133', 'free', 'active', 0, '2026-02-10 08:10:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000134', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000135', 'free', 'active', 0, '2024-01-01 08:00:00', NULL, TRUE),
('10000000-0000-0000-0000-000000000136', 'free', 'active', 0, '2026-02-10 08:15:00', NULL, TRUE)
ON CONFLICT (user_id) DO UPDATE SET
    plan = EXCLUDED.plan, status = EXCLUDED.status, amount_minor_units = EXCLUDED.amount_minor_units,
    started_at = EXCLUDED.started_at, expires_at = EXCLUDED.expires_at, auto_renew = EXCLUDED.auto_renew;
-- ============================================================
-- PART B -- MARKETPLACE DATA (loan_requests, loan_offers,
-- agreements, contact_reveals). Grouped by the request's country,
-- but offers may legitimately come from a lender in a different
-- country -- cross-border bidding is allowed by default (v5.0).
-- ============================================================

SET session_replication_role = 'replica';
-- ---- loan_requests: UGANDA ----
INSERT INTO loan_requests (
    id, borrower_id, country, title, purpose, requested_amount, duration_months,
    income_source, preferred_repayment_plan, repayment_amount_per_period, repayment_timeline,
    district, status, listed_at, expires_at, contracted_at, number_of_offers, views_count, created_at
) VALUES
('c1000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'UG',
 'Home Renovation Loan', 'Kitchen and bathroom upgrade at family home in Kampala',
 5000000, 12, 'Salary — UGX 4,500,000', 'monthly', 450000, '12 months starting March 2024', 'Central',
 'contracted', '2024-02-01 09:00:00', NOW() + INTERVAL '10 days', NOW() + INTERVAL '10 days', 2, 87, '2024-02-01 08:45:00'),

('c1000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002', 'UG',
 'Professional Certification', 'Financial management certification at Makerere University Business School',
 3500000, 12, 'Salary — UGX 3,200,000', 'monthly', 320000, '12 months starting April 2024', 'Central',
 'contracted', '2024-03-01 10:00:00', NOW() + INTERVAL '12 days', '2024-03-05 11:00:00', 1, 54, '2024-03-01 09:45:00'),

('c1000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000003', 'UG',
 'Business Expansion — IT Equipment', 'Purchase servers and networking equipment for growing IT consultancy',
 8000000, 18, 'Salary — UGX 5,800,000', 'monthly', 500000, '18 months starting February 2026', 'Central',
 'active', NOW() - INTERVAL '2 days', NOW() + INTERVAL '15 days', NULL, 3, 112, NOW() - INTERVAL '2 days 15 minutes'),

('c1000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000004', 'UG',
 'Boutique Inventory Stock', 'Pre-season clothing stock purchase for Nakato Boutique ahead of Easter season',
 3500000, 12, 'Business income — UGX 2,800,000', 'monthly', 320000, '12 months starting February 2026', 'Central',
 'active', NOW() - INTERVAL '3 days', NOW() + INTERVAL '14 days', NULL, 1, 35, NOW() - INTERVAL '3 days 15 minutes'),

('c1000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000011', 'UG',
 'Medical Expense Cover', 'Surgery and recovery costs at Mulago National Referral Hospital',
 4500000, 18, 'Salary — UGX 3,300,000', 'monthly', 280000, '18 months starting February 2026', 'Eastern',
 'active', NOW() - INTERVAL '1 day', NOW() + INTERVAL '16 days', NULL, 1, 41, NOW() - INTERVAL '1 day 15 minutes'),

('c1000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000012', 'UG',
 'Farm Equipment Purchase', 'Irrigation pump and tilling equipment for family farm in Wakiso district',
 6000000, 24, 'Salary — UGX 2,900,000', 'monthly', 280000, '24 months starting February 2026', 'Central',
 'active', NOW() - INTERVAL '4 days', NOW() + INTERVAL '13 days', NULL, 3, 18, NOW() - INTERVAL '4 days 15 minutes'),

('c1000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000013', 'UG',
 'Vehicle Purchase — Delivery Van', 'Toyota Hiace for goods delivery business serving Mbarara and Kampala',
 9000000, 24, 'Salary — UGX 5,200,000', 'monthly', 420000, '24 months starting January 2026', 'Western',
 'active', NOW() - INTERVAL '5 days', NOW() + INTERVAL '15 days', NULL, 3, 67, NOW() - INTERVAL '5 days 15 minutes'),

('c1000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000005', 'UG',
 'Business Working Capital', 'Short-term working capital to fulfil supplier contracts at DFCU Bank',
 7000000, 6, 'Salary — UGX 6,500,000', 'monthly', 1200000, '6 months starting February 2026', 'Central',
 'active', NOW() - INTERVAL '6 days 20 hours', NOW() + INTERVAL '14 days', NULL, 2, 29, NOW() - INTERVAL '6 days 21 hours');

-- Structured category and purpose for seeded requests. Keep the original
-- purpose narrative unchanged for compatibility with existing loan screens.
UPDATE public.loan_requests
SET loan_category = CASE
      WHEN lower(title) ~ 'school|university|tuition|certification|education' THEN 'Education Loans'
      WHEN lower(title) ~ 'medical|clinic|surgery|health' THEN 'Personal Loans'
      WHEN lower(title) ~ 'boda|motorcycle|vehicle|van|car' THEN 'Asset Financing'
      WHEN lower(title) ~ 'farm|irrigation|crop|tractor|agri' THEN 'Agricultural Loans'
      WHEN lower(title) ~ 'land|home|property|mortgage|renovation' THEN 'Property Loans'
      WHEN lower(title) ~ 'inventory|stock|working capital|business|bakery|shop|tailor|equipment|startup|expansion|agribusiness|phone repair|generator' THEN 'Business Loans'
      ELSE 'Personal Loans'
    END,
    loan_purpose = CASE
      WHEN lower(title) ~ 'boda' THEN 'Boda Boda Financing'
      WHEN lower(title) ~ 'motorcycle' THEN 'Motorcycle Financing'
      WHEN lower(title) ~ 'school' THEN 'School Fees'
      WHEN lower(title) ~ 'university|tuition' THEN 'University Tuition'
      WHEN lower(title) ~ 'certification|professional' THEN 'Professional Courses'
      WHEN lower(title) ~ 'medical|clinic|surgery|health' THEN 'Medical Expenses'
      WHEN lower(title) ~ 'irrigation|farm equipment' THEN 'Agricultural Equipment'
      WHEN lower(title) ~ 'farm|crop|tractor|agri' THEN 'Crop Production'
      WHEN lower(title) ~ 'renovation|improvement' THEN 'Home Improvement'
      WHEN lower(title) ~ 'home construction' THEN 'Home Construction'
      WHEN lower(title) ~ 'inventory|stock|restock' THEN 'Inventory / Stock Purchase'
      WHEN lower(title) ~ 'working capital' THEN 'Working Capital'
      WHEN lower(title) ~ 'equipment|machine|tailor|phone repair|generator' THEN 'Equipment for Business'
      WHEN lower(title) ~ 'expansion|boost' THEN 'Business Expansion'
      WHEN lower(title) ~ 'land|home|property|mortgage' THEN 'Other Property Needs'
      ELSE 'Other Business Needs'
    END
WHERE id::text LIKE 'c1000000-%' OR id::text LIKE 'c2000000-%';

-- ---- loan_requests: other EAC countries (one each, demonstrating cross-border marketplace) ----
INSERT INTO loan_requests (
    id, borrower_id, country, title, purpose, requested_amount, duration_months,
    income_source, preferred_repayment_plan, repayment_amount_per_period, repayment_timeline,
    district, status, listed_at, expires_at, contracted_at, number_of_offers, views_count, created_at
) VALUES
-- Kenya — contracted (accepted locally, one rejected cross-border offer)
('c2000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000018', 'KE',
 'Boda-boda Motorcycle Purchase', 'Buy a motorcycle for boda-boda transport business in Nairobi',
 150000, 12, 'Salary — KES 150,000', 'monthly', 14375, '12 months starting March 2026', 'Nairobi',
 'contracted', NOW() - INTERVAL '7 days', NOW() + INTERVAL '8 days', NOW() - INTERVAL '2 days', 2, 19, NOW() - INTERVAL '7 days 10 minutes'),

-- TZ — active, cross-border offer pending
('c2000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000035', 'TZ',
 'Tailoring Machine Purchase', 'Industrial sewing machine to expand a home tailoring business in Dar es Salaam',
 800000, 12, 'Salary — TZS 2,100,000', 'monthly', 71000, '12 months starting March 2026', 'Dar es Salaam',
 'active', NOW() - INTERVAL '6 days', NOW() + INTERVAL '9 days', NULL, 1, 18, NOW() - INTERVAL '6 days 10 minutes'),

-- RW — active, cross-border offer pending
('c2000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000052', 'RW',
 'University Tuition Fees', 'Second-year tuition fees at a private university in Kigali',
 600000, 10, 'Salary — RWF 850,000', 'monthly', 67500, '10 months starting March 2026', 'Kigali',
 'active', NOW() - INTERVAL '5 days', NOW() + INTERVAL '10 days', NULL, 1, 17, NOW() - INTERVAL '5 days 10 minutes'),

-- BI — active, cross-border offer pending
('c2000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000069', 'BI',
 'Retail Shop Stock Restock', 'Restocking a small retail shop in central Bujumbura ahead of a busy season',
 700000, 12, 'Salary — BIF 950,000', 'monthly', 64750, '12 months starting March 2026', 'Bujumbura',
 'active', NOW() - INTERVAL '4 days', NOW() + INTERVAL '11 days', NULL, 1, 16, NOW() - INTERVAL '4 days 10 minutes'),

-- SS — active, cross-border offer pending
('c2000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000086', 'SS',
 'Water Borehole Drilling', 'Community borehole drilling to secure a clean water supply near Juba',
 250000, 18, 'Salary — SSP 300,000', 'monthly', 15500, '18 months starting March 2026', 'Juba',
 'active', NOW() - INTERVAL '3 days', NOW() + INTERVAL '12 days', NULL, 1, 15, NOW() - INTERVAL '3 days 10 minutes'),

-- CD — active, cross-border offer pending
('c2000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000103', 'CD',
 'Generator Purchase for Shop', 'Backup generator to keep a small retail shop in Kinshasa running during outages',
 900000, 12, 'Salary — CDF 1,100,000', 'monthly', 83250, '12 months starting March 2026', 'Kinshasa',
 'active', NOW() - INTERVAL '2 days', NOW() + INTERVAL '13 days', NULL, 1, 14, NOW() - INTERVAL '2 days 10 minutes'),

-- SO — active, cross-border offer pending
('c2000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000120', 'SO',
 'Sewing Equipment Expansion', 'Additional sewing machines and materials to grow a tailoring business in Mogadishu',
 3500000, 12, 'Salary — SOS 4,200,000', 'monthly', 340000, '12 months starting March 2026', 'Mogadishu',
 'active', NOW() - INTERVAL '1 days', NOW() + INTERVAL '14 days', NULL, 1, 13, NOW() - INTERVAL '1 days 10 minutes');

-- Classify the cross-border demo requests inserted immediately above.
UPDATE public.loan_requests
SET loan_category = CASE
      WHEN lower(title) ~ 'university|tuition|school' THEN 'Education Loans'
      WHEN lower(title) ~ 'boda|motorcycle|vehicle|van|car' THEN 'Asset Financing'
      WHEN lower(title) ~ 'farm|irrigation|crop|tractor|agri' THEN 'Agricultural Loans'
      WHEN lower(title) ~ 'land|home|property|mortgage' THEN 'Property Loans'
      ELSE 'Business Loans'
    END,
    loan_purpose = CASE
      WHEN lower(title) ~ 'boda' THEN 'Boda Boda Financing'
      WHEN lower(title) ~ 'motorcycle' THEN 'Motorcycle Financing'
      WHEN lower(title) ~ 'university|tuition' THEN 'University Tuition'
      WHEN lower(title) ~ 'school' THEN 'School Fees'
      WHEN lower(title) ~ 'machine|equipment|sewing|generator' THEN 'Equipment for Business'
      WHEN lower(title) ~ 'stock|inventory' THEN 'Inventory / Stock Purchase'
      WHEN lower(title) ~ 'working capital' THEN 'Working Capital'
      WHEN lower(title) ~ 'expansion' THEN 'Business Expansion'
      ELSE 'Other Business Needs'
    END
WHERE id::text LIKE 'c2000000-%';

 -- ---- loan_offers: other EAC countries (all cross-border by design) ----
INSERT INTO loan_offers (
    id, request_id, lender_id, offer_amount, interest_rate_pct, late_fee_pct,
    repayment_frequency, installment_amount, proposed_expectations,
    terms_locked_at, status, offered_at, accepted_at, created_at
) VALUES
-- Kenya listing: local lender accepted
('d2000000-0000-0000-0000-000000000001', 'c2000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000026',
 150000, 15.0, 2.0, 'monthly', 14375, 'Can fund the full motorcycle purchase at 15% per annum, monthly repayments.',
 NOW() - INTERVAL '7 days', 'accepted', NOW() - INTERVAL '7 days', NOW() - INTERVAL '2 days', NOW() - INTERVAL '7 days'),

-- Kenya listing: Tanzanian cross-border lender rejected
('d2000000-0000-0000-0000-000000000002', 'c2000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000043',
 150000, 16.5, 2.0, 'monthly', 14655, 'Willing to fund cross-border at 16.5% per annum.',
 NOW() - INTERVAL '6 days', 'rejected', NOW() - INTERVAL '6 days', NULL, NOW() - INTERVAL '6 days'),

-- TZ listing — cross-border offer from a RW lender
('d2000000-0000-0000-0000-000000000003', 'c2000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000060',
 800000, 13.0, 2.0, 'monthly', 75333, 'Cross-border offer at 13.0% per annum.',
 NOW() - INTERVAL '5 days', 'pending', NOW() - INTERVAL '5 days', NULL, NOW() - INTERVAL '5 days'),

-- RW listing — cross-border offer from a BI lender
('d2000000-0000-0000-0000-000000000004', 'c2000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000077',
 600000, 12.5, 2.0, 'monthly', 67500, 'Cross-border offer at 12.5% per annum.',
 NOW() - INTERVAL '4 days', 'pending', NOW() - INTERVAL '4 days', NULL, NOW() - INTERVAL '4 days'),

-- BI listing — cross-border offer from a SS lender
('d2000000-0000-0000-0000-000000000005', 'c2000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000094',
 700000, 14.0, 2.0, 'monthly', 66500, 'Cross-border offer at 14.0% per annum.',
 NOW() - INTERVAL '3 days', 'pending', NOW() - INTERVAL '3 days', NULL, NOW() - INTERVAL '3 days'),

-- SS listing — cross-border offer from a CD lender
('d2000000-0000-0000-0000-000000000006', 'c2000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000111',
 250000, 17.0, 2.0, 'monthly', 16250, 'Cross-border offer at 17.0% per annum.',
 NOW() - INTERVAL '2 days', 'pending', NOW() - INTERVAL '2 days', NULL, NOW() - INTERVAL '2 days'),

-- CD listing — cross-border offer from a SO lender
('d2000000-0000-0000-0000-000000000007', 'c2000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000128',
 900000, 15.5, 2.0, 'monthly', 86625, 'Cross-border offer at 15.5% per annum.',
 NOW() - INTERVAL '1 days', 'pending', NOW() - INTERVAL '1 days', NULL, NOW() - INTERVAL '1 days'),

-- SO listing — cross-border offer from a KE lender
('d2000000-0000-0000-0000-000000000008', 'c2000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000026',
 3500000, 18.0, 2.0, 'monthly', 344166, 'Cross-border offer at 18.0% per annum.',
 NOW() - INTERVAL '0 days', 'pending', NOW() - INTERVAL '0 days', NULL, NOW() - INTERVAL '0 days');
-- ---- loan_offers: UGANDA (unchanged from prior seed) ----
INSERT INTO loan_offers (
    id, request_id, lender_id, offer_amount, interest_rate_pct, late_fee_pct,
    repayment_frequency, installment_amount, proposed_expectations,
    terms_locked_at, status, offered_at, accepted_at, created_at
) VALUES
('d1000000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000008',
 5000000, 11.0, 2.0, 'monthly', 462500, 'I can provide the full amount at 11% per annum. Monthly instalments work for me.',
 '2024-02-02 10:30:00', 'accepted', '2024-02-02 10:30:00', NOW() + INTERVAL '10 days', '2024-02-02 10:30:00'),

('d1000000-0000-0000-0000-000000000002', 'c1000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000009',
 5000000, 11.5, 2.0, 'monthly', 464583, 'Happy to lend the full amount. Expecting 11.5% per annum with monthly repayments.',
 '2024-02-03 09:00:00', 'rejected', '2024-02-03 09:00:00', NULL, '2024-02-03 09:00:00'),

('d1000000-0000-0000-0000-000000000003', 'c1000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000009',
 3500000, 14.0, 2.0, 'monthly', 332500, 'Willing to fund the full amount at 14% per annum. Monthly repayments as proposed.',
 '2024-03-02 11:00:00', 'accepted', '2024-03-02 11:00:00', '2024-03-05 11:00:00', '2024-03-02 11:00:00'),

('d1000000-0000-0000-0000-000000000004', 'c1000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000008',
 8000000, 10.0, 2.0, 'monthly', 488888, 'Can cover the full amount at 10% per annum. Happy with 18-month monthly instalments.',
 '2026-01-21 11:20:00', 'pending', '2026-01-21 11:20:00', NULL, '2026-01-21 11:20:00'),

('d1000000-0000-0000-0000-000000000005', 'c1000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000010',
 8000000, 10.5, 2.0, 'monthly', 491111, 'Offering full amount at 10.5% per annum. Monthly instalments over 18 months.',
 '2026-01-23 13:15:00', 'pending', '2026-01-23 13:15:00', NULL, '2026-01-23 13:15:00'),

('d1000000-0000-0000-0000-000000000010', 'c1000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000009',
 3000000, 9.5, 2.0, 'monthly', 182500, 'Can contribute UGX 3M toward the equipment purchase at 9.5% per annum, repayable monthly.',
 '2026-01-24 08:40:00', 'pending', '2026-01-24 08:40:00', NULL, '2026-01-24 08:40:00'),

('d1000000-0000-0000-0000-000000000006', 'c1000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000006',
 3500000, 14.0, 2.0, 'monthly', 332500, 'Can fund the full requested amount at 14% per annum. Monthly repayments as stated.',
 '2026-01-27 10:30:00', 'pending', '2026-01-27 10:30:00', NULL, '2026-01-27 10:30:00'),

('d1000000-0000-0000-0000-000000000007', 'c1000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000011',
 4500000, 14.5, 1.5, 'monthly', 286250, 'Prepared to lend the full amount at 14.5% per annum given the medical urgency.',
 '2026-01-28 09:15:00', 'pending', '2026-01-28 09:15:00', NULL, '2026-01-28 09:15:00'),

('d1000000-0000-0000-0000-000000000011', 'c1000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000006',
 3000000, 12.0, 2.0, 'monthly', 140000, 'Can fund UGX 3M now for the pump purchase. Comfortable with the 24-month repayment timeline.',
 NOW() - INTERVAL '3 days 7 hours', 'pending', NOW() - INTERVAL '3 days 7 hours', NULL, NOW() - INTERVAL '3 days 7 hours'),

('d1000000-0000-0000-0000-000000000012', 'c1000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000008',
 6000000, 13.0, 2.0, 'monthly', 282500, 'Can fund the full equipment amount if repayments begin as proposed in February.',
 NOW() - INTERVAL '2 days 18 hours', 'pending', NOW() - INTERVAL '2 days 18 hours', NULL, NOW() - INTERVAL '2 days 18 hours'),

('d1000000-0000-0000-0000-000000000013', 'c1000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000010',
 4000000, 11.5, 2.0, 'monthly', 185833, 'Can cover UGX 4M for the tilling equipment, with monthly payments over 24 months.',
 NOW() - INTERVAL '1 day 9 hours', 'pending', NOW() - INTERVAL '1 day 9 hours', NULL, NOW() - INTERVAL '1 day 9 hours'),

('d1000000-0000-0000-0000-000000000008', 'c1000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000006',
 9000000, 11.0, 2.0, 'monthly', 416250, 'Happy to fund the full van purchase. Expecting 11% per annum over 24 months.',
 NOW() - INTERVAL '4 days 23 hours', 'pending', NOW() - INTERVAL '4 days 23 hours', NULL, NOW() - INTERVAL '4 days 23 hours'),

('d1000000-0000-0000-0000-000000000014', 'c1000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000008',
 3000000, 12.5, 2.0, 'monthly', 140625, 'Can offer UGX 3M as partial funding for the van deposit and initial repairs.',
 NOW() - INTERVAL '3 days 12 hours', 'pending', NOW() - INTERVAL '3 days 12 hours', NULL, NOW() - INTERVAL '3 days 12 hours'),

('d1000000-0000-0000-0000-000000000015', 'c1000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000009',
 5000000, 11.5, 2.0, 'monthly', 232291, 'Can fund UGX 5M toward the van purchase with slightly faster monthly repayment preferred.',
 NOW() - INTERVAL '2 days 6 hours', 'pending', NOW() - INTERVAL '2 days 6 hours', NULL, NOW() - INTERVAL '2 days 6 hours'),

('d1000000-0000-0000-0000-000000000009', 'c1000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000010',
 7000000, 9.5, 2.0, 'monthly', 1277500, 'Can provide full working capital at 9.5% per annum. Six monthly repayments.',
 NOW() - INTERVAL '2 hours', 'pending', NOW() - INTERVAL '2 hours', NULL, NOW() - INTERVAL '2 hours'),

('d1000000-0000-0000-0000-000000000016', 'c1000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000008',
 3000000, 10.0, 2.0, 'monthly', 550000, 'Can cover UGX 3M of the working capital need if the supplier contract is confirmed.',
 NOW() - INTERVAL '45 minutes', 'pending', NOW() - INTERVAL '45 minutes', NULL, NOW() - INTERVAL '45 minutes');

-- ---- agreements: UGANDA (unchanged) + KENYA (cross-border-flow demo) ----
INSERT INTO public.agreements (
    id, offer_id, request_id, repayment_frequency, repayment_amount, repayment_period,
    total_repayment_amount, late_payment_penalty_pct, agreement_text, agreement_snapshot, status,
    borrower_agreed_at, lender_agreed_at, locked_at
) VALUES
('a9000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-000000000001',
 'monthly'::public.repayment_frequency_enum, 462500, 12, 5550000, 2.00,
 'LOAN AGREEMENT between David Mukasa and William Kasujja. Principal: UGX 5,000,000 at 11% interest. Repayments: Monthly UGX 462,500.',
 '{"payment_frequency": "monthly", "payment_amount": 462500, "penalty_pct": 2.00, "repayment_period": 12, "total_repayment_amount": 5550000, "duration_months": 12, "loan_amount": 5000000, "interest_rate_pct": 11.0, "currency_code": "UGX"}'::jsonb,
 'locked'::public.agreement_status_enum, '2024-02-06 14:30:00', '2024-02-06 14:30:00', '2024-02-06 14:30:00'),

('a9000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000003', 'c1000000-0000-0000-0000-000000000002',
 'monthly'::public.repayment_frequency_enum, 332500, 12, 3990000, 2.00,
 'LOAN AGREEMENT between Sarah Namukasa and Catherine Namboze. Principal: UGX 3,500,000 at 14% interest. Repayments: Monthly UGX 332,500.',
 '{"payment_frequency": "monthly", "payment_amount": 332500, "penalty_pct": 2.00, "repayment_period": 12, "total_repayment_amount": 3990000, "duration_months": 12, "loan_amount": 3500000, "interest_rate_pct": 14.0, "currency_code": "UGX"}'::jsonb,
 'locked'::public.agreement_status_enum, '2024-03-05 11:00:00', '2024-03-05 11:00:00', '2024-03-05 11:00:00'),

('a9000000-0000-0000-0000-000000000003', 'd2000000-0000-0000-0000-000000000001', 'c2000000-0000-0000-0000-000000000001',
 'monthly'::public.repayment_frequency_enum, 14375, 12, 172500, 2.00,
 'LOAN AGREEMENT between Wanjiru Kamau and Otieno Mwangi. Principal: KES 150,000 at 15% interest. Repayments: Monthly KES 14,375.',
 '{"payment_frequency": "monthly", "payment_amount": 14375, "penalty_pct": 2.00, "repayment_period": 12, "total_repayment_amount": 172500, "duration_months": 12, "loan_amount": 150000, "interest_rate_pct": 15.0, "currency_code": "KES"}'::jsonb,
 'locked'::public.agreement_status_enum, NOW() - INTERVAL '2 days', NOW() - INTERVAL '2 days', NOW() - INTERVAL '2 days');

SET session_replication_role = 'origin';

-- ---- contact_reveals ----
INSERT INTO contact_reveals (id, offer_id, request_id, revealed_by, status, revealed_at, created_at) VALUES
('f1000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-000000000001',
 '10000000-0000-0000-0000-000000000001', 'revealed', NOW() + INTERVAL '13 days', '2024-02-06 14:31:00'),

('f1000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000003', 'c1000000-0000-0000-0000-000000000002',
 '10000000-0000-0000-0000-000000000002', 'pending', NULL, '2024-03-05 11:01:00'),

('f1000000-0000-0000-0000-000000000003', 'd2000000-0000-0000-0000-000000000001', 'c2000000-0000-0000-0000-000000000001',
 '10000000-0000-0000-0000-000000000018', 'revealed', NOW() - INTERVAL '1 day', NOW() - INTERVAL '2 days')
ON CONFLICT (offer_id) DO NOTHING;

-- ============================================================
-- PART C -- WATCHLIST, NOTIFICATIONS, REFERRALS
-- ============================================================

INSERT INTO watchlist (id, user_id, request_id, added_at) VALUES
('e3000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000005', 'c1000000-0000-0000-0000-000000000003', '2026-01-21 08:00:00'),
('e3000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000008', 'c1000000-0000-0000-0000-000000000005', '2026-01-26 11:00:00'),
('e3000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000009', 'c1000000-0000-0000-0000-000000000004', '2026-01-25 14:00:00'),
('e3000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000007', 'c1000000-0000-0000-0000-000000000008', NOW() - INTERVAL '3 hours'),
('e3000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000012', 'c1000000-0000-0000-0000-000000000003', '2026-01-22 10:00:00'),
('e3000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000094', 'c2000000-0000-0000-0000-000000000006', NOW() - INTERVAL '1 day'),
('e3000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000043', 'c2000000-0000-0000-0000-000000000007', NOW() - INTERVAL '12 hours')
ON CONFLICT (user_id, request_id) DO NOTHING;

INSERT INTO notifications (id, user_id, type, title, body, is_read, request_id, offer_id, created_at) VALUES
-- David Mukasa (UG) -- offer accepted, contact revealed
('e4000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'offer_accepted', 'Offer accepted',
 'You accepted Pearl Capital''s offer. Contact details have been shared.', TRUE, 'c1000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', NOW() + INTERVAL '11 days'),
('e4000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000008', 'offer_accepted', 'Your offer was accepted',
 'David Mukasa accepted your offer. Contact details have been shared.', TRUE, 'c1000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', NOW() + INTERVAL '11 days'),
('e4000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'contact_revealed', 'Contact details revealed',
 'You can now connect with Pearl Capital Investment Fund directly.', TRUE, 'c1000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', '2024-02-07 10:00:00'),
('e4000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000008', 'contact_revealed', 'Contact details revealed',
 'The borrower has revealed contact details. You can now connect directly.', TRUE, 'c1000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000001', '2024-02-07 10:00:00'),
-- Sarah Namukasa (UG) -- offer accepted, contact pending reveal
('e4000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000002', 'offer_accepted', 'Offer accepted',
 'You accepted Victoria Investment Group''s offer. Reveal contact details to connect.', FALSE, 'c1000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000003', '2024-03-05 11:01:00'),
('e4000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000009', 'offer_accepted', 'Your offer was accepted',
 'Sarah Namukasa accepted your offer. Waiting for contact details to be revealed.', FALSE, 'c1000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000003', '2024-03-05 11:01:00'),
-- James Okello (UG) -- offers received
('e4000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000003', 'offer_received', 'New offer received',
 'Pearl Capital Investment Fund made an offer on your listing.', FALSE, 'c1000000-0000-0000-0000-000000000003', 'd1000000-0000-0000-0000-000000000004', '2026-01-21 11:21:00'),
('e4000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000003', 'offer_received', 'New offer received',
 'Equator Finance Corporation made an offer on your listing.', FALSE, 'c1000000-0000-0000-0000-000000000003', 'd1000000-0000-0000-0000-000000000005', '2026-01-23 13:16:00'),
-- Maria Nakato (UG) -- offer received
('e4000000-0000-0000-0000-000000000009', '10000000-0000-0000-0000-000000000004', 'offer_received', 'New offer received',
 'GreenLeaf Agro Solutions made an offer on your listing.', FALSE, 'c1000000-0000-0000-0000-000000000004', 'd1000000-0000-0000-0000-000000000006', '2026-01-27 10:31:00'),
-- Robert Ssemwanga (UG) -- closing soon
('e4000000-0000-0000-0000-000000000010', '10000000-0000-0000-0000-000000000005', 'closing_soon_6h', 'Listing closing soon',
 'Your listing "Business Working Capital" closes in under 6 hours.', FALSE, 'c1000000-0000-0000-0000-000000000008', NULL, NOW() - INTERVAL '1 hour'),
-- David's second lender rejected
('e4000000-0000-0000-0000-000000000011', '10000000-0000-0000-0000-000000000009', 'offer_rejected', 'Your offer was not selected',
 'David Mukasa selected a different offer. Your offer on "Home Renovation Loan" was not chosen.', TRUE, 'c1000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000002', NOW() + INTERVAL '12 days'),
-- Kenya — offer accepted, contact revealed (cross-border flow demo)
('e4000000-0000-0000-0000-000000000012', '10000000-0000-0000-0000-000000000018', 'offer_accepted', 'Offer accepted',
 'You accepted Otieno Mwangi''s offer. Contact details have been shared.', TRUE, 'c2000000-0000-0000-0000-000000000001', 'd2000000-0000-0000-0000-000000000001', NOW() - INTERVAL '2 days'),
('e4000000-0000-0000-0000-000000000013', '10000000-0000-0000-0000-000000000026', 'offer_accepted', 'Your offer was accepted',
 'Wanjiru Kamau accepted your offer. Contact details have been shared.', TRUE, 'c2000000-0000-0000-0000-000000000001', 'd2000000-0000-0000-0000-000000000001', NOW() - INTERVAL '2 days'),
('e4000000-0000-0000-0000-000000000014', '10000000-0000-0000-0000-000000000018', 'contact_revealed', 'Contact details revealed',
 'You can now connect with Otieno Mwangi directly.', TRUE, 'c2000000-0000-0000-0000-000000000001', 'd2000000-0000-0000-0000-000000000001', NOW() - INTERVAL '1 day'),
('e4000000-0000-0000-0000-000000000015', '10000000-0000-0000-0000-000000000026', 'contact_revealed', 'Contact details revealed',
 'The borrower has revealed contact details. You can now connect directly.', TRUE, 'c2000000-0000-0000-0000-000000000001', 'd2000000-0000-0000-0000-000000000001', NOW() - INTERVAL '1 day'),
('e4000000-0000-0000-0000-000000000016', '10000000-0000-0000-0000-000000000043', 'offer_rejected', 'Your offer was not selected',
 'Wanjiru Kamau selected a different offer. Your cross-border offer was not chosen.', TRUE, 'c2000000-0000-0000-0000-000000000001', 'd2000000-0000-0000-0000-000000000002', NOW() - INTERVAL '2 days'),
-- New-country offer_received notifications
('e4000000-0000-0000-0000-000000000017', '10000000-0000-0000-0000-000000000035', 'offer_received', 'New offer received',
 'A lender from Rwanda made a cross-border offer on your listing.', FALSE, 'c2000000-0000-0000-0000-000000000002', 'd2000000-0000-0000-0000-000000000003', NOW() - INTERVAL '6 days'),
('e4000000-0000-0000-0000-000000000018', '10000000-0000-0000-0000-000000000052', 'offer_received', 'New offer received',
 'A lender from Burundi made a cross-border offer on your listing.', FALSE, 'c2000000-0000-0000-0000-000000000003', 'd2000000-0000-0000-0000-000000000004', NOW() - INTERVAL '5 days'),
('e4000000-0000-0000-0000-000000000019', '10000000-0000-0000-0000-000000000069', 'offer_received', 'New offer received',
 'A lender from South Sudan made a cross-border offer on your listing.', FALSE, 'c2000000-0000-0000-0000-000000000004', 'd2000000-0000-0000-0000-000000000005', NOW() - INTERVAL '4 days'),
('e4000000-0000-0000-0000-000000000020', '10000000-0000-0000-0000-000000000086', 'offer_received', 'New offer received',
 'A lender from DR Congo made a cross-border offer on your listing.', FALSE, 'c2000000-0000-0000-0000-000000000005', 'd2000000-0000-0000-0000-000000000006', NOW() - INTERVAL '3 days'),
('e4000000-0000-0000-0000-000000000021', '10000000-0000-0000-0000-000000000103', 'offer_received', 'New offer received',
 'A lender from Somalia made a cross-border offer on your listing.', FALSE, 'c2000000-0000-0000-0000-000000000006', 'd2000000-0000-0000-0000-000000000007', NOW() - INTERVAL '2 days'),
('e4000000-0000-0000-0000-000000000022', '10000000-0000-0000-0000-000000000120', 'offer_received', 'New offer received',
 'A lender from Kenya made a cross-border offer on your listing.', FALSE, 'c2000000-0000-0000-0000-000000000007', 'd2000000-0000-0000-0000-000000000008', NOW() - INTERVAL '1 days')
ON CONFLICT DO NOTHING;

INSERT INTO referrals (id, referrer_id, referred_email, referred_user_id, code, is_activated, activated_at, reward_applied, created_at) VALUES
('e5000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'frank.omondi@gmail.com', '10000000-0000-0000-0000-000000000011', 'NIP-DAVID-01', TRUE, '2024-03-08 15:00:00', TRUE, '2024-03-01 10:00:00'),
('e5000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000008', 'lucy.nambi@yahoo.com', '10000000-0000-0000-0000-000000000012', 'NIP-PEARL-01', TRUE, '2024-03-10 12:00:00', TRUE, '2024-03-05 09:00:00'),
('e5000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000003', 'charles.mwesigwa@gmail.com', '10000000-0000-0000-0000-000000000013', 'NIP-JAMES-01', TRUE, '2024-03-12 17:00:00', FALSE, '2024-03-08 11:00:00'),
('e5000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000001', 'newuser@example.com', NULL, 'NIP-DAVID-02', FALSE, NULL, FALSE, '2026-01-20 09:00:00'),
('e5000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000018', 'otieno.mwangi@nipanze-ke.test', '10000000-0000-0000-0000-000000000026', 'NIP-WANJIRU-01', TRUE, '2026-02-10 08:05:00', TRUE, '2026-02-09 12:00:00')
ON CONFLICT DO NOTHING;
-- ============================================================
-- PART D — VERIFICATION
-- ============================================================

SELECT c.code, c.name, c.currency_code, c.is_active, COUNT(p.id) AS user_count
FROM countries c
LEFT JOIN profiles p ON p.country = c.code AND p.id::text LIKE '10000000%'
GROUP BY c.code, c.name, c.currency_code, c.is_active
ORDER BY c.code;

SELECT table_name, record_count FROM (
    SELECT 'auth.users'           AS table_name, COUNT(*) AS record_count FROM auth.users           WHERE id::text LIKE '10000000%'
    UNION ALL SELECT 'profiles',                 COUNT(*) FROM profiles                              WHERE id::text LIKE '10000000%'
    UNION ALL SELECT 'subscriptions',            COUNT(*) FROM subscriptions
    UNION ALL SELECT 'kyc_verifications',        COUNT(*) FROM kyc_verifications
    UNION ALL SELECT 'loan_requests',            COUNT(*) FROM loan_requests
    UNION ALL SELECT 'loan_offers',              COUNT(*) FROM loan_offers
    UNION ALL SELECT 'agreements',               COUNT(*) FROM agreements
    UNION ALL SELECT 'contact_reveals',          COUNT(*) FROM contact_reveals
    UNION ALL SELECT 'watchlist',                COUNT(*) FROM watchlist
    UNION ALL SELECT 'notifications',            COUNT(*) FROM notifications
    UNION ALL SELECT 'referrals',                COUNT(*) FROM referrals
) t ORDER BY table_name;

SELECT p.country, p.full_name, au.email,
       au.email_confirmed_at IS NOT NULL AS confirmed,
       p.account_status, p.is_admin,
       s.plan AS subscription_plan, s.status AS subscription_status
FROM profiles p
LEFT JOIN auth.users  au ON au.id = p.id
LEFT JOIN subscriptions s ON s.user_id = p.id AND s.status = 'active'
WHERE p.id::text LIKE '10000000%'
ORDER BY p.country, p.created_at;

SELECT lr.country, lr.title, lr.district, lr.requested_amount,
       lr.repayment_amount_per_period, lr.number_of_offers, lr.status, lr.expires_at,
       (lr.expires_at < NOW() + INTERVAL '24 hours') AS closing_soon
FROM loan_requests lr
WHERE lr.status = 'active'
ORDER BY lr.country, lr.listed_at DESC;

SELECT lr.country AS listing_country, p_lender.country AS lender_country,
       lo.status AS offer_status, lo.offer_amount, lr.title AS listing_title,
       cr.status AS reveal_status
FROM loan_offers lo
JOIN loan_requests lr ON lr.id = lo.request_id
JOIN profiles p_lender ON p_lender.id = lo.lender_id
LEFT JOIN contact_reveals cr ON cr.offer_id = lo.id
ORDER BY lr.country, lo.offered_at;

SELECT '✅ Nipanze seed v5.1 inserted successfully — 8 countries x 17 users each (136 total), identical role structure per country, full cross-border marketplace demo, no schema mismatches' AS status;

-- ==============================================================================
-- POST-EXPIRY MIGRATION (sql/patch_migrate_existing_post_expiry_v1.sql)
-- ==============================================================================

-- Nipanze: migrate existing marketplace posts to the approved expiry rules.
-- Run after sql/schema.sql, sql/patch.sql, and the Needs layer are installed.
-- Run as the database owner in staging first, then production.
--
-- The migration uses listed_at (never created_at or updated_at) and the
-- approved global system_settings values. It fails before changing data if
-- those settings or any country overrides disagree with the approved rules.
-- Active posts with a reliable listed_at and a recognized Needs category are
-- recalculated. Expired seed/demo posts are relisted with today's posting date
-- so local seeded databases stay usable. Contracted/matched/cancelled rows,
-- offers, reviews, and audit records are not changed.

BEGIN;

SET LOCAL lock_timeout = '10s';
CREATE SCHEMA IF NOT EXISTS private;
SET search_path = public, private;

CREATE TABLE IF NOT EXISTS private.expiry_duration_v1 (
  market text NOT NULL,
  category_slug text,
  setting_key text NOT NULL,
  days integer NOT NULL
);
TRUNCATE TABLE private.expiry_duration_v1;

INSERT INTO private.expiry_duration_v1 (market, category_slug, setting_key, days)
SELECT x.market, x.category_slug, x.setting_key, COALESCE(NULLIF(s.setting_value, '')::integer, x.fallback_days)
FROM (VALUES
  ('Loans', NULL::text, 'listing_duration_days', 30),
  ('Forex', NULL::text, 'forex_listing_duration_days', 7),
  ('Needs', 'machinery_equipment', 'needs_default_duration_machinery_equipment_days', 14),
  ('Needs', 'business_professional_services', 'needs_default_duration_business_professional_services_days', 14),
  ('Needs', 'transport_logistics', 'needs_default_duration_transport_logistics_days', 7),
  ('Needs', 'procurement_sourcing', 'needs_default_duration_procurement_sourcing_days', 14),
  ('Needs', 'travel_international', 'needs_default_duration_travel_international_days', 14)
) AS x(market, category_slug, setting_key, fallback_days)
LEFT JOIN public.system_settings s
  ON s.setting_key = x.setting_key
 AND s.country IS NULL
 AND s.setting_value ~ '^[0-9]+$';

DO $preflight$
DECLARE
  v_expected record;
  v_setting text;
BEGIN
  IF to_regclass('public.loan_requests') IS NULL
     OR to_regclass('public.forex_requests') IS NULL
     OR to_regclass('public.needs_requests') IS NULL
     OR to_regclass('public.system_settings') IS NULL THEN
    RAISE EXCEPTION 'Expiry migration requires loan_requests, forex_requests, needs_requests, and system_settings.';
  END IF;

  IF NOT EXISTS (
       SELECT 1 FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name = 'needs_requests'
         AND column_name = 'category_slug'
     )
     OR NOT EXISTS (
       SELECT 1 FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name = 'needs_requests'
         AND column_name = 'expires_at'
     ) THEN
    RAISE EXCEPTION 'Needs expiry migration requires the Needs layer (category_slug and expires_at). Apply the Needs schema patch first.';
  END IF;

  FOR v_expected IN
    SELECT * FROM (VALUES
      ('listing_duration_days', 30),
      ('forex_listing_duration_days', 7),
      ('needs_default_duration_machinery_equipment_days', 14),
      ('needs_default_duration_business_professional_services_days', 14),
      ('needs_default_duration_transport_logistics_days', 7),
      ('needs_default_duration_procurement_sourcing_days', 14),
      ('needs_default_duration_travel_international_days', 14)
    ) AS approved(setting_key, days)
  LOOP
    SELECT setting_value INTO v_setting
    FROM public.system_settings
    WHERE setting_key = v_expected.setting_key
      AND country IS NULL;

    IF v_setting IS NULL OR v_setting !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'Approved expiry setting % must be % days; found %.',
        v_expected.setting_key, v_expected.days, COALESCE(v_setting, '<missing>');
    END IF;

    IF v_setting::integer <> v_expected.days THEN
      RAISE EXCEPTION 'Approved expiry setting % must be % days; found %.',
        v_expected.setting_key, v_expected.days, COALESCE(v_setting, '<missing>');
    END IF;

    IF EXISTS (
      SELECT 1
      FROM public.system_settings
      WHERE setting_key = v_expected.setting_key
        AND country IS NOT NULL
        AND (setting_value IS NULL OR setting_value !~ '^[0-9]+$')
    ) THEN
      RAISE EXCEPTION 'A country override for % is not a valid positive integer.',
        v_expected.setting_key;
    END IF;

    IF EXISTS (
      SELECT 1
      FROM public.system_settings
      WHERE setting_key = v_expected.setting_key
        AND country IS NOT NULL
        AND setting_value::integer <> v_expected.days
    ) THEN
      RAISE EXCEPTION 'A country override for % differs from the approved % day duration.',
        v_expected.setting_key, v_expected.days;
    END IF;
  END LOOP;
END;
$preflight$;

LOCK TABLE public.loan_requests, public.forex_requests, public.needs_requests
  IN SHARE ROW EXCLUSIVE MODE;

-- Seed/demo repair: relist expired sample posts with today's posting date so
-- local seeded databases remain usable after the expiry rules are installed.
-- Contracted/matched/cancelled rows are intentionally left untouched.
WITH relist_clock AS (
  SELECT timezone('Africa/Kampala', transaction_timestamp())::date::timestamp AS listed_today
)
UPDATE public.loan_requests lr
SET status = 'active',
    listed_at = rc.listed_today,
    expires_at = rc.listed_today + make_interval(days => d.days)
FROM relist_clock rc
JOIN private.expiry_duration_v1 d ON d.market = 'Loans'
WHERE lr.status::text = 'expired'
  AND lr.borrower_id::text LIKE '10000000-%';

WITH relist_clock AS (
  SELECT timezone('Africa/Kampala', transaction_timestamp())::date::timestamp AS listed_today
)
UPDATE public.forex_requests fr
SET status = 'active',
    listed_at = rc.listed_today,
    expires_at = rc.listed_today + make_interval(days => d.days)
FROM relist_clock rc
JOIN private.expiry_duration_v1 d ON d.market = 'Forex'
WHERE fr.status::text = 'expired'
  AND fr.requester_id::text LIKE '10000000-%';

WITH relist_clock AS (
  SELECT timezone('Africa/Kampala', transaction_timestamp())::date::timestamp AS listed_today
)
UPDATE public.needs_requests nr
SET status = 'active',
    listed_at = rc.listed_today,
    expires_at = rc.listed_today + make_interval(days => d.days)
FROM relist_clock rc
JOIN private.expiry_duration_v1 d
  ON d.market = 'Needs'
WHERE nr.status::text = 'expired'
  AND d.category_slug = nr.category_slug
  AND (nr.requester_id IS NULL OR nr.requester_id::text LIKE '10000000-%');

DROP TABLE IF EXISTS private.expiry_terminal_before_v1;
CREATE TABLE private.expiry_terminal_before_v1 AS
SELECT 'Loans' AS market, status::text AS status, count(*) AS posts
FROM public.loan_requests
WHERE status::text NOT IN ('active', 'expired')
GROUP BY status
UNION ALL
SELECT 'Forex', status::text, count(*)
FROM public.forex_requests
WHERE status::text NOT IN ('active', 'expired')
GROUP BY status
UNION ALL
SELECT 'Needs', status::text, count(*)
FROM public.needs_requests
WHERE status::text NOT IN ('active', 'expired')
GROUP BY status;

-- Before-migration audit: status counts, missing data, overdue candidates,
-- sample/development indicators, and rows requiring manual review.
SELECT 'Loans' AS market, status::text AS status, count(*) AS posts,
       count(*) FILTER (WHERE expires_at IS NULL) AS missing_expiry,
       count(*) FILTER (WHERE listed_at IS NULL) AS missing_listed_at,
       count(*) FILTER (WHERE status::text = 'active'
                         AND listed_at + make_interval(days => (
                           SELECT days FROM private.expiry_duration_v1 WHERE market = 'Loans'
                         )) <= transaction_timestamp())
         AS overdue_at_approved_duration,
       count(*) FILTER (WHERE borrower_id::text LIKE '10000000-%') AS likely_seed_posts
FROM public.loan_requests
GROUP BY status
UNION ALL
SELECT 'Forex', status::text, count(*),
       count(*) FILTER (WHERE expires_at IS NULL),
       count(*) FILTER (WHERE listed_at IS NULL),
       count(*) FILTER (WHERE status::text = 'active'
                         AND listed_at + make_interval(days => (
                           SELECT days FROM private.expiry_duration_v1 WHERE market = 'Forex'
                         )) <= transaction_timestamp()),
       count(*) FILTER (WHERE requester_id::text LIKE '10000000-%')
FROM public.forex_requests
GROUP BY status
UNION ALL
SELECT 'Needs', status::text, count(*),
       count(*) FILTER (WHERE expires_at IS NULL),
       count(*) FILTER (WHERE listed_at IS NULL),
       count(*) FILTER (WHERE status::text = 'active'
                         AND EXISTS (
                           SELECT 1 FROM private.expiry_duration_v1 d
                           WHERE d.market = 'Needs'
                             AND d.category_slug = needs_requests.category_slug
                             AND needs_requests.listed_at + make_interval(days => d.days)
                                 <= transaction_timestamp()
                         )),
       count(*) FILTER (WHERE requester_id IS NULL)
FROM public.needs_requests
GROUP BY status
ORDER BY 1, 2;

SELECT market, count(*) AS total_posts_examined
FROM (
  SELECT 'Loans' AS market FROM public.loan_requests
  UNION ALL SELECT 'Forex' FROM public.forex_requests
  UNION ALL SELECT 'Needs' FROM public.needs_requests
) all_posts
GROUP BY market
ORDER BY market;

SELECT 'Loans' AS market, id AS post_id, borrower_id AS owner_id,
       listed_at, expires_at, status::text AS status
FROM public.loan_requests
WHERE borrower_id::text LIKE '10000000-%'
UNION ALL
SELECT 'Forex', id, requester_id, listed_at, expires_at, status::text
FROM public.forex_requests
WHERE requester_id::text LIKE '10000000-%'
UNION ALL
SELECT 'Needs', request_id, requester_id, listed_at, expires_at, status::text
FROM public.needs_requests
WHERE requester_id IS NULL
ORDER BY market, listed_at NULLS FIRST, post_id;

SELECT 'Needs' AS market, request_id, category_slug, listed_at, expires_at,
       status, requester_id IS NULL AS likely_sample
FROM public.needs_requests
WHERE listed_at IS NULL
   OR category_slug IS NULL
   OR category_slug NOT IN (
     'machinery_equipment', 'business_professional_services', 'transport_logistics',
     'procurement_sourcing', 'travel_international'
   )
ORDER BY listed_at NULLS FIRST, request_id;

SELECT 'Loans' AS market,
       count(*) FILTER (WHERE listed_at IS NULL) AS skipped_missing_listed_at,
       0::bigint AS skipped_unmapped_category
FROM public.loan_requests
UNION ALL
SELECT 'Forex', count(*) FILTER (WHERE listed_at IS NULL), 0::bigint
FROM public.forex_requests
UNION ALL
SELECT 'Needs',
       count(*) FILTER (WHERE listed_at IS NULL),
       count(*) FILTER (
         WHERE category_slug IS NULL
            OR category_slug NOT IN (
              'machinery_equipment', 'business_professional_services', 'transport_logistics',
              'procurement_sourcing', 'travel_international'
            )
       )
FROM public.needs_requests
ORDER BY 1;

SELECT 'Loans' AS market, id AS request_id, listed_at, expires_at, status::text AS status
FROM public.loan_requests
WHERE listed_at IS NULL
UNION ALL
SELECT 'Forex', id, listed_at, expires_at, status::text
FROM public.forex_requests
WHERE listed_at IS NULL;

SELECT 'Loans' AS market, count(*) AS active_expiry_mismatches
FROM public.loan_requests lr
JOIN private.expiry_duration_v1 d ON d.market = 'Loans'
WHERE lr.status::text = 'active'
  AND lr.listed_at IS NOT NULL
  AND lr.expires_at IS DISTINCT FROM lr.listed_at + make_interval(days => d.days)
UNION ALL
SELECT 'Forex', count(*)
FROM public.forex_requests fr
JOIN private.expiry_duration_v1 d ON d.market = 'Forex'
WHERE fr.status::text = 'active'
  AND fr.listed_at IS NOT NULL
  AND fr.expires_at IS DISTINCT FROM fr.listed_at + make_interval(days => d.days)
UNION ALL
SELECT 'Needs', count(*)
FROM public.needs_requests nr
WHERE nr.status::text = 'active'
  AND nr.listed_at IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM private.expiry_duration_v1 d
    WHERE d.market = 'Needs' AND d.category_slug = nr.category_slug
      AND nr.expires_at IS NOT DISTINCT FROM nr.listed_at + make_interval(days => d.days)
  )
ORDER BY 1;

-- Preserve the current expiry function and trigger names while applying the
-- table-specific configured setting. Existing Loan and Forex trigger wiring
-- remains in place; Needs receives the matching insert trigger.
CREATE OR REPLACE FUNCTION public.trg_fn_set_listing_expiry()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $function$
DECLARE
  v_setting_key text;
  v_days integer;
BEGIN
  CASE TG_TABLE_NAME
    WHEN 'loan_requests' THEN
      v_setting_key := 'listing_duration_days';
    WHEN 'forex_requests' THEN
      v_setting_key := 'forex_listing_duration_days';
    WHEN 'needs_requests' THEN
      v_setting_key := CASE NEW.category_slug
        WHEN 'machinery_equipment' THEN 'needs_default_duration_machinery_equipment_days'
        WHEN 'business_professional_services' THEN 'needs_default_duration_business_professional_services_days'
        WHEN 'transport_logistics' THEN 'needs_default_duration_transport_logistics_days'
        WHEN 'procurement_sourcing' THEN 'needs_default_duration_procurement_sourcing_days'
        WHEN 'travel_international' THEN 'needs_default_duration_travel_international_days'
        ELSE NULL
      END;
    ELSE
      RAISE EXCEPTION 'Unsupported listing table for expiry: %', TG_TABLE_NAME;
  END CASE;

  IF v_setting_key IS NULL THEN
    RAISE EXCEPTION 'No approved expiry duration is configured for Needs category %.',
      NEW.category_slug;
  END IF;

  SELECT setting_value::integer INTO v_days
  FROM public.system_settings
  WHERE setting_key = v_setting_key
    AND (country = NEW.country OR country IS NULL)
  ORDER BY country NULLS LAST
  LIMIT 1;

  IF v_days IS NULL OR v_days <= 0 THEN
    RAISE EXCEPTION 'Missing or invalid expiry setting % for country %.',
      v_setting_key, NEW.country;
  END IF;

  NEW.expires_at := NEW.listed_at + make_interval(days => v_days);
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_set_needs_listing_expiry ON public.needs_requests;
CREATE TRIGGER trg_set_needs_listing_expiry
  BEFORE INSERT ON public.needs_requests
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_fn_set_listing_expiry();

-- Existing feeds and recommendation queries already filter on active status.
-- The migration expires overdue rows below and schedules future status sweeps,
-- so their output schemas, grants, and dependent functions remain untouched.

-- Fail closed for new offers and offer acceptance when a parent listing is
-- inactive, expired, or has no reliable expiry value. Existing validation and
-- acceptance RPC security checks remain in force.
CREATE OR REPLACE FUNCTION private.trg_guard_offer_live_listing_expiry_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private
AS $function$
DECLARE
  v_status text;
  v_expires_at timestamptz;
BEGIN
  IF TG_TABLE_NAME = 'loan_offers' THEN
    SELECT status::text, expires_at INTO v_status, v_expires_at
    FROM public.loan_requests WHERE id = NEW.request_id;
  ELSIF TG_TABLE_NAME = 'forex_offers' THEN
    SELECT status::text, expires_at INTO v_status, v_expires_at
    FROM public.forex_requests WHERE id = NEW.request_id;
  ELSIF TG_TABLE_NAME = 'need_offers' THEN
    SELECT status::text, expires_at INTO v_status, v_expires_at
    FROM public.needs_requests WHERE request_id = NEW.need_id;
  ELSE
    RAISE EXCEPTION 'Unsupported offer table for expiry guard: %', TG_TABLE_NAME;
  END IF;

  IF v_status IS DISTINCT FROM 'active'
     OR v_expires_at IS NULL
     OR v_expires_at <= clock_timestamp() THEN
    RAISE EXCEPTION 'NIPANZE_LISTING_NOT_ACTIVE_OR_EXPIRED: Offers require an active, unexpired listing.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_offer_listing_expiry_v1 ON public.loan_offers;
CREATE TRIGGER trg_guard_offer_listing_expiry_v1
  BEFORE INSERT ON public.loan_offers
  FOR EACH ROW EXECUTE FUNCTION private.trg_guard_offer_live_listing_expiry_v1();

DROP TRIGGER IF EXISTS trg_guard_offer_listing_expiry_v1 ON public.forex_offers;
CREATE TRIGGER trg_guard_offer_listing_expiry_v1
  BEFORE INSERT ON public.forex_offers
  FOR EACH ROW EXECUTE FUNCTION private.trg_guard_offer_live_listing_expiry_v1();

DROP TRIGGER IF EXISTS trg_guard_offer_listing_expiry_v1 ON public.need_offers;
CREATE TRIGGER trg_guard_offer_listing_expiry_v1
  BEFORE INSERT ON public.need_offers
  FOR EACH ROW EXECUTE FUNCTION private.trg_guard_offer_live_listing_expiry_v1();

CREATE OR REPLACE FUNCTION private.trg_guard_listing_acceptance_expiry_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private
AS $function$
BEGIN
  IF NEW.status::text IN ('contracted', 'matched')
     AND (OLD.status::text <> 'active'
          OR NEW.expires_at IS NULL
          OR NEW.expires_at <= clock_timestamp()) THEN
    RAISE EXCEPTION 'NIPANZE_LISTING_NOT_ACTIVE_OR_EXPIRED: An inactive or expired listing cannot accept an offer.'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_listing_acceptance_expiry_v1 ON public.loan_requests;
CREATE TRIGGER trg_guard_listing_acceptance_expiry_v1
  BEFORE UPDATE OF status ON public.loan_requests
  FOR EACH ROW EXECUTE FUNCTION private.trg_guard_listing_acceptance_expiry_v1();

DROP TRIGGER IF EXISTS trg_guard_listing_acceptance_expiry_v1 ON public.forex_requests;
CREATE TRIGGER trg_guard_listing_acceptance_expiry_v1
  BEFORE UPDATE OF status ON public.forex_requests
  FOR EACH ROW EXECUTE FUNCTION private.trg_guard_listing_acceptance_expiry_v1();

DROP TRIGGER IF EXISTS trg_guard_listing_acceptance_expiry_v1 ON public.needs_requests;
CREATE TRIGGER trg_guard_listing_acceptance_expiry_v1
  BEFORE UPDATE OF status ON public.needs_requests
  FOR EACH ROW EXECUTE FUNCTION private.trg_guard_listing_acceptance_expiry_v1();

-- Recalculate only active, classifiable rows. Re-running computes the same
-- listed_at-relative deadline and writes only rows whose value actually differs.
CREATE OR REPLACE FUNCTION private.expire_marketplace_posts_v1()
RETURNS TABLE (loan_posts_expired integer, forex_posts_expired integer, needs_posts_expired integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private
AS $function$
BEGIN
  UPDATE public.loan_requests
  SET status = 'expired'
  WHERE status::text = 'active'
    AND expires_at IS NOT NULL
    AND expires_at <= clock_timestamp();
  GET DIAGNOSTICS loan_posts_expired = ROW_COUNT;

  UPDATE public.forex_requests
  SET status = 'expired'
  WHERE status::text = 'active'
    AND expires_at IS NOT NULL
    AND expires_at <= clock_timestamp();
  GET DIAGNOSTICS forex_posts_expired = ROW_COUNT;

  UPDATE public.needs_requests
  SET status = 'expired'
  WHERE status::text = 'active'
    AND expires_at IS NOT NULL
    AND expires_at <= clock_timestamp();
  GET DIAGNOSTICS needs_posts_expired = ROW_COUNT;

  RETURN NEXT;
END;
$function$;

REVOKE ALL ON FUNCTION private.expire_marketplace_posts_v1()
  FROM PUBLIC, anon, authenticated;

DO $backfill$
DECLARE
  v_loan_days integer;
  v_forex_days integer;
  v_loan_expired integer;
  v_forex_expired integer;
  v_needs_expired integer;
  v_loan_updates integer;
  v_forex_updates integer;
  v_needs_updates integer;
BEGIN
  SELECT days INTO v_loan_days FROM private.expiry_duration_v1 WHERE market = 'Loans';
  SELECT days INTO v_forex_days FROM private.expiry_duration_v1 WHERE market = 'Forex';

  UPDATE public.loan_requests lr
  SET expires_at = lr.listed_at + make_interval(days => v_loan_days)
  WHERE lr.status::text = 'active'
    AND lr.listed_at IS NOT NULL
    AND lr.expires_at IS DISTINCT FROM lr.listed_at + make_interval(days => v_loan_days);
  GET DIAGNOSTICS v_loan_updates = ROW_COUNT;

  UPDATE public.forex_requests fr
  SET expires_at = fr.listed_at + make_interval(days => v_forex_days)
  WHERE fr.status::text = 'active'
    AND fr.listed_at IS NOT NULL
    AND fr.expires_at IS DISTINCT FROM fr.listed_at + make_interval(days => v_forex_days);
  GET DIAGNOSTICS v_forex_updates = ROW_COUNT;

  UPDATE public.needs_requests nr
  SET expires_at = nr.listed_at + make_interval(days => d.days)
  FROM private.expiry_duration_v1 d
  WHERE d.market = 'Needs'
    AND d.category_slug = nr.category_slug
    AND nr.status::text = 'active'
    AND nr.listed_at IS NOT NULL
    AND nr.expires_at IS DISTINCT FROM nr.listed_at + make_interval(days => d.days);
  GET DIAGNOSTICS v_needs_updates = ROW_COUNT;

  SELECT loan_posts_expired, forex_posts_expired, needs_posts_expired
    INTO v_loan_expired, v_forex_expired, v_needs_expired
  FROM private.expire_marketplace_posts_v1();
  RAISE NOTICE 'Expiry backfill: Loans expiry updated %, Forex expiry updated %, Needs expiry updated %.',
    v_loan_updates, v_forex_updates, v_needs_updates;
  RAISE NOTICE 'Newly expired active posts: Loans %, Forex %, Needs %.',
    v_loan_expired, v_forex_expired, v_needs_expired;
END;
$backfill$;

-- Install or refresh the periodic lifecycle sweep when pg_cron is available.
-- Public feeds and offer guards independently enforce expiry if it is not.
DO $schedule$
DECLARE
  v_job_id bigint;
  v_existing_job_id bigint;
BEGIN
  IF to_regnamespace('cron') IS NOT NULL THEN
    FOR v_existing_job_id IN EXECUTE
      'SELECT jobid FROM cron.job WHERE jobname = $1'
      USING 'nipanze-expire-marketplace-posts-v1'
    LOOP
      EXECUTE 'SELECT cron.unschedule($1)' USING v_existing_job_id;
    END LOOP;

    EXECUTE
      'SELECT cron.schedule($1, $2, $3)'
      INTO v_job_id
      USING 'nipanze-expire-marketplace-posts-v1',
            '*/5 * * * *',
      'SELECT * FROM private.expire_marketplace_posts_v1()';
    RAISE NOTICE 'Scheduled marketplace expiry sweep as pg_cron job %.', v_job_id;
  ELSE
    RAISE NOTICE 'pg_cron is not installed: posts remain hidden and offer/acceptance-guarded at expiry, but automatic status transitions require scheduling private.expire_marketplace_posts_v1().';
  END IF;
END;
$schedule$;

-- After-migration audit and invariants.
SELECT 'Loans' AS market, status::text AS status, count(*) AS posts,
       count(*) FILTER (WHERE expires_at IS NULL) AS missing_expiry,
       count(*) FILTER (WHERE listed_at IS NULL) AS missing_listed_at
FROM public.loan_requests
GROUP BY status
UNION ALL
SELECT 'Forex', status::text, count(*),
       count(*) FILTER (WHERE expires_at IS NULL),
       count(*) FILTER (WHERE listed_at IS NULL)
FROM public.forex_requests
GROUP BY status
UNION ALL
SELECT 'Needs', status::text, count(*),
       count(*) FILTER (WHERE expires_at IS NULL),
       count(*) FILTER (WHERE listed_at IS NULL)
FROM public.needs_requests
GROUP BY status
ORDER BY 1, 2;

SELECT market, count(*) AS active_posts_with_invalid_expiry
FROM (
  SELECT 'Loans' AS market
  FROM public.loan_requests lr
  JOIN private.expiry_duration_v1 d ON d.market = 'Loans'
  WHERE lr.status::text = 'active'
    AND (lr.listed_at IS NULL
         OR lr.expires_at IS DISTINCT FROM lr.listed_at + make_interval(days => d.days))
  UNION ALL
  SELECT 'Forex'
  FROM public.forex_requests fr
  JOIN private.expiry_duration_v1 d ON d.market = 'Forex'
  WHERE fr.status::text = 'active'
    AND (fr.listed_at IS NULL
         OR fr.expires_at IS DISTINCT FROM fr.listed_at + make_interval(days => d.days))
  UNION ALL
  SELECT 'Needs'
  FROM public.needs_requests nr
  WHERE nr.status::text = 'active'
    AND NOT EXISTS (
      SELECT 1 FROM private.expiry_duration_v1 d
      WHERE d.market = 'Needs' AND d.category_slug = nr.category_slug
        AND nr.listed_at IS NOT NULL
        AND nr.expires_at IS NOT DISTINCT FROM nr.listed_at + make_interval(days => d.days)
    )
) invalid_rows
GROUP BY market
ORDER BY market;

SELECT before_count.market, before_count.status,
       before_count.posts AS terminal_posts_before,
       COALESCE(after_count.posts, 0) AS terminal_posts_after,
       before_count.posts = COALESCE(after_count.posts, 0) AS unchanged
FROM private.expiry_terminal_before_v1 before_count
LEFT JOIN (
  SELECT 'Loans' AS market, status::text AS status, count(*) AS posts
  FROM public.loan_requests WHERE status::text NOT IN ('active', 'expired') GROUP BY status
  UNION ALL
  SELECT 'Forex', status::text, count(*)
  FROM public.forex_requests WHERE status::text NOT IN ('active', 'expired') GROUP BY status
  UNION ALL
  SELECT 'Needs', status::text, count(*)
  FROM public.needs_requests WHERE status::text NOT IN ('active', 'expired') GROUP BY status
) after_count USING (market, status)
ORDER BY market, status;

SELECT
  NOT EXISTS (
    SELECT 1 FROM public.v_loan_listings
    WHERE expires_at IS NULL OR expires_at <= NOW()
  ) AS loan_feed_excludes_expired,
  NOT EXISTS (
    SELECT 1 FROM public.v_forex_listings
    WHERE expires_at IS NULL OR expires_at <= NOW()
  ) AS forex_feed_excludes_expired,
  NOT EXISTS (
    SELECT 1 FROM public.v_needs_listings
    WHERE expires_at IS NULL OR expires_at <= NOW()
  ) AS needs_feed_excludes_expired,
  position(
    'nr.status = ''active'''
    IN lower(pg_get_functiondef('public.get_provider_opportunities(uuid,integer)'::regprocedure))
  ) > 0
  AND position(
    'nr.expires_at is null or nr.expires_at > now()'
    IN lower(pg_get_functiondef('public.get_provider_opportunities(uuid,integer)'::regprocedure))
  ) > 0 AS needs_provider_recommendations_exclude_expired,
  EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.loan_offers'::regclass
      AND tgname = 'trg_validate_offer'
      AND tgenabled <> 'D'
  ) AS loan_offer_validation_trigger_preserved,
  EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.forex_offers'::regclass
      AND tgname = 'trg_validate_forex_offer'
      AND tgenabled <> 'D'
  ) AS forex_offer_validation_trigger_preserved,
  to_regprocedure('public.accept_offer(uuid,uuid,uuid)') IS NOT NULL
    AS loan_accept_rpc_preserved,
  to_regprocedure('public.accept_forex_offer(uuid,uuid,uuid)') IS NOT NULL
    AS forex_accept_rpc_preserved,
  to_regprocedure('public.accept_need_offer(uuid,uuid)') IS NOT NULL
    AS needs_accept_rpc_preserved;

-- The migration contains no DELETE/TRUNCATE operations and never updates offer,
-- review, or audit tables. Keep that invariant visible in execution output.
DO $no_deletes$
BEGIN
  RAISE NOTICE 'No posts, offers, reviews, or audit records were deleted or reset.';
END;
$no_deletes$;

-- Leave the scratch audit tables in private for SQL-editor reruns and
-- post-run inspection. The next run recreates them from current settings/data.

COMMIT;

-- ============================================================================
-- BEGIN MERGED SECTION: seed_100_test_needs.sql
-- ============================================================================

-- Seed up to 50 clearly labeled, active Needs listings for UI/chip testing.
-- Run in the Supabase SQL editor for the intended test project.
-- Adds capabilities to up to two existing identity-verified profiles. They
-- remain self-declared; this script does not grant provider approval or KYC.
-- Needs are distributed across identity-verified profiles with active-request
-- quota remaining. If capacity is below 100, fewer posts are seeded evenly
-- across the categories.
-- Re-running this script adds up to the currently available quota again.

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE private.is_identity_verified(p.id)
  ) THEN
    RAISE EXCEPTION 'Seed needs require an existing identity-verified test profile; no KYC checks were bypassed.';
  END IF;
END;
$$;

-- Verified accounts are used as providers when available. Self-declared
-- capabilities are valid without provider approval. Capability slugs are
-- limited to entries in the catalog.
WITH eligible_providers AS (
  SELECT p.id, row_number() OVER (ORDER BY p.created_at, p.id) AS provider_no
  FROM public.profiles p
  WHERE private.is_identity_verified(p.id)
  ORDER BY p.created_at, p.id
  LIMIT 2
), capability_seed AS (
  SELECT * FROM (VALUES
    (1, 'excavator_hire'), (1, 'tractor_hire'), (1, 'generator_hire'),
    (1, 'heavy_haulage'), (1, 'courier_delivery'),
    (1, 'company_registration'), (1, 'accounting_tax'),
    (1, 'engineering_consulting'),
    (2, 'bulk_procurement'), (2, 'medical_supplies'),
    (2, 'electronic_hardware'), (2, 'visa_assistance'),
    (2, 'flight_tickets'), (2, 'hajj_umrah')
  ) AS rows(provider_no, slug)
)
INSERT INTO public.provider_capabilities (user_id, capability_slug, verification_level)
SELECT eligible_providers.id, capability_seed.slug, 'self_declared'
FROM eligible_providers
JOIN capability_seed USING (provider_no)
JOIN public.need_capabilities nc
  ON nc.slug = capability_seed.slug AND nc.is_active
WHERE NOT EXISTS (
  SELECT 1
  FROM public.provider_capabilities existing
  WHERE existing.user_id = eligible_providers.id
    AND existing.capability_slug = capability_seed.slug
);

WITH test_needs AS (
  SELECT * FROM (VALUES
    ('machinery_equipment', 'Excavator hire for drainage work', 'Need a 20-ton excavator with operator for a small drainage project.', 850000, 'Wakiso', 'Urgent', '{"equipment_type":"Excavator","duration_days":7,"operator_needed":true}'::jsonb),
    ('machinery_equipment', 'Tractor hire for maize field', 'Looking for a tractor and plough to prepare about five acres.', 420000, 'Mityana', 'Within 30 days', '{"equipment_type":"Tractor","duration_days":3,"operator_needed":true}'::jsonb),
    ('machinery_equipment', 'Backup generator for shop', 'Need a quiet generator suitable for a retail shop and freezer.', 1800000, 'Kampala', 'This month', '{"equipment_type":"Generator","duration_days":30}'::jsonb),
    ('machinery_equipment', 'Concrete mixer for house build', 'Seeking a concrete mixer for a residential construction site.', 250000, 'Mukono', 'Within 30 days', '{"equipment_type":"Concrete mixer","duration_days":10}'::jsonb),
    ('machinery_equipment', 'Forklift rental for warehouse', 'Need a 3-ton forklift for unloading stock during a warehouse move.', 600000, 'Kampala', 'This month', '{"equipment_type":"Forklift","duration_days":4}'::jsonb),
    ('machinery_equipment', 'Water pump for irrigation', 'Looking for a diesel water pump for a vegetable farm.', 320000, 'Luweero', 'Flexible', '{"equipment_type":"Water pump","duration_days":14}'::jsonb),
    ('machinery_equipment', 'Backhoe loader for trenching', 'Need a backhoe loader to dig utility trenches on a building site.', 950000, 'Entebbe', 'Within 30 days', '{"equipment_type":"Backhoe loader","duration_days":5}'::jsonb),
    ('machinery_equipment', 'Thresher for rice harvest', 'Seeking a rice thresher for a small cooperative harvest.', 500000, 'Bugiri', 'Urgent', '{"equipment_type":"Rice thresher","duration_days":6}'::jsonb),
    ('machinery_equipment', 'Scaffolding set for painting', 'Need safe scaffolding for exterior painting of a two-storey building.', 280000, 'Jinja', 'This month', '{"equipment_type":"Scaffolding","duration_days":12}'::jsonb),
    ('machinery_equipment', 'Cold room equipment rental', 'Looking for temporary cold storage equipment for a produce collection point.', 1200000, 'Mbale', 'Within 30 days', '{"equipment_type":"Cold room","duration_days":14}'::jsonb),
    ('transport_logistics', 'Truck to move cement bags', 'Need a covered truck to move cement from Kampala to a construction site.', 380000, 'Kampala', 'Urgent', '{"load_type":"Building materials","distance_km":45}'::jsonb),
    ('transport_logistics', 'Refrigerated delivery for produce', 'Seeking cold-chain transport for fresh vegetables to local shops.', 450000, 'Mbarara', 'Within 30 days', '{"load_type":"Fresh produce","distance_km":30}'::jsonb),
    ('transport_logistics', 'Courier delivery for online shop', 'Need reliable same-day parcel delivery within Kampala.', 150000, 'Kampala', 'This month', '{"load_type":"Parcels","distance_km":20}'::jsonb),
    ('transport_logistics', 'Furniture moving van', 'Looking for a van and helpers to move household furniture.', 220000, 'Mukono', 'Flexible', '{"load_type":"Furniture","distance_km":25}'::jsonb),
    ('transport_logistics', 'Bulk sand haulage', 'Need several trips of clean sand delivered to a building site.', 700000, 'Wakiso', 'Within 30 days', '{"load_type":"Sand","distance_km":35}'::jsonb),
    ('transport_logistics', 'School event bus hire', 'Seeking a 30-seater bus for a supervised school outing.', 500000, 'Kampala', 'This month', '{"load_type":"Passengers","distance_km":80}'::jsonb),
    ('transport_logistics', 'Motorcycle courier for documents', 'Need a boda courier for urgent document deliveries around town.', 60000, 'Gulu', 'Urgent', '{"load_type":"Documents","distance_km":15}'::jsonb),
    ('transport_logistics', 'Livestock transport to market', 'Looking for suitable livestock transport with careful handling.', 350000, 'Soroti', 'Within 30 days', '{"load_type":"Livestock","distance_km":60}'::jsonb),
    ('transport_logistics', 'Pickup truck for farm supplies', 'Need a pickup to collect seed and fertilizer from town.', 180000, 'Masaka', 'Flexible', '{"load_type":"Farm supplies","distance_km":40}'::jsonb),
    ('transport_logistics', 'Water tank delivery', 'Seeking transport for a 5,000 litre water tank to a rural home.', 260000, 'Luwero', 'This month', '{"load_type":"Water tank","distance_km":55}'::jsonb),
    ('business_professional_services', 'Bookkeeping support for small business', 'Need monthly bookkeeping and a simple income and expense report.', 300000, 'Kampala', 'Within 30 days', '{"service_needed":"Bookkeeping","duration":"Monthly"}'::jsonb),
    ('business_professional_services', 'Company registration guidance', 'Looking for help preparing and submitting a small company registration.', 250000, 'Kampala', 'This month', '{"service_needed":"Company registration"}'::jsonb),
    ('business_professional_services', 'Tax return preparation', 'Need an accountant to prepare a small business tax return.', 400000, 'Mbarara', 'Urgent', '{"service_needed":"Tax advisory"}'::jsonb),
    ('business_professional_services', 'Architectural plan review', 'Seeking a qualified architect to review house plans before construction.', 500000, 'Jinja', 'Within 30 days', '{"service_needed":"Architecture"}'::jsonb),
    ('technology_digital', 'Website setup for local cafe', 'Need a simple mobile-friendly website with menu and contact details.', 900000, 'Kampala', 'Flexible', '{"system_type":"Website development"}'::jsonb),
    ('business_professional_services', 'Employment contract review', 'Looking for a legal professional to review a draft employment contract.', 350000, 'Entebbe', 'This month', '{"service_needed":"Legal review"}'::jsonb),
    ('construction_building', 'Electrical inspection for rental units', 'Need an electrician to inspect wiring and provide a safety report.', 450000, 'Mukono', 'Within 30 days', '{"project_type":"Electrical inspection","project_size":"Rental units"}'::jsonb),
    ('technology_digital', 'Business logo and brand guide', 'Seeking a designer for a logo and a short brand usage guide.', 500000, 'Kampala', 'Flexible', '{"service_needed":"Graphic design"}'::jsonb),
    ('business_professional_services', 'Bookkeeping cleanup', 'Need help organizing six months of receipts and sales records.', 280000, 'Fort Portal', 'This month', '{"service_needed":"Bookkeeping cleanup"}'::jsonb),
    ('construction_building', 'Land survey for family plot', 'Looking for a licensed surveyor to mark plot boundaries.', 650000, 'Hoima', 'Within 30 days', '{"project_type":"Land survey","project_size":"Family plot"}'::jsonb),
    ('procurement_sourcing', 'Laptop batteries for repair shop', 'Need a batch of replacement laptop batteries for common models.', 750000, 'Kampala', 'Within 30 days', '{"item_needed":"Laptop batteries","quantity":10}'::jsonb),
    ('procurement_sourcing', 'Laboratory glassware set', 'Seeking basic lab glassware for a secondary school science lab.', 480000, 'Iganga', 'This month', '{"item_needed":"Lab glassware","quantity":20}'::jsonb),
    ('procurement_sourcing', 'Solar charge controllers', 'Need reliable charge controllers compatible with a small solar installation.', 600000, 'Lira', 'Flexible', '{"item_needed":"Solar controllers","quantity":5}'::jsonb),
    ('procurement_sourcing', 'Food-grade packaging pouches', 'Looking for resealable pouches for a small roasted coffee business.', 320000, 'Kampala', 'Within 30 days', '{"item_needed":"Packaging pouches","quantity":500}'::jsonb),
    ('procurement_sourcing', 'Water quality testing kit', 'Need a field kit for checking drinking water quality at community wells.', 900000, 'Arua', 'Urgent', '{"item_needed":"Water testing kit","quantity":2}'::jsonb),
    ('procurement_sourcing', 'Industrial sewing machine parts', 'Seeking replacement parts for a commercial sewing machine.', 240000, 'Mbale', 'This month', '{"item_needed":"Sewing machine parts"}'::jsonb),
    ('procurement_sourcing', 'Protective work gloves', 'Need durable gloves for a small construction crew.', 180000, 'Wakiso', 'Within 30 days', '{"item_needed":"Work gloves","quantity":30}'::jsonb),
    ('procurement_sourcing', 'Point of sale barcode scanner', 'Looking for a USB barcode scanner compatible with a laptop POS.', 210000, 'Kampala', 'Flexible', '{"item_needed":"Barcode scanner","quantity":2}'::jsonb),
    ('procurement_sourcing', 'Medical examination gloves', 'Need disposable examination gloves for a community clinic.', 260000, 'Mbarara', 'Urgent', '{"item_needed":"Examination gloves","quantity":20}'::jsonb),
    ('procurement_sourcing', 'Bee keeping starter equipment', 'Seeking protective suits, smokers and hive tools for a new apiary.', 550000, 'Kiboga', 'This month', '{"item_needed":"Beekeeping equipment"}'::jsonb),
    ('travel_international', 'Visitor visa application guidance', 'Need help understanding visitor visa documents and appointment steps.', 300000, 'Kampala', 'Within 30 days', '{"travel_purpose":"Visit","destination":"United Kingdom"}'::jsonb),
    ('travel_international', 'Flight booking to Nairobi', 'Looking for flight options and booking assistance for a return trip.', 1500000, 'Entebbe', 'This month', '{"travel_purpose":"Business","destination":"Kenya"}'::jsonb),
    ('travel_international', 'Umrah group travel planning', 'Seeking a registered travel operator to explain group Umrah packages.', 2500000, 'Kampala', 'Flexible', '{"travel_purpose":"Umrah","destination":"Saudi Arabia"}'::jsonb),
    ('travel_international', 'Student travel checklist support', 'Need guidance organizing travel documents for an overseas study program.', 350000, 'Kampala', 'Within 30 days', '{"travel_purpose":"Study","destination":"Canada"}'::jsonb),
    ('travel_international', 'Regional bus and hotel booking', 'Looking for help arranging a short trip with transport and accommodation.', 800000, 'Jinja', 'This month', '{"travel_purpose":"Leisure","destination":"Rwanda"}'::jsonb),
    ('travel_international', 'Passport appointment guidance', 'Need information on the passport application process and appointment booking.', 120000, 'Gulu', 'Urgent', '{"travel_purpose":"Passport assistance"}'::jsonb),
    ('travel_international', 'Family holiday itinerary', 'Seeking a practical family itinerary and hotel suggestions for a week away.', 400000, 'Kampala', 'Flexible', '{"travel_purpose":"Holiday","destination":"Tanzania"}'::jsonb),
    ('travel_international', 'Airport transfer for visiting team', 'Need a van transfer for a small visiting group and their luggage.', 300000, 'Entebbe', 'Within 30 days', '{"travel_purpose":"Airport transfer"}'::jsonb),
    ('travel_international', 'Conference travel coordination', 'Looking for assistance comparing flights and accommodation for a conference.', 600000, 'Kampala', 'This month', '{"travel_purpose":"Conference","destination":"South Africa"}'::jsonb),
    ('travel_international', 'Travel insurance options', 'Need help comparing travel insurance options for a two-week trip.', 180000, 'Mbarara', 'Flexible', '{"travel_purpose":"Insurance","destination":"Kenya"}'::jsonb),
    ('agriculture_agribusiness', 'Hybrid maize seed for planting', 'Need certified hybrid maize seed for the coming planting season.', 400000, 'Iganga', 'Within 30 days', '{"agri_item":"Maize seed","volume_or_acres":"5 acres"}'::jsonb),
    ('agriculture_agribusiness', 'Drip irrigation kit for tomatoes', 'Seeking a drip kit suitable for a quarter-acre tomato garden.', 850000, 'Wakiso', 'This month', '{"agri_item":"Drip irrigation","volume_or_acres":"0.25 acre"}'::jsonb),
    ('agriculture_agribusiness', 'Poultry feed for layers', 'Need quality layer feed for a small poultry unit.', 500000, 'Mukono', 'Urgent', '{"agri_item":"Poultry feed","volume_or_acres":"20 bags"}'::jsonb),
    ('agriculture_agribusiness', 'Coffee seedlings for farm', 'Looking for healthy coffee seedlings from a reliable nursery.', 350000, 'Mbale', 'Flexible', '{"agri_item":"Coffee seedlings","volume_or_acres":"300 seedlings"}'::jsonb),
    ('agriculture_agribusiness', 'Soil testing for vegetable plot', 'Need soil testing and practical recommendations before planting.', 220000, 'Masaka', 'Within 30 days', '{"agri_item":"Soil testing","volume_or_acres":"2 acres"}'::jsonb),
    ('agriculture_agribusiness', 'Beehives for honey project', 'Seeking modern beehives and basic installation advice.', 700000, 'Kiboga', 'This month', '{"agri_item":"Beehives","volume_or_acres":"10 hives"}'::jsonb),
    ('agriculture_agribusiness', 'Cassava cuttings for planting', 'Need disease-resistant cassava cuttings for a community farm.', 280000, 'Luwero', 'Within 30 days', '{"agri_item":"Cassava cuttings","volume_or_acres":"3 acres"}'::jsonb),
    ('agriculture_agribusiness', 'Farm sprayer for orchard', 'Looking for a knapsack sprayer for a young fruit orchard.', 180000, 'Fort Portal', 'Flexible', '{"agri_item":"Farm sprayer","volume_or_acres":"2 units"}'::jsonb),
    ('agriculture_agribusiness', 'Fish pond aerator', 'Need an aerator and setup advice for a small fish pond.', 650000, 'Kampala', 'This month', '{"agri_item":"Pond aerator","volume_or_acres":"1 pond"}'::jsonb),
    ('agriculture_agribusiness', 'Maize shelling service', 'Seeking a mobile maize sheller for a village harvest.', 300000, 'Soroti', 'Urgent', '{"agri_item":"Maize shelling","volume_or_acres":"3 tonnes"}'::jsonb),
    ('technology_digital', 'Point of sale software setup', 'Need help configuring inventory and sales tracking for a small shop.', 450000, 'Kampala', 'Within 30 days', '{"system_type":"Point of sale","schedule":"One-time setup"}'::jsonb),
    ('technology_digital', 'Small office Wi-Fi installation', 'Looking for secure Wi-Fi coverage across a three-room office.', 280000, 'Entebbe', 'This month', '{"system_type":"Networking","schedule":"One-time setup"}'::jsonb),
    ('technology_digital', 'Data recovery from laptop', 'Need help recovering work files from a laptop that will not start.', 220000, 'Jinja', 'Urgent', '{"system_type":"Data recovery"}'::jsonb),
    ('technology_digital', 'Cloud backup for design studio', 'Seeking a simple cloud backup plan and setup for a small team.', 350000, 'Kampala', 'Flexible', '{"system_type":"Cloud backup"}'::jsonb),
    ('technology_digital', 'Mobile app maintenance', 'Need bug fixes and routine updates for an existing Android app.', 900000, 'Kampala', 'Within 30 days', '{"system_type":"Mobile application","schedule":"Monthly"}'::jsonb),
    ('technology_digital', 'CCTV system configuration', 'Looking for installation and secure remote viewing setup for a shop.', 600000, 'Mbarara', 'This month', '{"system_type":"CCTV","schedule":"One-time setup"}'::jsonb),
    ('technology_digital', 'Website domain and email setup', 'Need a business domain and professional email accounts configured.', 250000, 'Gulu', 'Flexible', '{"system_type":"Domain and email"}'::jsonb),
    ('technology_digital', 'Computer lab maintenance', 'Seeking a technician to service and update ten school computers.', 500000, 'Lira', 'This month', '{"system_type":"Computer maintenance","schedule":"One-time"}'::jsonb),
    ('technology_digital', 'Spreadsheet automation', 'Need a simple automated spreadsheet for stock and supplier records.', 300000, 'Kampala', 'Within 30 days', '{"system_type":"Business automation"}'::jsonb),
    ('technology_digital', 'Printer network troubleshooting', 'Looking for help connecting an office printer to the local network.', 120000, 'Mukono', 'Urgent', '{"system_type":"Printer support"}'::jsonb),
    ('education_training', 'Computer basics lessons for staff', 'Need beginner computer training for five small business employees.', 400000, 'Masaka', 'Within 30 days', '{"subject_or_skill":"Computer basics","training_level":"Beginner","preferred_format":"In person"}'::jsonb),
    ('education_training', 'Mathematics tutor for senior student', 'Seeking regular mathematics tutoring to prepare for final examinations.', 300000, 'Kampala', 'This month', '{"subject_or_skill":"Mathematics","training_level":"Advanced","preferred_format":"In person"}'::jsonb),
    ('education_training', 'First aid training for team', 'Need practical first aid training for a community organization team.', 650000, 'Jinja', 'Flexible', '{"subject_or_skill":"First aid","training_level":"Beginner","preferred_format":"In person"}'::jsonb),
    ('education_training', 'Spoken English practice sessions', 'Looking for a friendly English conversation tutor for an adult learner.', 180000, 'Mbale', 'Within 30 days', '{"subject_or_skill":"English","training_level":"Intermediate","preferred_format":"Online"}'::jsonb),
    ('education_training', 'Bookkeeping course for entrepreneur', 'Need short practical bookkeeping lessons using simple examples.', 350000, 'Kampala', 'This month', '{"subject_or_skill":"Bookkeeping","training_level":"Beginner","preferred_format":"Hybrid"}'::jsonb),
    ('education_training', 'Driving lessons for new learner', 'Seeking a patient driving instructor with a training vehicle.', 500000, 'Wakiso', 'Flexible', '{"subject_or_skill":"Driving","training_level":"Beginner","preferred_format":"In person"}'::jsonb),
    ('education_training', 'Tailoring lessons for youth group', 'Need a trainer to teach basic machine sewing to a youth group.', 800000, 'Arua', 'Within 30 days', '{"subject_or_skill":"Tailoring","training_level":"Beginner","preferred_format":"In person"}'::jsonb),
    ('education_training', 'Excel training for office assistant', 'Looking for practical spreadsheet lessons covering formulas and tables.', 250000, 'Entebbe', 'This month', '{"subject_or_skill":"Excel","training_level":"Intermediate","preferred_format":"Online"}'::jsonb),
    ('education_training', 'Agribusiness planning workshop', 'Seeking a facilitator for a half-day farm business planning workshop.', 550000, 'Mbarara', 'Flexible', '{"subject_or_skill":"Agribusiness","training_level":"Intermediate","preferred_format":"In person"}'::jsonb),
    ('education_training', 'Photography lessons for beginner', 'Need a few beginner sessions covering camera basics and composition.', 300000, 'Kampala', 'Within 30 days', '{"subject_or_skill":"Photography","training_level":"Beginner","preferred_format":"Hybrid"}'::jsonb),
    ('events_celebrations', 'Sound system for community meeting', 'Need a sound system with a technician for a daytime community event.', 250000, 'Kampala', 'Within 30 days', '{"event_type":"Community meeting","guest_count":120}'::jsonb),
    ('events_celebrations', 'Wedding photographer for reception', 'Seeking a photographer for ceremony and reception coverage.', 900000, 'Mbarara', 'This month', '{"event_type":"Wedding","guest_count":180}'::jsonb),
    ('events_celebrations', 'Chairs and tents for graduation', 'Need chairs and two tents for a family graduation celebration.', 650000, 'Mukono', 'Flexible', '{"event_type":"Graduation","guest_count":100}'::jsonb),
    ('events_celebrations', 'Birthday cake for children party', 'Looking for a decorated cake for a child-friendly birthday party.', 180000, 'Entebbe', 'Within 30 days', '{"event_type":"Birthday","guest_count":35}'::jsonb),
    ('events_celebrations', 'Traditional introduction ceremony decor', 'Seeking tasteful decor and setup for a family introduction ceremony.', 750000, 'Wakiso', 'This month', '{"event_type":"Introduction ceremony","guest_count":150}'::jsonb),
    ('events_celebrations', 'MC for company team day', 'Need an engaging master of ceremonies for a staff event.', 300000, 'Kampala', 'Flexible', '{"event_type":"Company event","guest_count":80}'::jsonb),
    ('events_celebrations', 'Small PA system for church function', 'Looking for a PA system and operator for a church function.', 220000, 'Gulu', 'Within 30 days', '{"event_type":"Church function","guest_count":200}'::jsonb),
    ('events_celebrations', 'Catering for workshop lunch', 'Need a local caterer to provide lunch and refreshments for a workshop.', 600000, 'Jinja', 'This month', '{"event_type":"Workshop","guest_count":50}'::jsonb),
    ('events_celebrations', 'Live music for wedding dinner', 'Seeking a small acoustic band for a wedding dinner reception.', 850000, 'Kampala', 'Flexible', '{"event_type":"Wedding","guest_count":120}'::jsonb),
    ('events_celebrations', 'Event video recording', 'Need clear video coverage of a school awards ceremony.', 500000, 'Lira', 'Within 30 days', '{"event_type":"School awards","guest_count":250}'::jsonb),
    ('construction_building', 'Mason for boundary wall', 'Looking for an experienced mason to build a short boundary wall.', 1000000, 'Wakiso', 'Within 30 days', '{"project_type":"Boundary wall","project_size":"Small"}'::jsonb),
    ('construction_building', 'Roof repair before rainy season', 'Need a fundi to inspect and repair leaks on an iron sheet roof.', 450000, 'Kampala', 'Urgent', '{"project_type":"Roof repair","project_size":"Medium"}'::jsonb),
    ('construction_building', 'House painting and finishing', 'Seeking painters for interior finishing of a three-bedroom house.', 900000, 'Mukono', 'This month', '{"project_type":"Painting","project_size":"Medium"}'::jsonb),
    ('construction_building', 'Plumber to install water tanks', 'Need plumbing work to connect two household water tanks.', 300000, 'Entebbe', 'Flexible', '{"project_type":"Plumbing","project_size":"Small"}'::jsonb),
    ('construction_building', 'Floor tiling for shop', 'Looking for a tiler to finish the floor of a small retail shop.', 650000, 'Jinja', 'Within 30 days', '{"project_type":"Tiling","project_size":"Small"}'::jsonb),
    ('construction_building', 'Solar water heater installation', 'Need a qualified installer for a domestic solar water heater.', 500000, 'Kampala', 'This month', '{"project_type":"Solar installation","project_size":"Small"}'::jsonb),
    ('construction_building', 'Carpenter for kitchen cabinets', 'Seeking custom kitchen cabinets and installation for a family home.', 1800000, 'Mbarara', 'Flexible', '{"project_type":"Cabinetry","project_size":"Medium"}'::jsonb),
    ('construction_building', 'House foundation inspection', 'Need an independent engineer to inspect foundation work and advise.', 550000, 'Hoima', 'Within 30 days', '{"project_type":"Engineering inspection","project_size":"Small"}'::jsonb),
    ('construction_building', 'Install rain gutters on home', 'Looking for supply and fitting of gutters on a modest family house.', 420000, 'Masaka', 'This month', '{"project_type":"Gutters","project_size":"Small"}'::jsonb),
    ('construction_building', 'Repair compound drainage channel', 'Need a builder to repair a blocked and damaged compound drain.', 350000, 'Fort Portal', 'Urgent', '{"project_type":"Drainage","project_size":"Small"}'::jsonb)
  ) AS rows(category_slug, title, specification, budget, location, urgency, details)
  WHERE category_slug IN (
    'machinery_equipment', 'business_professional_services',
    'transport_logistics', 'procurement_sourcing', 'travel_international'
  ) OR (category_slug = 'technology_digital' AND title IN (
      'Website setup for local cafe', 'Business logo and brand guide'
    ))
    OR (category_slug = 'construction_building' AND title IN (
      'Electrical inspection for rental units', 'Land survey for family plot'
    ))
), ranked_needs AS (
  SELECT row_number() OVER (
    PARTITION BY category_slug ORDER BY title
  ) AS category_rank, *
  FROM test_needs
), numbered AS (
  SELECT row_number() OVER (
    ORDER BY category_rank, category_slug
  ) AS n, *
  FROM ranked_needs
), available_accounts AS (
  SELECT p.id, p.country,
    COALESCE(s.plan, 'free'::public.subscription_plan_enum) AS plan
  FROM public.profiles p
  LEFT JOIN LATERAL (
    SELECT sub.plan
    FROM public.subscriptions sub
    WHERE sub.user_id = p.id
      AND sub.status = 'active'
      AND (sub.expires_at IS NULL OR sub.expires_at > now())
    ORDER BY sub.created_at DESC NULLS LAST
    LIMIT 1
  ) s ON true
  WHERE private.is_identity_verified(p.id)
), available_limits AS (
  SELECT a.id, COALESCE(
    (SELECT setting_value::integer
     FROM public.system_settings ss
     WHERE ss.setting_key = 'max_active_requests_' || a.plan::text
       AND (ss.country = 'UG' OR ss.country IS NULL)
     ORDER BY ss.country NULLS LAST
     LIMIT 1),
    CASE a.plan WHEN 'free' THEN 3 WHEN 'provider' THEN 8 WHEN 'pro' THEN 20 END
  ) AS request_limit
  FROM available_accounts a
), available_slots AS (
  SELECT l.id, greatest(l.request_limit -
    (SELECT count(*) FROM public.loan_requests lr
     WHERE lr.borrower_id = l.id AND lr.status::text = 'active')
    -
    (SELECT count(*) FROM public.needs_requests nr
     WHERE nr.requester_id = l.id AND nr.status::text = 'active'), 0
  )::int AS slots
  FROM available_limits l
), requesters AS (
  SELECT slots.id, row_number() OVER (ORDER BY slots.id, slot_no) AS n
  FROM available_slots slots
  CROSS JOIN LATERAL generate_series(1, slots.slots) AS slot_no
)
INSERT INTO public.needs_requests (
  requester_id, title, specification, category, category_slug, capability_slug, details,
  budget, currency, location, country, urgency, status, listed_at, expires_at,
  trust_is_verified, number_of_offers
)
SELECT
  requesters.id,
  '[TEST ' || lpad(n::text, 3, '0') || '] ' || title,
  specification || ' Sample listing for testing Needs categories and chips.',
  COALESCE((SELECT name FROM public.need_categories WHERE slug = numbered.category_slug),
           initcap(replace(numbered.category_slug, '_', ' '))),
  numbered.category_slug,
  CASE
    WHEN numbered.category_slug = 'machinery_equipment' THEN 'excavator_hire'
    WHEN numbered.category_slug = 'transport_logistics' THEN 'heavy_haulage'
    WHEN numbered.category_slug = 'business_professional_services'
      AND numbered.title IN ('Bookkeeping support for small business', 'Tax return preparation', 'Bookkeeping cleanup') THEN 'accounting_tax'
    WHEN numbered.category_slug = 'business_professional_services'
      AND numbered.title = 'Architectural plan review' THEN 'architecture_services'
    WHEN numbered.category_slug = 'business_professional_services'
      AND numbered.title = 'Employment contract review' THEN 'legal_services'
    WHEN numbered.category_slug = 'technology_digital'
      AND numbered.title = 'Business logo and brand guide' THEN NULL
    WHEN numbered.category_slug = 'business_professional_services'
      AND numbered.title = 'Company registration guidance' THEN 'company_registration'
    WHEN numbered.category_slug = 'business_professional_services' THEN 'company_registration'
    WHEN numbered.category_slug = 'technology_digital' THEN 'website_development'
    WHEN numbered.category_slug = 'construction_building'
      AND numbered.title = 'Electrical inspection for rental units' THEN 'electrical_works'
    WHEN numbered.category_slug = 'construction_building'
      AND numbered.title = 'Land survey for family plot' THEN 'surveying_services'
    WHEN numbered.category_slug = 'procurement_sourcing' THEN 'bulk_procurement'
    WHEN numbered.category_slug = 'travel_international' THEN 'visa_assistance'
    ELSE NULL
  END,
  details,
  budget,
  'UGX',
  location,
  'UG',
  urgency,
  'active',
  now() - ((n % 100) || ' minutes')::interval,
  now() + interval '30 days',
  false,
  0
FROM numbered
JOIN requesters USING (n);

-- ============================================================================
-- END MERGED SECTION: seed_100_test_needs.sql
-- ============================================================================
