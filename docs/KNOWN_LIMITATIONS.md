# Known limitations (honest list)

* **Not production/commercial.** Learning/demo platform. GitHub Pages forbids commercial e-commerce hosting. No payment gateway, GST invoices, FSSAI/legal verification, refunds, or delivery-fee-by-distance.
* **Email.** Password reset and confirmation to ordinary users need custom SMTP (see SETUP.md). Default limit with custom SMTP is 30 emails/hour until you raise it.
* **Free-plan pause.** Supabase may pause an inactive Free project after ~7 days. The keep-alive workflow helps, no guarantee. No downloadable backups on Free.
* **Quotas.** 500 MB DB / 1 GB files / 5 GB egress. Egress is visible only in the Supabase dashboard. Usage meter shows DB and file storage.
* **Print file cleanup is manual** (Admin > Storage button) because deleting objects must use the Storage API. An automatic scheduled Edge Function is **not included** (untested here).
* **Product photos** are not implemented (bucket and policies exist; no upload UI). Text-only catalogue.
* **Single role per account**; one partner profile per owner. No multi-branch shops.
* **Realtime** is used for orders, delivery tasks, print orders and cart/wishlist; on free plan Realtime has connection/message limits.
* **Print pricing** is a manual quote set by the shop; the customer pays at the shop/rider in cash.
* **Rider "failed delivery"** logs an event and returns the order to admin; admin reassigns.
* **Blocked users** can still see their own data but cannot place orders or use partner/admin functions.
* **Not verified in the build sandbox:** the real `vite build` with real npm packages and Supabase's real Storage service were not available while this was written. SQL was tested on PostgreSQL 16 with stand-ins; TypeScript was checked against stub types. Run the checks in TESTING.md on your machine first.
