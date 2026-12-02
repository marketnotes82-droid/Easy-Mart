# Creating the first admin

1. Open the deployed (or local) site, go to **Account > Create account** and sign up with your own email and a strong password. Confirm the email if confirmation is on.
2. In Supabase Dashboard > SQL Editor run:
   ```sql
   select public.bootstrap_admin('your-email@example.com');
   ```
   It only works from the SQL Editor (database owner). The app's keys (anon/authenticated) are refused - this is tested.
3. Log out and in again. You now see **My portal** > `/admin`.

Notes
* Do not share the admin email/password. Use a unique password; enable MFA on your Supabase and GitHub accounts.
* Admin cannot be created from the website, from user metadata, or from any admin button. The "Make support" button only converts a normal customer to the narrower support role.
* To remove an admin: `update public.profiles set role='customer' where email='...';` in the SQL Editor.
