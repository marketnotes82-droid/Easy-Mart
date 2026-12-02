# Easy Mart

Hyperlocal grocery, food and Print & Photo ordering for **PIN 847401** (Andhra, Dakhjari, Palar, Thadhi).
A learning / demonstration / future-business-preparation project. It is **not** a launched business: cash on delivery only, no payment gateway, no invented legal or tax details.

* Frontend: React + Vite + TypeScript (`web/`), hosted on **GitHub Pages**
* Backend: **Supabase Free Plan** - Auth, PostgreSQL (RLS), Storage (private bucket), Realtime (`supabase/`)
* No Firebase, no paid service, no LocalStorage database. Cart, wishlist, addresses and orders live in Supabase and sync across devices.

## What is in the box
| Area | Folder / file |
|---|---|
| Source code | `web/src` |
| Database schema, functions, RLS, storage policies, seed | `supabase/01..05_*.sql` (or `supabase/all_in_one.sql`) |
| First admin bootstrap | `supabase/06_bootstrap_admin.sql`, `docs/ADMIN_BOOTSTRAP.md` |
| Security tests (99 checks) | `supabase/tests/` |
| Setup / deploy / testing guides | `docs/SETUP.md`, `docs/DEPLOY_GITHUB_PAGES.md`, `docs/TESTING.md` |
| Security checklist, policies, limitations | `docs/SECURITY_CHECKLIST.md`, `docs/POLICIES.md`, `docs/KNOWN_LIMITATIONS.md` |
| CI | `.github/workflows/deploy.yml`, `keepalive.yml` |
| Env template | `.env.example` |

Start with **docs/SETUP.md**.

## Portals (all in one app, role-gated by the database)
Customer (`/`), Seller & Restaurant & Print shop (`/partner`), Rider (`/rider`), Admin & Support (`/admin`).
Roles are never chosen by users: everyone signs up as a customer; admins approve partner/rider applications.
