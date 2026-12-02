# Security checklist

| Item | How it is handled |
|---|---|
| RLS on every table | 03_rls.sql enables RLS on all `public` tables; zero default grants to anon/authenticated |
| Roles never client-supplied | Sign-up trigger always creates `customer`; `profiles.role/status` not writable (column grants) |
| Partner/rider roles | Only via `review_application()` (admin check inside) |
| Admin creation | `bootstrap_admin()` only from SQL Editor; refused for app keys (tested) |
| service_role key | Never used by the app; not in repo/ZIP; only the public key is configured |
| Prices, totals, stock | Computed in `place_order()` on the server under row locks; client values ignored |
| Status changes | Only through `set_order_status()` with a data-driven transition table; direct UPDATE on orders is denied |
| Duplicate orders | Idempotency key per checkout; hourly order cap per customer |
| Customer privacy | Delivery phone/address in `order_contacts`, readable only by the customer and staff; riders get a snapshot on their own task |
| Seller isolation | Policies use `private.owns_partner()`; sellers cannot edit other shops or change their own status |
| Print files | Private bucket; upload only to your own folder for your own open print order; read by owner, assigned shop, staff; no UPDATE policy (immutable); size/type limits at bucket and in RPC |
| Storage deletes | Always through the Storage API (never SQL); DB rows are marked deleted only when the object is really gone |
| Audit | Role/status/partner/settings/area changes logged to `audit_log` (admin-only) |
| Frontend | No `dangerouslySetInnerHTML`; React escapes output; signed URLs expire in 60 s |
| Secrets | `.gitignore` excludes `.env*`; only `.env.example` is shipped |

Before sharing publicly: confirm email ON with custom SMTP, enable CAPTCHA, enable MFA on Supabase/GitHub accounts, review Security Advisor.
