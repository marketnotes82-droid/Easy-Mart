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
