-- Cloud test-mode helper: mark all existing profiles as phone-verified.
-- FOR TESTING ONLY — do not run in production.
-- Run this in the Supabase SQL editor.

begin;

update public.profiles
set phone_verified_at = coalesce(phone_verified_at, now()),
    updated_at = now()
where phone_verified_at is null;

commit;
