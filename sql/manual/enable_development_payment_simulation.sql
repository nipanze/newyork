-- Run in Supabase SQL Editor only for a dedicated development project.
-- A successful simulated payment can activate provider categories.
alter database postgres set app.payment_simulation_enabled = 'true';
