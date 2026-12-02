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
