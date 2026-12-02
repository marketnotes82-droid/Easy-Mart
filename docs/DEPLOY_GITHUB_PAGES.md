# Deploy to GitHub Pages

1. Create a GitHub repository (public or private) and push this folder to the `main` branch.
2. Repo **Settings > Pages > Source: GitHub Actions**.
3. Repo **Settings > Secrets and variables > Actions > Variables** (not secrets) add:
   * `VITE_SUPABASE_URL` - project URL
   * `VITE_SUPABASE_ANON_KEY` - publishable/anon key (public by design; protected by RLS)
   * `VITE_BASE_PATH` - `/<repo-name>/` for a project site, `/` for a custom domain
   * `SITE_URL` (optional) - `https://YOURNAME.github.io`, used for sitemap/canonical links
4. Push to `main` (or Actions > Deploy > Run workflow). The site appears at `https://YOURNAME.github.io/<repo-name>/`.
5. Put that URL in Supabase Authentication > URL Configuration (see SETUP.md step 3).
6. Optional: Actions > "Supabase keep-alive" runs twice a week.

Deep links (`/grocery`, `/orders/...`) work because the build copies `index.html` to `404.html`.

**Terms of use:** GitHub Pages is not allowed for running a commercial online business or e-commerce site. This project is a learning/demo, which is fine. If you ever launch for real, move the frontend to a host that permits commercial use (Cloudflare Pages, Netlify, Vercel...) - the code needs no change except `VITE_BASE_PATH`.

Search Console: after deploying, add the site as a property, submit `sitemap.xml`, and use URL Inspection on `/`. Do not expect ranking for a demo.
