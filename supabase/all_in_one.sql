-- EASY MART all-in-one (= 01..05 in order). Paste into Supabase SQL Editor and run ONCE on an empty project. Run 06 later.

-- >>>>>>>> 01_schema.sql
-- ============================================================================
-- EASY MART  |  01_schema.sql  |  Tables, constraints, indexes, triggers
-- Run in Supabase SQL Editor (or `psql`) FIRST. Safe to re-run on an empty project.
-- Money is stored in paise (integer). Roles are NEVER client-supplied.
-- ============================================================================
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, anon;

-- ---------- service areas ----------------------------------------------------
create table public.service_areas (
  id          bigint generated always as identity primary key,
  pin_code    text not null check (pin_code ~ '^[0-9]{6}$'),
  area_name   text not null,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  unique (pin_code, area_name)
);

-- ---------- profiles (1:1 with auth.users) ------------------------------------
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  email       text,
  full_name   text check (char_length(full_name) <= 80),
  phone       text check (phone is null or phone ~ '^[0-9+ -]{8,15}$'),
  role        text not null default 'customer'
              check (role in ('customer','seller','restaurant','print_shop','rider','support','admin')),
  status      text not null default 'active' check (status in ('active','blocked')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.addresses (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  label       text not null default 'Home' check (char_length(label) <= 30),
  recipient   text not null check (char_length(recipient) between 1 and 80),
  phone       text not null check (phone ~ '^[0-9+ -]{8,15}$'),
  line1       text not null check (char_length(line1) between 3 and 200),
  landmark    text check (char_length(landmark) <= 120),
  area_name   text,
  pin_code    text not null check (pin_code ~ '^[0-9]{6}$'),
  is_default  boolean not null default false,
  created_at  timestamptz not null default now()
);
create index on public.addresses(user_id);
-- at most 10 addresses per user (abuse / quota guard)
create or replace function private.limit_addresses() returns trigger language plpgsql as $$
begin
  if (select count(*) from public.addresses where user_id = new.user_id) >= 10 then
    raise exception 'Maximum 10 saved addresses allowed' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger trg_limit_addresses before insert on public.addresses
  for each row execute function private.limit_addresses();

-- ---------- partner onboarding -------------------------------------------------
create table public.partner_applications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  kind        text not null check (kind in ('shop','restaurant','print_shop','rider')),
  business_name text not null check (char_length(business_name) between 2 and 100),
  phone       text not null check (phone ~ '^[0-9+ -]{8,15}$'),
  address     text not null check (char_length(address) between 3 and 250),
  area_name   text,
  pin_code    text not null check (pin_code ~ '^[0-9]{6}$'),
  details     text check (char_length(details) <= 1000),   -- free text; no document numbers are invented or required
  status      text not null default 'pending' check (status in ('pending','approved','rejected')),
  review_note text,
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at  timestamptz not null default now()
);
create unique index one_pending_application_per_user
  on public.partner_applications(user_id) where status = 'pending';

-- Public-safe partner row (name/kind/area only). Contact details live in partner_private.
create table public.partners (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null unique references public.profiles(id) on delete cascade,
  kind        text not null check (kind in ('shop','restaurant','print_shop')),
  name        text not null check (char_length(name) between 2 and 100),
  description text check (char_length(description) <= 500),
  area_name   text,
  pin_code    text not null check (pin_code ~ '^[0-9]{6}$'),
  is_open     boolean not null default true,
  status      text not null default 'approved' check (status in ('approved','suspended')),
  created_at  timestamptz not null default now()
);
create index on public.partners(kind, status);

create table public.partner_private (
  partner_id  uuid primary key references public.partners(id) on delete cascade,
  phone       text not null,
  address     text not null
);

create table public.rider_profiles (
  user_id     uuid primary key references public.profiles(id) on delete cascade,
  vehicle     text check (char_length(vehicle) <= 60),
  phone       text not null,
  status      text not null default 'approved' check (status in ('approved','suspended')),
  is_available boolean not null default true,
  created_at  timestamptz not null default now()
);

-- ---------- catalogue -----------------------------------------------------------
create table public.categories (
  id          bigint generated always as identity primary key,
  kind        text not null check (kind in ('grocery','food','print')),
  name        text not null,
  sort_order  int not null default 0,
  unique (kind, name)
);

-- One table for grocery products AND restaurant menu items (partner.kind tells which).
create table public.products (
  id          uuid primary key default gen_random_uuid(),
  partner_id  uuid not null references public.partners(id) on delete cascade,
  category_id bigint references public.categories(id) on delete set null,
  name        text not null check (char_length(name) between 2 and 120),
  description text check (char_length(description) <= 500),
  unit        text check (char_length(unit) <= 30),                -- "1 kg", "plate" ...
  price_paise integer not null check (price_paise >= 0 and price_paise <= 10000000),
  mrp_paise   integer check (mrp_paise is null or mrp_paise >= price_paise),
  stock       integer check (stock is null or stock >= 0),        -- NULL = not tracked (food)
  is_veg      boolean,                                            -- food only
  is_active   boolean not null default true,
  image_path  text,                                               -- optional, in public 'product-images' bucket
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index on public.products(partner_id);
create index on public.products(category_id);
create index products_name_idx on public.products using gin (to_tsvector('simple', name));

-- ---------- cart + wishlist (cloud synced) -----------------------------------------
create table public.cart_items (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  product_id  uuid not null references public.products(id) on delete cascade,
  qty         integer not null check (qty between 1 and 50),
  updated_at  timestamptz not null default now(),
  primary key (user_id, product_id)
);
create table public.wishlist_items (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  product_id  uuid not null references public.products(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (user_id, product_id)
);

-- ---------- orders ---------------------------------------------------------------------
create sequence public.order_code_seq start 1001;

create table public.orders (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique default ('EM-' || nextval('public.order_code_seq')),
  customer_id uuid not null references public.profiles(id),
  partner_id  uuid not null references public.partners(id),
  kind        text not null check (kind in ('grocery','food','print')),
  status      text not null default 'placed'
              check (status in ('placed','accepted','preparing','ready','out_for_delivery','delivered','cancelled','rejected')),
  subtotal_paise     integer not null check (subtotal_paise >= 0),
  delivery_fee_paise integer not null default 0 check (delivery_fee_paise >= 0),
  total_paise        integer not null check (total_paise >= 0),
  payment_method     text not null default 'cod' check (payment_method in ('cod')),
  payment_status     text not null default 'pending' check (payment_status in ('pending','paid')),
  note        text check (char_length(note) <= 300),
  placed_at   timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  closed_at   timestamptz
);
create index on public.orders(customer_id, placed_at desc);
create index on public.orders(partner_id, placed_at desc);
create index on public.orders(status);

create table public.order_items (
  id          uuid primary key default gen_random_uuid(),
  order_id    uuid not null references public.orders(id) on delete cascade,
  product_id  uuid references public.products(id) on delete set null,
  name        text not null,                 -- snapshot
  unit        text,
  price_paise integer not null,              -- snapshot, set by server
  qty         integer not null check (qty > 0)
);
create index on public.order_items(order_id);

-- Delivery contact is separate so shops/restaurants never see customer phone/address.
create table public.order_contacts (
  order_id    uuid primary key references public.orders(id) on delete cascade,
  name        text not null,
  phone       text not null,
  address     text not null,
  landmark    text,
  area_name   text,
  pin_code    text not null
);

create table public.order_events (
  id          bigint generated always as identity primary key,
  order_id    uuid not null references public.orders(id) on delete cascade,
  status      text not null,
  actor_id    uuid,
  actor_role  text,
  note        text,
  created_at  timestamptz not null default now()
);
create index on public.order_events(order_id, created_at);

-- idempotent checkout: same key -> same result, no duplicate orders
create table public.order_requests (
  customer_id uuid not null references public.profiles(id) on delete cascade,
  idem_key    text not null check (char_length(idem_key) between 8 and 80),
  order_ids   uuid[] not null,
  created_at  timestamptz not null default now(),
  primary key (customer_id, idem_key)
);

-- data-driven status machine
create table public.status_transitions (
  from_status text not null,
  to_status   text not null,
  actor       text not null check (actor in ('customer','partner','admin','rider')),
  primary key (from_status, to_status, actor)
);

-- ---------- delivery (rider sees ONLY this table) -----------------------------------------
create table public.delivery_tasks (
  id          uuid primary key default gen_random_uuid(),
  order_id    uuid not null unique references public.orders(id) on delete cascade,
  rider_id    uuid not null references public.profiles(id),
  status      text not null default 'assigned'
              check (status in ('assigned','picked_up','delivered','failed')),
  order_code  text not null,
  pickup_name text not null,
  pickup_address text,
  drop_name   text not null,
  drop_phone  text not null,
  drop_address text not null,
  drop_landmark text,
  collect_paise integer not null default 0,
  assigned_by uuid references public.profiles(id),
  assigned_at timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index on public.delivery_tasks(rider_id, status);

-- ---------- print & photo ---------------------------------------------------------------------
create table public.print_orders (
  id          uuid primary key default gen_random_uuid(),
  order_id    uuid unique references public.orders(id) on delete cascade,
  customer_id uuid not null references public.profiles(id),
  partner_id  uuid not null references public.partners(id),
  service     text not null check (service in ('document','photo','poster','other')),
  paper_size  text not null check (paper_size in ('A4','A3','4x6','5x7','8x10','other')),
  color       boolean not null default false,
  sides       text not null default 'single' check (sides in ('single','double')),
  copies      integer not null default 1 check (copies between 1 and 500),
  instructions text check (char_length(instructions) <= 500),
  price_paise integer not null default 0 check (price_paise >= 0), -- set by shop after review
  created_at  timestamptz not null default now()
);
create index on public.print_orders(customer_id);
create index on public.print_orders(partner_id);

create table public.print_files (
  id          uuid primary key default gen_random_uuid(),
  print_order_id uuid not null references public.print_orders(id) on delete cascade,
  customer_id uuid not null references public.profiles(id),
  partner_id  uuid not null references public.partners(id),
  storage_path text not null unique,
  original_name text not null check (char_length(original_name) <= 200),
  mime_type   text not null,
  size_bytes  bigint not null check (size_bytes > 0),
  delete_after timestamptz,          -- set when the order closes; see settings.print_retention_days
  deleted_at  timestamptz,
  created_at  timestamptz not null default now()
);
create index on public.print_files(print_order_id);
create index on public.print_files(partner_id) where deleted_at is null;
create index on public.print_files(delete_after) where deleted_at is null;

-- ---------- settings, audit ----------------------------------------------------------------------
create table public.settings (
  key         text primary key,
  value       jsonb not null,
  is_public   boolean not null default false,
  description text,
  updated_at  timestamptz not null default now()
);

create table public.audit_log (
  id          bigint generated always as identity primary key,
  actor_id    uuid,
  action      text not null,
  table_name  text,
  row_key     text,
  old_data    jsonb,
  new_data    jsonb,
  created_at  timestamptz not null default now()
);
create index on public.audit_log(created_at desc);

-- ---------- generic triggers -----------------------------------------------------------------------
create or replace function private.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
create trigger trg_touch_profiles before update on public.profiles for each row execute function private.touch_updated_at();
create trigger trg_touch_products before update on public.products for each row execute function private.touch_updated_at();
create trigger trg_touch_cart before update on public.cart_items for each row execute function private.touch_updated_at();
create trigger trg_touch_orders before update on public.orders for each row execute function private.touch_updated_at();

-- audit: role/status changes, partner status, settings
create or replace function private.audit_row() returns trigger language plpgsql security definer set search_path = public as $$
declare k text;
begin
  k := coalesce((to_jsonb(coalesce(new, old))->>'id'), (to_jsonb(coalesce(new, old))->>'key'), (to_jsonb(coalesce(new, old))->>'user_id'));
  insert into public.audit_log(actor_id, action, table_name, row_key, old_data, new_data)
  values (auth.uid(), tg_op, tg_table_name, k,
          case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) end,
          case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) end);
  return coalesce(new, old);
end $$;
create trigger trg_audit_profiles after update of role, status on public.profiles for each row execute function private.audit_row();
create trigger trg_audit_partners after insert or update or delete on public.partners for each row execute function private.audit_row();
create trigger trg_audit_settings after insert or update or delete on public.settings for each row execute function private.audit_row();
create trigger trg_audit_apps after update on public.partner_applications for each row execute function private.audit_row();
create trigger trg_audit_areas after insert or update or delete on public.service_areas for each row execute function private.audit_row();

-- ---------- signup trigger: ALWAYS creates a 'customer' ---------------------------------------------
-- Whatever the client puts in user_metadata (e.g. {"role":"admin"}) is ignored.
create or replace function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles(id, email, full_name, role)
  values (new.id, new.email,
          nullif(left(coalesce(new.raw_user_meta_data->>'full_name',''), 80), ''),
          'customer');
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- ---------- realtime publication (RLS still applies to every event) --------------------------------
alter publication supabase_realtime add table public.orders, public.delivery_tasks, public.order_events, public.print_orders, public.cart_items, public.wishlist_items;

-- >>>>>>>> 02_functions.sql
-- ============================================================================
-- EASY MART  |  02_functions.sql  |  Helpers + SECURITY DEFINER RPCs
-- All privileged work happens here, never in the browser.
-- ============================================================================

-- ---------- helpers (used inside RLS policies) ------------------------------------------------------
create or replace function private.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid() and status = 'active'
$$;
create or replace function private.is_admin()   returns boolean language sql stable security definer set search_path = public as
$$ select coalesce(private.my_role() = 'admin', false) $$;
create or replace function private.is_staff()   returns boolean language sql stable security definer set search_path = public as
$$ select coalesce(private.my_role() in ('admin','support'), false) $$;
create or replace function private.owns_partner(pid uuid) returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from public.partners p where p.id = pid and p.owner_id = auth.uid() and p.status = 'approved')
          and private.my_role() is not null $$;
create or replace function private.owns_print_order(poid uuid) returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from public.print_orders o join public.orders ord on ord.id = o.order_id
                  where o.id = poid and o.customer_id = auth.uid() and ord.status = 'placed') $$;
create or replace function private.can_read_print_object(obj text) returns boolean language sql stable security definer set search_path = public as $$
  select private.is_staff()
      or exists (select 1 from public.print_files f where f.storage_path = obj and f.deleted_at is null and f.customer_id = auth.uid())
      or exists (select 1 from public.print_files f join public.partners p on p.id = f.partner_id
                 where f.storage_path = obj and f.deleted_at is null and p.owner_id = auth.uid() and p.status = 'approved')
$$;
create or replace function private.setting_int(k text, dflt int) returns int language sql stable security definer set search_path = public as
$$ select coalesce((select (value #>> '{}')::int from public.settings where key = k), dflt) $$;

-- an explicit lock-down: no client can call the helpers except via policies
revoke execute on all functions in schema private from public, anon;
grant execute on all functions in schema private to authenticated;
-- anon browses public tables whose policies call these; for anon they always evaluate to false/null
grant execute on function private.setting_int(text,int), private.my_role(), private.is_staff(), private.is_admin(), private.owns_partner(uuid) to anon;

-- ---------- partner onboarding --------------------------------------------------------------------------
create or replace function public.apply_partner(p_kind text, p_business_name text, p_phone text,
  p_address text, p_area text, p_pin text, p_details text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); r text; app uuid;
begin
  if uid is null then raise exception 'Login required' using errcode = '28000'; end if;
  select role into r from public.profiles where id = uid and status = 'active';
  if r is null then raise exception 'Account not active'; end if;
  if r <> 'customer' then raise exception 'This account already has a role (%)', r; end if;
  if p_kind not in ('shop','restaurant','print_shop','rider') then raise exception 'Invalid kind'; end if;
  insert into public.partner_applications(user_id, kind, business_name, phone, address, area_name, pin_code, details)
  values (uid, p_kind, trim(p_business_name), trim(p_phone), trim(p_address), nullif(trim(p_area),''), trim(p_pin), nullif(trim(p_details),''))
  returning id into app;
  return app;
end $$;

create or replace function public.review_application(p_app uuid, p_approve boolean, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare a public.partner_applications; pid uuid; newrole text;
begin
  if not private.is_admin() then raise exception 'Admin only' using errcode = '42501'; end if;
  select * into a from public.partner_applications where id = p_app for update;
  if not found then raise exception 'Application not found'; end if;
  if a.status <> 'pending' then raise exception 'Already reviewed'; end if;
  if p_approve then
    newrole := case a.kind when 'shop' then 'seller' when 'restaurant' then 'restaurant'
                            when 'print_shop' then 'print_shop' else 'rider' end;
    if (select role from public.profiles where id = a.user_id) <> 'customer' then
      raise exception 'User already has a privileged role';
    end if;
    if a.kind = 'rider' then
      insert into public.rider_profiles(user_id, vehicle, phone) values (a.user_id, a.details, a.phone);
    else
      insert into public.partners(owner_id, kind, name, area_name, pin_code)
      values (a.user_id, a.kind, a.business_name, a.area_name, a.pin_code) returning id into pid;
      insert into public.partner_private(partner_id, phone, address) values (pid, a.phone, a.address);
    end if;
    update public.profiles set role = newrole where id = a.user_id;
  end if;
  update public.partner_applications
     set status = case when p_approve then 'approved' else 'rejected' end,
         review_note = left(p_note, 300), reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_app;
end $$;

create or replace function public.admin_set_partner_status(p_partner uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not private.is_admin() then raise exception 'Admin only' using errcode = '42501'; end if;
  if p_status not in ('approved','suspended') then raise exception 'Invalid status'; end if;
  update public.partners set status = p_status where id = p_partner;
end $$;

create or replace function public.admin_set_rider_status(p_rider uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not private.is_admin() then raise exception 'Admin only' using errcode = '42501'; end if;
  if p_status not in ('approved','suspended') then raise exception 'Invalid status'; end if;
  update public.rider_profiles set status = p_status where user_id = p_rider;
end $$;

create or replace function public.admin_set_user_status(p_user uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not private.is_admin() then raise exception 'Admin only' using errcode = '42501'; end if;
  if p_status not in ('active','blocked') then raise exception 'Invalid status'; end if;
  if p_user = auth.uid() then raise exception 'You cannot block yourself'; end if;
  if (select role from public.profiles where id = p_user) = 'admin' then raise exception 'Cannot change an admin here'; end if;
  update public.profiles set status = p_status where id = p_user;
end $$;

create or replace function public.admin_set_support(p_email text, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
declare t public.profiles;
begin
  if not private.is_admin() then raise exception 'Admin only' using errcode = '42501'; end if;
  select * into t from public.profiles where lower(email) = lower(p_email);
  if not found then raise exception 'No user with that email (they must sign up first)'; end if;
  if t.role not in ('customer','support') then raise exception 'User has role %, cannot change', t.role; end if;
  update public.profiles set role = case when p_on then 'support' else 'customer' end where id = t.id;
end $$;

-- ---------- ordering ---------------------------------------------------------------------------------------
create or replace function public.place_order(p_idem_key text, p_name text, p_phone text, p_address text,
  p_landmark text, p_pin text, p_note text default null) returns uuid[]
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid(); prof public.profiles; existing uuid[]; ids uuid[] := '{}';
  rec record; oid uuid; sub int; fee int; fee_base int; free_above int; min_order int; recent int;
  area text;
begin
  if uid is null then raise exception 'Login required' using errcode = '28000'; end if;
  select * into prof from public.profiles where id = uid;
  if prof.status <> 'active' then raise exception 'Account blocked'; end if;
  if prof.role <> 'customer' then raise exception 'Only customer accounts can place orders'; end if;

  -- idempotency: same key => same orders back
  select order_ids into existing from public.order_requests where customer_id = uid and idem_key = p_idem_key;
  if found then return existing; end if;

  select area_name into area from public.service_areas where pin_code = trim(p_pin) and is_active limit 1;
  if area is null then raise exception 'We do not deliver to PIN % yet', p_pin; end if;
  if coalesce(trim(p_name),'') = '' or coalesce(trim(p_address),'') = '' or p_phone !~ '^[0-9+ -]{8,15}$' then
    raise exception 'Name, phone and address are required';
  end if;

  select count(*) into recent from public.orders where customer_id = uid and placed_at > now() - interval '1 hour';
  if recent >= private.setting_int('max_orders_per_hour', 10) then raise exception 'Too many orders in the last hour. Please try later.'; end if;

  fee_base   := private.setting_int('delivery_fee_paise', 2000);
  free_above := private.setting_int('free_delivery_above_paise', 49900);
  min_order  := private.setting_int('min_order_paise', 0);

  -- lock the product rows we are about to price/stock-check (prevents oversell)
  perform 1 from public.products pr join public.cart_items c on c.product_id = pr.id where c.user_id = uid for update of pr;
  if not exists (select 1 from public.cart_items where user_id = uid) then raise exception 'Cart is empty'; end if;

  if exists (
    select 1 from public.cart_items c join public.products pr on pr.id = c.product_id join public.partners pa on pa.id = pr.partner_id
    where c.user_id = uid and (not pr.is_active or pa.status <> 'approved' or not pa.is_open or pa.kind = 'print_shop'
          or (pr.stock is not null and pr.stock < c.qty))
  ) then raise exception 'Some cart items are unavailable or out of stock. Please review your cart.'; end if;

  for rec in
    select pa.id as partner_id, pa.kind as pkind
    from public.cart_items c join public.products pr on pr.id = c.product_id join public.partners pa on pa.id = pr.partner_id
    where c.user_id = uid group by pa.id, pa.kind
  loop
    select sum(pr.price_paise * c.qty) into sub
      from public.cart_items c join public.products pr on pr.id = c.product_id
     where c.user_id = uid and pr.partner_id = rec.partner_id;
    if sub < min_order then raise exception 'Minimum order per shop is Rs %', min_order/100; end if;
    fee := case when sub >= free_above then 0 else fee_base end;

    insert into public.orders(customer_id, partner_id, kind, subtotal_paise, delivery_fee_paise, total_paise, note)
    values (uid, rec.partner_id, case rec.pkind when 'restaurant' then 'food' else 'grocery' end, sub, fee, sub + fee, left(p_note,300))
    returning id into oid;

    insert into public.order_items(order_id, product_id, name, unit, price_paise, qty)
    select oid, pr.id, pr.name, pr.unit, pr.price_paise, c.qty
      from public.cart_items c join public.products pr on pr.id = c.product_id
     where c.user_id = uid and pr.partner_id = rec.partner_id;

    update public.products pr set stock = pr.stock - c.qty
      from public.cart_items c where c.product_id = pr.id and c.user_id = uid and pr.partner_id = rec.partner_id and pr.stock is not null;

    insert into public.order_contacts(order_id, name, phone, address, landmark, area_name, pin_code)
    values (oid, trim(p_name), trim(p_phone), trim(p_address), nullif(trim(p_landmark),''), area, trim(p_pin));

    insert into public.order_events(order_id, status, actor_id, actor_role) values (oid, 'placed', uid, 'customer');
    ids := ids || oid;
  end loop;

  delete from public.cart_items where user_id = uid;
  insert into public.order_requests(customer_id, idem_key, order_ids) values (uid, p_idem_key, ids);
  return ids;
end $$;

-- internal: apply a status change (no actor check). Never exposed to clients.
create or replace function private.apply_status(p_order uuid, p_to text, p_actor uuid, p_role text, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders; ret int;
begin
  select * into o from public.orders where id = p_order for update;
  update public.orders set status = p_to,
         closed_at = case when p_to in ('delivered','cancelled','rejected') then now() else closed_at end,
         payment_status = case when p_to = 'delivered' then 'paid' else payment_status end
   where id = p_order;
  insert into public.order_events(order_id, status, actor_id, actor_role, note) values (p_order, p_to, p_actor, p_role, left(p_note,300));
  -- give stock back on cancel/reject
  if p_to in ('cancelled','rejected') and o.status not in ('cancelled','rejected') then
    update public.products pr set stock = pr.stock + oi.qty
      from public.order_items oi where oi.order_id = p_order and oi.product_id = pr.id and pr.stock is not null;
  end if;
  -- print retention clock starts when the order is closed
  if p_to in ('delivered','cancelled','rejected') then
    ret := private.setting_int('print_retention_days', 7);
    update public.print_files f set delete_after = now() + make_interval(days => ret)
      from public.print_orders po where po.order_id = p_order and f.print_order_id = po.id and f.deleted_at is null;
  end if;
end $$;
revoke execute on function private.apply_status(uuid,text,uuid,text,text) from authenticated, anon, public;

create or replace function public.set_order_status(p_order uuid, p_to text, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare o public.orders; uid uuid := auth.uid(); r text := private.my_role(); v_actor text; has_task boolean;
begin
  if uid is null or r is null then raise exception 'Login required' using errcode = '28000'; end if;
  select * into o from public.orders where id = p_order;
  if not found then raise exception 'Order not found'; end if;
  if r = 'admin' or (r = 'support' and p_to = 'cancelled') then v_actor := 'admin';
  elsif r in ('seller','restaurant','print_shop') and private.owns_partner(o.partner_id) then v_actor := 'partner';
  elsif r = 'customer' and o.customer_id = uid then v_actor := 'customer';
  else raise exception 'Not allowed' using errcode = '42501'; end if;
  if not exists (select 1 from public.status_transitions where from_status = o.status and to_status = p_to and status_transitions.actor = v_actor) then
    raise exception 'Cannot move order from % to % as %', o.status, p_to, v_actor;
  end if;
  if v_actor = 'partner' and p_to = 'delivered' then
    select exists(select 1 from public.delivery_tasks where order_id = p_order) into has_task;
    if has_task then raise exception 'A rider is assigned; the rider completes delivery'; end if;
  end if;
  perform private.apply_status(p_order, p_to, uid, v_actor, p_note);
end $$;

create or replace function public.assign_rider(p_order uuid, p_rider uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare o public.orders; c public.order_contacts; pa public.partners; pp public.partner_private; tid uuid;
begin
  if not private.is_admin() then raise exception 'Admin only' using errcode = '42501'; end if;
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'Order not found'; end if;
  if o.kind = 'print' then raise exception 'Print orders use shop pickup'; end if;
  if o.status not in ('accepted','preparing','ready') then raise exception 'Order is % - cannot assign yet', o.status; end if;
  if not exists (select 1 from public.rider_profiles where user_id = p_rider and status = 'approved') then
    raise exception 'Rider not approved';
  end if;
  select * into c  from public.order_contacts where order_id = p_order;
  select * into pa from public.partners where id = o.partner_id;
  select * into pp from public.partner_private where partner_id = pa.id;
  insert into public.delivery_tasks(order_id, rider_id, order_code, pickup_name, pickup_address, drop_name, drop_phone,
                                    drop_address, drop_landmark, collect_paise, assigned_by)
  values (p_order, p_rider, o.code, pa.name, pp.address, c.name, c.phone, c.address, c.landmark,
          case when o.payment_status = 'pending' then o.total_paise else 0 end, auth.uid())
  on conflict (order_id) do update set rider_id = excluded.rider_id, status = 'assigned', assigned_by = auth.uid(),
        assigned_at = now(), updated_at = now()
  returning id into tid;
  return tid;
end $$;

create or replace function public.rider_set_delivery_status(p_task uuid, p_to text, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare t public.delivery_tasks; uid uuid := auth.uid(); os text;
begin
  if private.my_role() <> 'rider' then raise exception 'Riders only' using errcode = '42501'; end if;
  select * into t from public.delivery_tasks where id = p_task and rider_id = uid for update;
  if not found then raise exception 'Task not found' using errcode = '42501'; end if;
  if not (  (t.status = 'assigned'  and p_to in ('picked_up','failed'))
         or (t.status = 'picked_up' and p_to in ('delivered','failed')) ) then
    raise exception 'Cannot move task from % to %', t.status, p_to;
  end if;
  select status into os from public.orders where id = t.order_id;
  if p_to = 'picked_up' then
    if os <> 'ready' then raise exception 'Order is not ready for pickup yet (status: %)', os; end if;
    perform private.apply_status(t.order_id, 'out_for_delivery', uid, 'rider', p_note);
  elsif p_to = 'delivered' then
    perform private.apply_status(t.order_id, 'delivered', uid, 'rider', p_note);
  else
    -- failed: back to admin for re-assignment; order is not auto-cancelled
    insert into public.order_events(order_id, status, actor_id, actor_role, note)
    values (t.order_id, 'delivery_failed', uid, 'rider', left(p_note,300));
  end if;
  update public.delivery_tasks set status = p_to, updated_at = now() where id = p_task;
end $$;

-- ---------- print & photo ------------------------------------------------------------------------------------------
create or replace function public.create_print_order(p_partner uuid, p_service text, p_paper text, p_color boolean,
  p_sides text, p_copies int, p_instructions text, p_name text, p_phone text, p_pin text, p_idem_key text) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); oid uuid; poid uuid; existing uuid[]; area text; pa public.partners; recent int;
begin
  if uid is null then raise exception 'Login required' using errcode = '28000'; end if;
  if private.my_role() <> 'customer' then raise exception 'Only customers can place print orders'; end if;
  select order_ids into existing from public.order_requests where customer_id = uid and idem_key = p_idem_key;
  if found then
    select id into poid from public.print_orders where order_id = existing[1]; return poid;
  end if;
  select * into pa from public.partners where id = p_partner and kind = 'print_shop' and status = 'approved' and is_open;
  if not found then raise exception 'Print shop not available'; end if;
  select area_name into area from public.service_areas where pin_code = trim(p_pin) and is_active limit 1;
  if area is null then raise exception 'We do not serve PIN % yet', p_pin; end if;
  select count(*) into recent from public.orders where customer_id = uid and placed_at > now() - interval '1 hour';
  if recent >= private.setting_int('max_orders_per_hour', 10) then raise exception 'Too many orders in the last hour'; end if;

  insert into public.orders(customer_id, partner_id, kind, subtotal_paise, total_paise)
  values (uid, p_partner, 'print', 0, 0) returning id into oid;
  insert into public.order_contacts(order_id, name, phone, address, area_name, pin_code)
  values (oid, trim(p_name), trim(p_phone), 'Pickup at shop / to be confirmed', area, trim(p_pin));
  insert into public.print_orders(order_id, customer_id, partner_id, service, paper_size, color, sides, copies, instructions)
  values (oid, uid, p_partner, p_service, p_paper, p_color, p_sides, p_copies, left(p_instructions,500)) returning id into poid;
  insert into public.order_events(order_id, status, actor_id, actor_role) values (oid, 'placed', uid, 'customer');
  insert into public.order_requests(customer_id, idem_key, order_ids) values (uid, p_idem_key, array[oid]);
  return poid;
end $$;

-- Called after the browser uploaded the object. Verifies the object really exists and the limits hold.
create or replace function public.register_print_file(p_print_order uuid, p_path text, p_original_name text) returns uuid
language plpgsql security definer set search_path = public, storage as $$
declare uid uuid := auth.uid(); po public.print_orders; obj storage.objects; fid uuid; n int; max_files int; sz bigint; max_mb int;
begin
  select * into po from public.print_orders where id = p_print_order and customer_id = uid;
  if not found then raise exception 'Print order not found' using errcode = '42501'; end if;
  if split_part(p_path,'/',1) <> uid::text or split_part(p_path,'/',2) <> p_print_order::text then
    raise exception 'Invalid file path';
  end if;
  select * into obj from storage.objects where bucket_id = 'print-files' and name = p_path;
  if not found then raise exception 'File not found in storage - upload first'; end if;
  sz := coalesce((obj.metadata->>'size')::bigint, 0);
  max_mb := private.setting_int('print_max_file_mb', 20);
  if sz <= 0 or sz > max_mb::bigint * 1024 * 1024 then raise exception 'File larger than % MB', max_mb; end if;
  select count(*) into n from public.print_files where print_order_id = p_print_order and deleted_at is null;
  max_files := private.setting_int('print_max_files_per_order', 5);
  if n >= max_files then raise exception 'Maximum % files per order', max_files; end if;
  insert into public.print_files(print_order_id, customer_id, partner_id, storage_path, original_name, mime_type, size_bytes)
  values (p_print_order, uid, po.partner_id, p_path, left(p_original_name,200),
          coalesce(obj.metadata->>'mimetype', 'application/octet-stream'), sz)
  on conflict (storage_path) do nothing returning id into fid;
  return fid;
end $$;

-- partner sets the quoted price once files are reviewed
create or replace function public.set_print_price(p_print_order uuid, p_price_paise int) returns void
language plpgsql security definer set search_path = public as $$
declare po public.print_orders; o public.orders;
begin
  select * into po from public.print_orders where id = p_print_order;
  if not found or not private.owns_partner(po.partner_id) then raise exception 'Not allowed' using errcode = '42501'; end if;
  select * into o from public.orders where id = po.order_id;
  if o.status not in ('placed','accepted','preparing') then raise exception 'Order is %', o.status; end if;
  if p_price_paise < 0 or p_price_paise > 5000000 then raise exception 'Invalid price'; end if;
  update public.print_orders set price_paise = p_price_paise where id = p_print_order;
  update public.orders set subtotal_paise = p_price_paise, total_paise = p_price_paise where id = po.order_id;
end $$;

-- Retention: DB side only lists + records. The browser/Edge Function deletes objects through the Storage API.
create or replace function public.list_expired_print_files(p_limit int default 200) returns table(id uuid, storage_path text)
language plpgsql security definer set search_path = public as $$
begin
  if not private.is_admin() then raise exception 'Admin only' using errcode = '42501'; end if;
  return query select f.id, f.storage_path from public.print_files f
    where f.deleted_at is null and f.delete_after is not null and f.delete_after < now()
    order by f.delete_after limit least(p_limit, 1000);
end $$;
create or replace function public.mark_print_files_deleted(p_ids uuid[]) returns int
language plpgsql security definer set search_path = public, storage as $$
declare n int;
begin
  if not private.is_admin() then raise exception 'Admin only' using errcode = '42501'; end if;
  -- only mark rows whose object is really gone from storage
  update public.print_files f set deleted_at = now()
   where f.id = any(p_ids) and f.deleted_at is null
     and not exists (select 1 from storage.objects o where o.bucket_id = 'print-files' and o.name = f.storage_path);
  get diagnostics n = row_count;
  return n;
end $$;

-- customer/partner/admin may mark rows after THEY deleted via the Storage API (same object-gone check)
create or replace function public.mark_my_print_file_deleted(p_file uuid) returns boolean
language plpgsql security definer set search_path = public, storage as $$
declare f public.print_files;
begin
  select * into f from public.print_files where id = p_file and customer_id = auth.uid();
  if not found then return false; end if;
  if exists (select 1 from storage.objects o where o.bucket_id = 'print-files' and o.name = f.storage_path) then return false; end if;
  update public.print_files set deleted_at = now() where id = p_file;
  return true;
end $$;

-- ---------- usage meter (free-plan quotas) ------------------------------------------------------------------------------
create or replace function public.admin_usage() returns jsonb
language plpgsql security definer set search_path = public, storage as $$
declare db bigint; st bigint; files int;
begin
  if not private.is_staff() then raise exception 'Staff only' using errcode = '42501'; end if;
  select pg_database_size(current_database()) into db;
  select coalesce(sum((metadata->>'size')::bigint),0), count(*) into st, files from storage.objects;
  return jsonb_build_object(
    'db_bytes', db, 'db_limit_bytes', 500::bigint*1024*1024,
    'storage_bytes', st, 'storage_limit_bytes', 1024::bigint*1024*1024, 'storage_files', files,
    'note', 'Free plan: 500 MB database, 1 GB file storage, 5 GB egress. Egress is only visible in the Supabase dashboard.');
end $$;

create or replace function public.my_print_usage() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('files', count(*), 'bytes', coalesce(sum(size_bytes),0))
  from public.print_files where customer_id = auth.uid() and deleted_at is null
$$;

-- ---------- admin bootstrap (NOT callable from the app) ------------------------------------------------------------------
create or replace function public.bootstrap_admin(p_email text) returns text
language plpgsql security definer set search_path = public as $$
declare t public.profiles;
begin
  if current_user not in ('postgres','supabase_admin') and coalesce(auth.role(),'') <> 'service_role' then
    raise exception 'bootstrap_admin can only be run from the SQL Editor' using errcode = '42501';
  end if;
  select * into t from public.profiles where lower(email) = lower(p_email);
  if not found then raise exception 'Sign up with this email in the app first, then run this again'; end if;
  update public.profiles set role = 'admin', status = 'active' where id = t.id;
  return 'OK: ' || p_email || ' is now admin';
end $$;

-- ---------- function privileges: default deny, then grant exactly what the app needs ----------------------------------------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.apply_partner(text,text,text,text,text,text,text),
                          public.place_order(text,text,text,text,text,text,text),
                          public.set_order_status(uuid,text,text),
                          public.rider_set_delivery_status(uuid,text,text),
                          public.create_print_order(uuid,text,text,boolean,text,int,text,text,text,text,text),
                          public.register_print_file(uuid,text,text),
                          public.set_print_price(uuid,int),
                          public.mark_my_print_file_deleted(uuid),
                          public.my_print_usage(),
                          -- the following check is_admin()/is_staff() inside
                          public.review_application(uuid,boolean,text),
                          public.admin_set_partner_status(uuid,text),
                          public.admin_set_rider_status(uuid,text),
                          public.admin_set_user_status(uuid,text),
                          public.admin_set_support(text,boolean),
                          public.assign_rider(uuid,uuid),
                          public.list_expired_print_files(int),
                          public.mark_print_files_deleted(uuid[]),
                          public.admin_usage()
  to authenticated;
-- bootstrap_admin stays revoked from everyone except the owner role (SQL Editor).

-- >>>>>>>> 03_rls.sql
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

-- >>>>>>>> 04_storage.sql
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

-- >>>>>>>> 05_seed.sql
-- ============================================================================
-- EASY MART  |  05_seed.sql  |  Reference data only. No fake shops, products, ratings or users.
-- ============================================================================
insert into public.service_areas(pin_code, area_name) values
  ('847401','Andhra'), ('847401','Dakhjari'), ('847401','Palar'), ('847401','Thadhi')
on conflict do nothing;

insert into public.categories(kind, name, sort_order) values
  ('grocery','Fruits & Vegetables',1), ('grocery','Dairy & Eggs',2), ('grocery','Staples (Atta, Rice, Dal)',3),
  ('grocery','Snacks & Beverages',4), ('grocery','Household',5), ('grocery','Personal Care',6),
  ('food','Meals',1), ('food','Snacks',2), ('food','Sweets',3), ('food','Beverages',4),
  ('print','Documents',1), ('print','Photos',2)
on conflict do nothing;

insert into public.settings(key, value, is_public, description) values
  ('delivery_fee_paise',        '2000',  true,  'Delivery fee per shop order (paise)'),
  ('free_delivery_above_paise', '49900', true,  'Free delivery when shop subtotal is at least this (paise)'),
  ('min_order_paise',           '0',     true,  'Minimum subtotal per shop (paise)'),
  ('max_orders_per_hour',       '10',    false, 'Abuse guard per customer'),
  ('print_retention_days',      '7',     true,  'Days to keep print files after the order is closed'),
  ('print_max_file_mb',         '20',    true,  'Maximum size per print file (MB)'),
  ('print_max_files_per_order', '5',     true,  'Maximum files per print order'),
  ('service_pin',               '"847401"', true, 'Primary service PIN code'),
  ('support_note',              '"Easy Mart is a learning/demo platform."', true, 'Shown in footer')
on conflict (key) do nothing;

insert into public.status_transitions(from_status, to_status, actor) values
  -- customer
  ('placed','cancelled','customer'),
  -- partner (shop / restaurant / print shop)
  ('placed','accepted','partner'), ('placed','rejected','partner'),
  ('accepted','preparing','partner'), ('accepted','ready','partner'), ('accepted','rejected','partner'),
  ('preparing','ready','partner'),
  ('ready','delivered','partner'),            -- only allowed when no rider task exists (pickup orders)
  -- admin / support override
  ('placed','accepted','admin'), ('placed','rejected','admin'), ('placed','cancelled','admin'),
  ('accepted','cancelled','admin'), ('preparing','cancelled','admin'), ('ready','cancelled','admin'),
  ('out_for_delivery','cancelled','admin'), ('out_for_delivery','delivered','admin'),
  ('accepted','preparing','admin'), ('preparing','ready','admin'), ('ready','delivered','admin')
on conflict do nothing;
