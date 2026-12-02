# Setup (about 30 minutes, no payment needed)

## 1. Create the Supabase project (free)
1. Sign up at supabase.com, create an organisation and a **Free** project. Pick the region closest to India. Do not add a card or upgrade.
2. Project Settings > API: copy the **Project URL** and the **publishable (anon) key**. Never copy or use the `service_role` / secret key anywhere in this project.

## 2. Create the database
Supabase Dashboard > SQL Editor > New query. Either:
* paste `supabase/all_in_one.sql` and Run, **or**
* run `01_schema.sql`, `02_functions.sql`, `03_rls.sql`, `04_storage.sql`, `05_seed.sql` in that order.

Run it once on an empty project. If it errors, fix the error before continuing (re-running on a half-created schema will fail with "already exists").

Then check Dashboard > Storage: buckets `print-files` (private) and `product-images` should exist. Dashboard > Database > Security Advisor should show no "RLS disabled" warnings.

## 3. Authentication settings
Authentication > URL Configuration:
* **Site URL**: your GitHub Pages URL, e.g. `https://YOURNAME.github.io/Easy-Mart-Platform/`
* **Redirect URLs**: add the same URL with `/**` at the end, and `http://localhost:5173/**` for local dev.

**Email (important).** The built-in Supabase email service only sends to members of *your* Supabase organisation and is rate limited, so ordinary customers will not receive confirmation or password-reset emails. Choose one:
* **Recommended:** Authentication > Emails > SMTP Settings, set up a free SMTP provider (for example Brevo or Resend free tier). Supabase then limits you to 30 emails/hour by default.
* **Only for solo testing:** invite your own test accounts as org team members, or temporarily turn off "Confirm email". Turning it off lets anyone sign up with an email they do not own. Turn it back on before sharing the site with others.

Enable password length >= 8 (Authentication > Sign In / Providers > Email). Optional but good: enable CAPTCHA (Authentication > Attack Protection).

## 4. Run locally
```bash
cd web
cp ../.env.example .env.local      # fill VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY, set VITE_BASE_PATH=/
npm install
npm run dev                        # http://localhost:5173
```

## 5. Make yourself admin
See `ADMIN_BOOTSTRAP.md`. There is no public admin signup.

## 6. Deploy
See `DEPLOY_GITHUB_PAGES.md`.

## 7. First walkthrough
1. Sign up a second test account, open **Become a partner**, apply as a shop. Approve it from `/admin` > Applications.
2. Log in as that shop, open `/partner`, add products with stock.
3. As a customer: browse Grocery, add to cart, place an order. Watch the shop get it live; accept > ready.
4. Apply a third account as rider, approve, assign it to the order from Admin > Orders; the rider marks picked up > delivered.
5. Print & Photo: apply a print shop, then upload a PDF as a customer; only you and that shop can open it.

## Free-plan limits to remember
500 MB database, 1 GB file storage, 50 MB per file (this app caps print files at 20 MB), 5 GB egress. The Admin > Storage tab shows database and file usage. Free projects are paused after about 7 days of low activity (restore from the dashboard; data is kept). The optional `keepalive.yml` workflow helps but is not a guarantee. Free projects have no downloadable backups: export anything you care about.
