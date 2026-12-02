-- ============================================================================
-- EASY MART  |  06_bootstrap_admin.sql  |  Create the FIRST admin (run once, by YOU)
-- 1. Open the deployed site, go to /account/signup and sign up with YOUR email + a strong password.
-- 2. Confirm the email (needs custom SMTP, or add yourself as a team member in your Supabase org).
-- 3. Paste your email below and run this in Supabase Dashboard > SQL Editor.
-- There is NO public admin signup. The function refuses to run from the app (anon/authenticated keys).
-- ============================================================================
select public.bootstrap_admin('your-email@example.com');   -- <-- replace with your own email
