# Testing

## A. Database security tests (automated, plain Postgres)
```bash
supabase/tests/run.sh <pg-socket-dir-or-host> <port>
```
Needs a local PostgreSQL 16 where you can `create database`. It loads small stand-ins for Supabase's `auth`/`storage` schemas (`tests/00_supabase_stubs.sql`), then the real schema, then runs 99 checks (`rls_tests.sql`): role escalation, cross-customer reads, seller isolation, customer phone/address hidden from shops, rider isolation, print file privacy (customer / assigned shop / other shop / anon), idempotent checkout, stock restore, retention flow.
These run against plain Postgres, **not** the real Supabase Storage service, so also do the manual checks below on your real project.

## B. Frontend checks
```bash
cd web && npm install && npm run typecheck && npm run build
```

## C. Manual checklist on the real project (two browsers / two devices)
- [ ] Sign up, login, logout, password reset email arrives (needs custom SMTP)
- [ ] Add cart + wishlist on device A, they appear on device B
- [ ] Saved addresses sync across devices
- [ ] Place an order; double-click "Place order" creates only one order
- [ ] Shop sees the order live, cannot see customer phone/address
- [ ] Admin approves/rejects partner and rider applications; role changes only after approval
- [ ] Admin assigns rider; rider sees only that task; rider cannot open other pages' data
- [ ] Print upload: wrong file type and >20 MB rejected; customer can open own file; assigned shop can; another shop/customer cannot (try the signed URL in another account)
- [ ] Admin > Storage shows usage; "Delete expired print files" removes objects (check Dashboard > Storage)
- [ ] Try in the browser console: `supabase.from('profiles').update({role:'admin'})` -> must fail
- [ ] Security Advisor shows no RLS-disabled tables
