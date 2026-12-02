-- ============================================================================
-- EASY MART  |  04_storage.sql  |  Buckets + storage.objects policies
-- print-files  : PRIVATE. path = {customer_uid}/{print_order_id}/{file}
-- product-images: public read (product photos only, no personal data)
-- NOTE: never delete from storage.objects with SQL. Use the Storage API (supabase.storage.from(..).remove()).
-- ============================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('print-files',    'print-files',    false, 20971520, array['application/pdf','image/jpeg','image/png','image/webp']),
  ('product-images', 'product-images', true,  2097152,  array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit,
                               allowed_mime_types = excluded.allowed_mime_types;

-- ---------- print-files (private) --------------------------------------------------------------------------
-- Upload: only into your own folder AND only for a print order of yours that is still 'placed'.
create policy "print upload own order" on storage.objects for insert to authenticated
  with check (
    bucket_id = 'print-files'
    and (storage.foldername(name))[1] = auth.uid()::text
    and private.owns_print_order(((storage.foldername(name))[2])::uuid)
  );

-- Read: the customer who owns it, the ASSIGNED print shop only, staff.
create policy "print read own or assigned" on storage.objects for select to authenticated
  using (bucket_id = 'print-files' and private.can_read_print_object(name));

-- Delete: owner (their own folder) or admin.  (Retention clean-up uses this via the Storage API.)
create policy "print delete own or admin" on storage.objects for delete to authenticated
  using (bucket_id = 'print-files'
         and ((storage.foldername(name))[1] = auth.uid()::text or private.is_admin()));

-- no UPDATE policy on print-files => objects are immutable (no overwrite / upsert)

-- ---------- product-images (public read; partners write only inside their own folder) -----------------------------
-- path = {partner_id}/{file}
create policy "product images public read" on storage.objects for select to anon, authenticated
  using (bucket_id = 'product-images');
create policy "product images partner write" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-images' and private.owns_partner(((storage.foldername(name))[1])::uuid));
create policy "product images partner delete" on storage.objects for delete to authenticated
  using (bucket_id = 'product-images' and (private.owns_partner(((storage.foldername(name))[1])::uuid) or private.is_admin()));
