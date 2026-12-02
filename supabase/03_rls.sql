-- ============================================================================
-- EASY MART  |  03_rls.sql  |  Row Level Security + column privileges
-- Principle: deny by default. Table grants are minimal; writes to sensitive
-- columns happen only through the SECURITY DEFINER RPCs in 02_functions.sql.
-- ============================================================================

-- 1) Turn RLS on for EVERY table in public 
do $$ declare t text; begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- 2) Start from zero privileges for the API roles
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

-- ---------- service_areas / categories / settings (public reads) ----------------
grant select on public.service_areas, public.categories to anon, authenticated;
create policy areas_read   on public.service_areas for select to anon, authenticated using (is_active or private.is_staff());
create policy areas_admin  on public.service_areas for all    to authenticated using (private.is_admin()) with check (private.is_admin());
grant insert, update, delete on public.service_areas to authenticated;
create policy cat_read     on public.categories for select to anon, authenticated using (true);
create policy cat_admin    on public.categories for all    to authenticated using (private.is_admin()) with check (private.is_admin());
grant insert, update, delete on public.categories to authenticated;

grant select on public.settings to anon, authenticated;
grant insert, update, delete on public.settings to authenticated;
create policy settings_read  on public.settings for select to anon, authenticated using (is_public or private.is_staff());
create policy settings_admin on public.settings for all    to authenticated using (private.is_admin()) with check (private.is_admin());

-- ---------- profiles --------------------------------------------------------------
-- Users can read their own row; staff can read all. Users can edit ONLY name+phone (column grant).
-- role / status / email are not writable by any client.
grant select on public.profiles to authenticated;
grant update (full_name, phone) on public.profiles to authenticated;
create policy profiles_self_read   on public.profiles for select to authenticated using (id = auth.uid() or private.is_staff());
create policy profiles_self_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- ---------- addresses / cart / wishlist: strictly own rows --------------------------------
grant select, insert, update, delete on public.addresses to authenticated;
create policy addr_own on public.addresses for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select, insert, update, delete on public.cart_items to authenticated;
create policy cart_own on public.cart_items for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select, insert, delete on public.wishlist_items to authenticated;
create policy wish_own on public.wishlist_items for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- partner applications --------------------------------------------------------------
-- Created ONLY via apply_partner(); applicants and staff can read.
grant select on public.partner_applications to authenticated;
create policy apps_read on public.partner_applications for select to authenticated using (user_id = auth.uid() or private.is_staff());

-- ---------- partners (public-safe row) / partner_private -----------------------------------------
grant select on public.partners to anon, authenticated;
grant update (name, description, is_open) on public.partners to authenticated;
create policy partners_public on public.partners for select to anon, authenticated
  using (status = 'approved' or owner_id = auth.uid() or private.is_staff());
create policy partners_owner_update on public.partners for update to authenticated
  using (owner_id = auth.uid() and status = 'approved') with check (owner_id = auth.uid());

grant select on public.partner_private to authenticated;
grant update (phone, address) on public.partner_private to authenticated;
create policy ppriv_read   on public.partner_private for select to authenticated using (private.owns_partner(partner_id) or private.is_staff());
create policy ppriv_update on public.partner_private for update to authenticated using (private.owns_partner(partner_id)) with check (private.owns_partner(partner_id));

-- ---------- rider profiles ----------------------------------------------------------------------------
grant select on public.rider_profiles to authenticated;
grant update (is_available, vehicle, phone) on public.rider_profiles to authenticated;
create policy rider_read   on public.rider_profiles for select to authenticated using (user_id = auth.uid() or private.is_staff());
create policy rider_update on public.rider_profiles for update to authenticated using (user_id = auth.uid() and status = 'approved') with check (user_id = auth.uid());

-- ---------- products (grocery + menu) ---------------------------------------------------------------------
grant select on public.products to anon, authenticated;
grant insert (partner_id, category_id, name, description, unit, price_paise, mrp_paise, stock, is_veg, is_active, image_path),
      update (category_id, name, description, unit, price_paise, mrp_paise, stock, is_veg, is_active, image_path),
      delete on public.products to authenticated;
create policy products_public on public.products for select to anon, authenticated
  using ( (is_active and exists (select 1 from public.partners pa where pa.id = partner_id and pa.status = 'approved'))
          or private.owns_partner(partner_id) or private.is_staff() );
create policy products_owner_ins on public.products for insert to authenticated with check (private.owns_partner(partner_id));
create policy products_owner_upd on public.products for update to authenticated using (private.owns_partner(partner_id)) with check (private.owns_partner(partner_id));
create policy products_owner_del on public.products for delete to authenticated using (private.owns_partner(partner_id) or private.is_admin());
create policy products_admin_upd on public.products for update to authenticated using (private.is_admin()) with check (private.is_admin());

-- ---------- orders: READ-ONLY from the client; every change goes through RPCs ----------------------------------
grant select on public.orders, public.order_items, public.order_events to authenticated;
create policy orders_read on public.orders for select to authenticated
  using (customer_id = auth.uid() or private.owns_partner(partner_id) or private.is_staff());
create policy items_read on public.order_items for select to authenticated
  using (exists (select 1 from public.orders o where o.id = order_id
                 and (o.customer_id = auth.uid() or private.owns_partner(o.partner_id) or private.is_staff())));
create policy events_read on public.order_events for select to authenticated
  using (exists (select 1 from public.orders o where o.id = order_id
                 and (o.customer_id = auth.uid() or private.owns_partner(o.partner_id) or private.is_staff())));

-- shops/restaurants do NOT get order_contacts (customer phone/address)
grant select on public.order_contacts to authenticated;
create policy contacts_read on public.order_contacts for select to authenticated
  using (exists (select 1 from public.orders o where o.id = order_id and (o.customer_id = auth.uid() or private.is_staff())));

grant select on public.order_requests to authenticated;
create policy reqs_own on public.order_requests for select to authenticated using (customer_id = auth.uid());

grant select on public.status_transitions to authenticated;
create policy trans_read on public.status_transitions for select to authenticated using (true);

-- ---------- delivery tasks: rider sees only their own -------------------------------------------------------------
grant select on public.delivery_tasks to authenticated;
create policy tasks_read on public.delivery_tasks for select to authenticated
  using ((rider_id = auth.uid() and private.my_role() = 'rider') or private.is_staff());

-- ---------- print ----------------------------------------------------------------------------------------------------
grant select on public.print_orders, public.print_files to authenticated;
create policy po_read on public.print_orders for select to authenticated
  using (customer_id = auth.uid() or private.owns_partner(partner_id) or private.is_staff());
create policy pf_read on public.print_files for select to authenticated
  using (customer_id = auth.uid() or private.owns_partner(partner_id) or private.is_staff());

-- ---------- audit log: admin only -----------------------------------------------------------------------------------------
grant select on public.audit_log to authenticated;
create policy audit_admin on public.audit_log for select to authenticated using (private.is_admin());
