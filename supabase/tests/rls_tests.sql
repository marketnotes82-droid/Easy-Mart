-- Security regression tests. Run on plain Postgres after loading 00_supabase_stubs + 01..05.
-- Every line prints PASS or raises. Run:  psql -v ON_ERROR_STOP=1 -d em -f tests/rls_tests.sql
create schema if not exists t;
grant usage on schema t to public;
create or replace function t.login(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', u::text, false); perform set_config('request.jwt.claim.role','authenticated', false);
      execute 'set role authenticated'; end $$;
create or replace function t.anon() returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub','', false); perform set_config('request.jwt.claim.role','anon', false); execute 'set role anon'; end $$;
create or replace function t.root() returns void language plpgsql as $$
begin execute 'reset role'; perform set_config('request.jwt.claim.sub','', false); end $$;
-- expects the statement to FAIL (permission/RLS/validation). Returns the error text.
create or replace function t.denied(label text, stmt text) returns void language plpgsql as $$
begin
  begin execute stmt; exception when others then raise notice 'PASS  %  (%)', label, left(sqlerrm, 70); return; end;
  raise exception 'FAIL  % : statement was ALLOWED', label;
end $$;
create or replace function t.eq(label text, got anyelement, want anyelement) returns void language plpgsql as $$
begin if got is not distinct from want then raise notice 'PASS  %', label; else raise exception 'FAIL  % : got %, want %', label, got, want; end if; end $$;

\set ON_ERROR_STOP on
-- fixtures ------------------------------------------------------------------------------------
select set_config('t.admin',   gen_random_uuid()::text, false);
select set_config('t.cust1',   gen_random_uuid()::text, false);
select set_config('t.cust2',   gen_random_uuid()::text, false);
select set_config('t.seller',  gen_random_uuid()::text, false);
select set_config('t.seller2', gen_random_uuid()::text, false);
select set_config('t.rider',   gen_random_uuid()::text, false);
select set_config('t.rider2',  gen_random_uuid()::text, false);
select set_config('t.print',   gen_random_uuid()::text, false);
select set_config('t.print2',  gen_random_uuid()::text, false);
select set_config('t.rest',    gen_random_uuid()::text, false);

-- sign-up trigger: even when the client sends role=admin in metadata, the profile is a customer
insert into auth.users(id,email,raw_user_meta_data) values
 (current_setting('t.admin')::uuid,  'admin@test.local',  '{"role":"admin","full_name":"Boss"}'),
 (current_setting('t.cust1')::uuid,  'c1@test.local',  '{"full_name":"Cust One","role":"admin"}'),
 (current_setting('t.cust2')::uuid,  'c2@test.local',  '{}'),
 (current_setting('t.seller')::uuid, 's1@test.local',  '{}'),
 (current_setting('t.seller2')::uuid,'s2@test.local',  '{}'),
 (current_setting('t.rider')::uuid,  'r1@test.local',  '{}'),
 (current_setting('t.rider2')::uuid, 'r2@test.local',  '{}'),
 (current_setting('t.print')::uuid,  'p1@test.local',  '{}'),
 (current_setting('t.print2')::uuid, 'p2@test.local',  '{}'),
 (current_setting('t.rest')::uuid,   'f1@test.local',  '{}');
select t.eq('signup ignores role=admin in metadata', (select role from profiles where id = current_setting('t.cust1')::uuid), 'customer');
select t.eq('signup ignores role=admin (admin-named user too)', (select role from profiles where id = current_setting('t.admin')::uuid), 'customer');

-- bootstrap admin is refused to the app roles, allowed from the SQL editor (postgres)
select t.login(current_setting('t.cust1')::uuid);
select t.denied('authenticated cannot call bootstrap_admin', $$select public.bootstrap_admin('c1@test.local')$$);
select t.anon();
select t.denied('anon cannot call bootstrap_admin', $$select public.bootstrap_admin('c1@test.local')$$);
select t.root();
select public.bootstrap_admin('admin@test.local');
select t.eq('admin bootstrapped from SQL editor', (select role from profiles where id = current_setting('t.admin')::uuid), 'admin');

-- profile privilege escalation attempts ---------------------------------------------------------
select t.login(current_setting('t.cust1')::uuid);
select t.denied('customer cannot set own role', format($$update profiles set role='admin' where id='%s'$$, current_setting('t.cust1')));
select t.denied('customer cannot set own status', format($$update profiles set status='active', role='seller' where id='%s'$$, current_setting('t.cust1')));
select t.denied('customer cannot insert profile', format($$insert into profiles(id,role) values (gen_random_uuid(),'admin')$$));
update profiles set full_name='Renamed' where id = current_setting('t.cust1')::uuid;
select t.eq('customer can rename self', (select full_name from profiles where id = current_setting('t.cust1')::uuid), 'Renamed');
select t.eq('customer sees only own profile', (select count(*) from profiles), 1::bigint);
select t.denied('customer cannot approve applications', $$select public.review_application(gen_random_uuid(), true)$$);
select t.eq('audit log hidden from customer', (select count(*) from audit_log), 0::bigint);
select t.denied('customer cannot insert settings', $$insert into settings(key,value) values ('x','1')$$);
update settings set value='0' where key='delivery_fee_paise';
select t.eq('settings update affected nothing', (select value #>> '{}' from settings where key='delivery_fee_paise'), '2000');

-- onboarding: apply -> admin approves ---------------------------------------------------------------
select public.apply_partner('shop','Test Kirana','9000000001','Main road','Andhra','847401','demo');
select t.denied('second pending application blocked', $$select public.apply_partner('shop','Xyz Store','9000000001','addr here','Andhra','847401')$$);
select t.login(current_setting('t.seller')::uuid);   select public.apply_partner('shop','Seller One Mart','9000000002','Road 1','Palar','847401');
select t.login(current_setting('t.seller2')::uuid);  select public.apply_partner('shop','Seller Two Mart','9000000003','Road 2','Thadhi','847401');
select t.login(current_setting('t.rest')::uuid);     select public.apply_partner('restaurant','Test Dhaba','9000000004','Road 3','Dakhjari','847401');
select t.login(current_setting('t.print')::uuid);    select public.apply_partner('print_shop','Print Point','9000000005','Road 4','Andhra','847401');
select t.login(current_setting('t.print2')::uuid);   select public.apply_partner('print_shop','Other Print','9000000006','Road 5','Andhra','847401');
select t.login(current_setting('t.rider')::uuid);    select public.apply_partner('rider','Rider One','9000000007','Road 6','Andhra','847401','Bike');
select t.login(current_setting('t.rider2')::uuid);   select public.apply_partner('rider','Rider Two','9000000008','Road 7','Andhra','847401','Bike');
select t.login(current_setting('t.seller')::uuid);
select t.denied('applicant cannot self-insert partner', format($$insert into partners(owner_id,kind,name,pin_code) values ('%s','shop','Hack','847401')$$, current_setting('t.seller')));
select t.denied('applicant cannot approve self', format($$select public.review_application((select id from partner_applications where user_id='%s'), true)$$, current_setting('t.seller')));
select t.denied('pending applicant cannot add products', $$insert into products(partner_id,name,price_paise) values (gen_random_uuid(),'Hack',100)$$);
select t.root();
select t.login(current_setting('t.admin')::uuid);
select public.review_application(id, true, 'ok') from partner_applications where status='pending' and user_id <> current_setting('t.cust1')::uuid;
select t.eq('applications reviewed', (select count(*) from partner_applications where status='approved'), 7::bigint);
select t.eq('seller role granted by admin only', (select role from profiles where id = current_setting('t.seller')::uuid), 'seller');
select t.eq('rider role granted by admin', (select role from profiles where id = current_setting('t.rider')::uuid), 'rider');
select t.denied('cannot re-review', $$select public.review_application((select id from partner_applications where status='approved' limit 1), true)$$);
select t.root();

-- catalogue ownership -----------------------------------------------------------------------------------------
select t.login(current_setting('t.seller')::uuid);
insert into products(partner_id,name,unit,price_paise,stock) values
  ((select id from partners where owner_id = current_setting('t.seller')::uuid),'Rice 1kg','1 kg',6000,10),
  ((select id from partners where owner_id = current_setting('t.seller')::uuid),'Dal 1kg','1 kg',12000,3);
select t.denied('seller cannot add product to another shop', format($$insert into products(partner_id,name,price_paise) values ((select id from partners where owner_id='%s'),'Evil',1)$$, current_setting('t.seller2')));
select t.denied('seller cannot change partner status', format($$update partners set status='suspended' where owner_id='%s'$$, current_setting('t.seller')));
select t.denied('seller cannot change partner owner', format($$update partners set owner_id='%s' where owner_id='%s'$$, current_setting('t.seller2'), current_setting('t.seller')));
select t.login(current_setting('t.seller2')::uuid);
update products set price_paise=1;
select t.root();
select t.eq('seller2 cannot edit seller1 product', (select price_paise from products where name='Rice 1kg'), 6000);
select t.login(current_setting('t.rest')::uuid);
insert into products(partner_id,name,unit,price_paise,is_veg) values ((select id from partners where owner_id = current_setting('t.rest')::uuid),'Thali','plate',15000,true);
select t.anon();
select t.eq('anon can browse active products', (select count(*) from products), 3::bigint);
select t.eq('anon sees partner public row', (select count(*) from partners), 5::bigint);
select t.denied('anon cannot read partner phone', $$select * from partner_private$$);
select t.denied('anon cannot read profiles', $$select * from profiles$$);
select t.denied('anon cannot place order', $$select public.place_order('abcdefgh12','A','9000000000','x',null,'847401')$$);
select t.root();

-- checkout -------------------------------------------------------------------------------------------------------
select t.login(current_setting('t.cust1')::uuid);
insert into addresses(user_id,recipient,phone,line1,pin_code) values (current_setting('t.cust1')::uuid,'Cust One','9111111111','House 1, Andhra','847401');
insert into cart_items(user_id,product_id,qty) select current_setting('t.cust1')::uuid, id, 2 from products where name in ('Rice 1kg','Thali');
select t.denied('cannot add cart item for another user', format($$insert into cart_items(user_id,product_id,qty) select '%s', id, 1 from products limit 1$$, current_setting('t.cust2')));
select t.denied('qty above 50 rejected', $$insert into cart_items(user_id,product_id,qty) select current_setting('t.cust1')::uuid, id, 99 from products where name='Dal 1kg'$$);
select t.denied('out-of-service PIN rejected', $$select public.place_order('keyaaaa111','C','9111111111','a','', '999999')$$);
select t.denied('direct order insert blocked', format($$insert into orders(customer_id,partner_id,kind,subtotal_paise,total_paise) values ('%s',(select id from partners limit 1),'grocery',1,1)$$, current_setting('t.cust1')));
create temp table res as select public.place_order('idem-key-0001','Cust One','9111111111','House 1, Andhra','Near temple','847401','call me') as ids;
grant all on res to public;
select t.eq('two shops => two orders', (select cardinality(ids) from res), 2);
select t.eq('cart cleared', (select count(*) from cart_items), 0::bigint);
select t.eq('idempotent re-submit returns same orders', public.place_order('idem-key-0001','Cust One','9111111111','House 1, Andhra',null,'847401'), (select ids from res));
select t.eq('no duplicate orders', (select count(*) from orders), 2::bigint);
select t.eq('server-side price: rice 2x60=120 + fee 20', (select total_paise from orders where kind='grocery'), 14000);
select t.eq('stock decremented', (select stock from products where name='Rice 1kg'), 8);
select t.eq('customer sees own contact', (select count(*) from order_contacts), 2::bigint);
select t.login(current_setting('t.cust2')::uuid);
select t.eq('other customer sees no orders', (select count(*) from orders), 0::bigint);
select t.eq('other customer sees no contacts', (select count(*) from order_contacts), 0::bigint);
select t.denied('other customer cannot cancel it', format($$select public.set_order_status('%s','cancelled')$$, (select ids[1] from res)));
select t.login(current_setting('t.seller')::uuid);
select t.eq('seller sees only own shop order', (select count(*) from orders), 1::bigint);
select t.eq('seller sees order items', (select count(*) from order_items), 1::bigint);
select t.eq('SELLER CANNOT SEE CUSTOMER PHONE/ADDRESS', (select count(*) from order_contacts), 0::bigint);
select t.login(current_setting('t.seller2')::uuid);
select t.eq('other seller sees no orders', (select count(*) from orders), 0::bigint);
select t.denied('direct update of order status blocked', $$update orders set status='delivered'$$);
select t.denied('other seller cannot accept', format($$select public.set_order_status('%s','accepted')$$, (select ids[1] from res)));
select t.root();

-- status machine + stock restore ------------------------------------------------------------------------------------
select t.login(current_setting('t.seller')::uuid);
create temp table g as select id from orders where kind='grocery'; grant all on g to public;
select t.denied('cannot skip placed->ready', format($$select public.set_order_status('%s','ready')$$, (select id from g)));
select public.set_order_status((select id from g),'accepted');
select public.set_order_status((select id from g),'preparing');
select public.set_order_status((select id from g),'ready');
select t.denied('partner cannot mark out_for_delivery', format($$select public.set_order_status('%s','out_for_delivery')$$, (select id from g)));
select t.root();

-- rider flow -----------------------------------------------------------------------------------------------------------
select t.login(current_setting('t.seller')::uuid);
select t.denied('seller cannot assign rider', format($$select public.assign_rider('%s','%s')$$, (select id from g), current_setting('t.rider')));
select t.login(current_setting('t.admin')::uuid);
select public.assign_rider((select id from g), current_setting('t.rider')::uuid);
select t.login(current_setting('t.rider')::uuid);
select t.eq('rider sees own task only', (select count(*) from delivery_tasks), 1::bigint);
select t.eq('rider task carries drop contact snapshot', (select drop_phone from delivery_tasks), '9111111111');
select t.eq('rider sees zero orders', (select count(*) from orders), 0::bigint);
select t.eq('rider sees zero order contacts', (select count(*) from order_contacts), 0::bigint);
select t.denied('rider cannot update task directly', $$update delivery_tasks set status='delivered'$$);
select t.login(current_setting('t.rider2')::uuid);
select t.eq('other rider sees no tasks', (select count(*) from delivery_tasks), 0::bigint);
select t.root();
create temp table tk as select id from delivery_tasks; grant all on tk to public;
select t.login(current_setting('t.rider2')::uuid);
select t.denied('other rider cannot move task', format($$select public.rider_set_delivery_status('%s','picked_up')$$, (select id from tk)));
select t.login(current_setting('t.rider')::uuid);
select t.denied('cannot skip to delivered', format($$select public.rider_set_delivery_status('%s','delivered')$$, (select id from tk)));
select public.rider_set_delivery_status((select id from tk),'picked_up');
select public.rider_set_delivery_status((select id from tk),'delivered');
select t.root();
select t.eq('order delivered by rider', (select status from orders where id=(select id from g)), 'delivered');
select t.eq('COD marked paid on delivery', (select payment_status from orders where id=(select id from g)), 'paid');
select t.login(current_setting('t.cust1')::uuid);
select t.eq('customer sees event trail', (select count(*) from order_events where order_id=(select id from g)) >= 5, true);
select t.denied('delivered order cannot be cancelled by customer', format($$select public.set_order_status('%s','cancelled')$$, (select id from g)));

-- customer cancel restores stock (food order has untracked stock; test with a fresh grocery order) -----------------------------
select t.root();
select t.login(current_setting('t.cust1')::uuid);
insert into cart_items(user_id,product_id,qty) select current_setting('t.cust1')::uuid, id, 3 from products where name='Dal 1kg';
create temp table o2 as select (public.place_order('idem-key-0002','Cust One','9111111111','House 1',null,'847401'))[1] as id; grant all on o2 to public;
select t.eq('stock now 0', (select stock from products where name='Dal 1kg'), 0);
select public.set_order_status((select id from o2),'cancelled','changed mind');
select t.eq('stock restored after cancel', (select stock from products where name='Dal 1kg'), 3);
insert into cart_items(user_id,product_id,qty) select current_setting('t.cust1')::uuid, id, 5 from products where name='Dal 1kg';
select t.denied('cannot order more than stock', $$select public.place_order('idem-key-0003','Cust One','9111111111','House 1',null,'847401')$$);
delete from cart_items;

-- print & photo ---------------------------------------------------------------------------------------------------------------
select t.root();
create temp table pp as select id from partners where kind='print_shop' and owner_id = current_setting('t.print')::uuid; grant all on pp to public;
select t.login(current_setting('t.cust1')::uuid);
create temp table po as select public.create_print_order((select id from pp),'document','A4',false,'single',2,'staple','Cust One','9111111111','847401','print-idem-0001') as id; grant all on po to public;
select t.eq('print order idempotent', public.create_print_order((select id from pp),'document','A4',false,'single',2,'staple','Cust One','9111111111','847401','print-idem-0001'), (select id from po));
-- simulate the Storage API creating objects (storage.objects RLS applies to the caller)
insert into storage.objects(bucket_id,name,owner_id,metadata)
  values ('print-files', current_setting('t.cust1') || '/' || (select id from po) || '/a.pdf', current_setting('t.cust1'), '{"size":1000,"mimetype":"application/pdf"}');
select t.denied('cannot upload into another user folder', format($$insert into storage.objects(bucket_id,name,metadata) values ('print-files','%s/%s/x.pdf','{"size":10}')$$, current_setting('t.cust2'), (select id from po)));
select t.denied('cannot upload for a print order that is not yours/not found', format($$insert into storage.objects(bucket_id,name,metadata) values ('print-files','%s/%s/x.pdf','{"size":10}')$$, current_setting('t.cust1'), gen_random_uuid()));
select t.denied('cannot register a path outside own order', format($$select public.register_print_file('%s','%s/zzz/a.pdf','a.pdf')$$, (select id from po), current_setting('t.cust1')));
select public.register_print_file((select id from po), current_setting('t.cust1') || '/' || (select id from po) || '/a.pdf', 'a.pdf');
select t.eq('print file registered', (select count(*) from print_files), 1::bigint);
select t.eq('customer reads own object', (select count(*) from storage.objects where bucket_id='print-files'), 1::bigint);
update storage.objects set name = name || 'x';
select t.eq('print objects are immutable (no UPDATE policy)', (select count(*) from storage.objects where name like '%x'), 0::bigint);
select t.login(current_setting('t.cust2')::uuid);
select t.eq('other customer cannot read print object', (select count(*) from storage.objects where bucket_id='print-files'), 0::bigint);
select t.eq('other customer cannot see print_files', (select count(*) from print_files), 0::bigint);
select t.login(current_setting('t.print')::uuid);
select t.eq('ASSIGNED print shop reads the object', (select count(*) from storage.objects where bucket_id='print-files'), 1::bigint);
select t.eq('assigned print shop sees print order', (select count(*) from print_orders), 1::bigint);
select t.eq('print shop cannot see customer contact', (select count(*) from order_contacts), 0::bigint);
select t.login(current_setting('t.print2')::uuid);
select t.eq('OTHER print shop cannot read the object', (select count(*) from storage.objects where bucket_id='print-files'), 0::bigint);
select t.eq('other print shop sees no print orders', (select count(*) from print_orders), 0::bigint);
select t.login(current_setting('t.seller')::uuid);
select t.eq('grocery seller cannot read print files', (select count(*) from storage.objects where bucket_id='print-files'), 0::bigint);
select t.anon();
select t.denied('anon cannot read print files', $$select * from storage.objects where bucket_id='print-files'$$);
select t.login(current_setting('t.print')::uuid);
select public.set_print_price((select id from po), 4000);
select public.set_order_status((select order_id from print_orders), 'accepted');
select public.set_order_status((select order_id from print_orders), 'ready');
select public.set_order_status((select order_id from print_orders), 'delivered');
select t.login(current_setting('t.print2')::uuid);
select t.denied('other print shop cannot change price', format($$select public.set_print_price('%s', 1)$$, (select id from po)));
select t.root();
select t.eq('retention clock started when order closed', (select delete_after is not null from print_files), true);
-- expire it and run the retention flow
update print_files set delete_after = now() - interval '1 day';
select t.login(current_setting('t.cust1')::uuid);
select t.denied('customer cannot list expired files', $$select * from public.list_expired_print_files()$$);
select t.login(current_setting('t.admin')::uuid);
select t.eq('admin lists expired file', (select count(*) from public.list_expired_print_files()), 1::bigint);
select t.eq('cannot mark deleted while object still exists', public.mark_print_files_deleted(array(select id from print_files)), 0);
delete from storage.objects where bucket_id='print-files';   -- stands in for supabase.storage.remove() done via the API
select t.eq('mark deleted after object is gone', public.mark_print_files_deleted(array(select id from print_files)), 1);
select t.eq('admin usage meter works', (public.admin_usage() ->> 'db_limit_bytes')::bigint, 524288000::bigint);
select t.login(current_setting('t.cust1')::uuid);
select t.denied('customer cannot call usage meter', $$select public.admin_usage()$$);

-- admin powers & limits -------------------------------------------------------------------------------------------------------------
select t.login(current_setting('t.admin')::uuid);
select public.admin_set_user_status(current_setting('t.cust2')::uuid, 'blocked');
select t.denied('admin cannot block self', format($$select public.admin_set_user_status('%s','blocked')$$, current_setting('t.admin')));
select t.denied('no RPC can make someone admin', $$select public.admin_set_support('admin@test.local', true)$$);
select t.eq('audit log records admin actions', (select count(*) from audit_log) > 0, true);
select t.login(current_setting('t.cust2')::uuid);
select t.eq('blocked user still sees own profile (status=blocked)', (select status from profiles), 'blocked');
select t.denied('blocked user cannot order', $$select public.place_order('blocked-key-1','A','9111111111','x',null,'847401')$$);
select t.root();
\echo ALL SECURITY TESTS PASSED
