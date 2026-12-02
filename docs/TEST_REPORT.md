# Test report

Date: 2026-12-02

## Database / RLS (PostgreSQL 16, Supabase stand-ins) - 99 of 99 checks PASSED
Run: `supabase/tests/run.sh`. Covers: sign-up role injection, bootstrap_admin lockout, profile escalation, partner onboarding, cross-seller/cross-customer isolation, customer contact privacy from shops, server-side pricing, idempotent checkout, oversell protection, stock restore on cancel, status machine, rider isolation + delivery flow, print upload/read isolation (owner / assigned shop / other shop / anon), immutability, retention clock + cleanup flow, admin usage meter, blocked users, audit log.
`supabase/all_in_one.sql` also loads cleanly and is identical to files 01..05.

Bugs found and fixed by these tests: variable/column name clash in `set_order_status`; missing EXECUTE for anon on policy helper functions (public catalogue browsing).

## Frontend
* TypeScript type-check with stub declarations for react / supabase-js / lucide: 0 errors (stub-based, so weaker than the real check).
* esbuild bundle of the full app resolves all imports: OK. Post-build script (404.html, route shells, sitemap, robots) tested on a sample dist: OK.
* Secrets scan: no keys or tokens in the project.

## NOT verified (no network in the build sandbox)
* Real `npm install` and `vite build`, real React types.
* Behaviour against a live Supabase project (Auth emails, Storage service, Realtime, GitHub Pages deployment).
* Browser UI was not clicked through. Run docs/TESTING.md section C on your project before relying on any flow.
