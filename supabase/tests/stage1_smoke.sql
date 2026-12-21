-- Run ONLY on the newly initialized development project as postgres.
-- Rolls back test records; verifies anon, non-admin and admin permissions.
begin;
insert into auth.users(id,aud,role,email,created_at,updated_at)
values ('b8465af0-78bd-4af7-aabc-229852afcc01','authenticated','authenticated','stage1-admin@example.invalid',now(),now()),
('b8465af0-78bd-4af7-aabc-229852afcc02','authenticated','authenticated','stage1-user@example.invalid',now(),now());
insert into public.admin_profiles(user_id,role) values ('b8465af0-78bd-4af7-aabc-229852afcc01','admin');
insert into public.categories(id,name,slug,is_active) values
('b8465af0-78bd-4af7-aabc-229852afcc03','RLS test active','stage1-test-active',true),
('b8465af0-78bd-4af7-aabc-229852afcc04','RLS test hidden','stage1-test-hidden',false);
insert into public.products(id,product_code,name,slug,category_id,is_active) values
('b8465af0-78bd-4af7-aabc-229852afcc05','STAGE1-A','Visible product','stage1-test-visible','b8465af0-78bd-4af7-aabc-229852afcc03',true),
('b8465af0-78bd-4af7-aabc-229852afcc06','STAGE1-B','Hidden product','stage1-test-hidden','b8465af0-78bd-4af7-aabc-229852afcc04',true);
insert into public.product_variants(product_id,sku,label,price,stock_quantity) values
('b8465af0-78bd-4af7-aabc-229852afcc05','STAGE1-A-250','250g',100,5),
('b8465af0-78bd-4af7-aabc-229852afcc05','STAGE1-A-500','500g',180,3),
('b8465af0-78bd-4af7-aabc-229852afcc06','STAGE1-B-250','250g',100,5);
insert into public.shipping_zones(id,code,governorate,fee,is_active) values
('b8465af0-78bd-4af7-aabc-229852afcc07','STAGE1-TEST','Test',25,true);
insert into public.orders(id,idempotency_key,customer_name,phone,address,shipping_zone_id,governorate_snapshot,subtotal,shipping_cost)
values ('b8465af0-78bd-4af7-aabc-229852afcc08','b8465af0-78bd-4af7-aabc-229852afcc09','Test Customer','01000000000','Test address','b8465af0-78bd-4af7-aabc-229852afcc07','Test',100,25);
-- Constraints, before impersonation.
do $$ begin
  if (select total from public.orders where id='b8465af0-78bd-4af7-aabc-229852afcc08') <> 125 then raise exception 'Incorrect total'; end if;
  begin
    insert into public.product_variants(product_id,sku,label,price) values ('b8465af0-78bd-4af7-aabc-229852afcc05','STAGE1-A-250','1kg',250);
    raise exception 'Duplicate SKU allowed';
  exception when unique_violation then null; end;
  begin
    update public.product_variants set stock_quantity=-1 where sku='STAGE1-A-250';
    raise exception 'Negative stock allowed';
  exception when check_violation then null; end;
  begin
    update public.product_variants set price=-1 where sku='STAGE1-A-250';
    raise exception 'Negative price allowed';
  exception when check_violation then null; end;
end $$;
set local role anon;
do $$ begin
  if (select count(*) from public.products where product_code like 'STAGE1-%') <> 1 then raise exception 'Anon product visibility failed'; end if;
  if (select count(*) from public.product_variants where sku like 'STAGE1-%') <> 2 then raise exception 'Anon variant visibility failed'; end if;
  begin perform count(*) from public.orders; raise exception 'Anon order read allowed'; exception when insufficient_privilege then null; end;
  begin delete from public.products where product_code='STAGE1-A'; raise exception 'Anon delete allowed'; exception when insufficient_privilege then null; end;
  if has_table_privilege('anon','public.orders','INSERT') then raise exception 'Public order write grant'; end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub','b8465af0-78bd-4af7-aabc-229852afcc02',true);
select set_config('request.jwt.claims','{"sub":"b8465af0-78bd-4af7-aabc-229852afcc02","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ begin
  if private.is_admin() then raise exception 'Non-admin escalated'; end if;
  if (select count(*) from public.orders) <> 0 then raise exception 'Non-admin reads orders'; end if;
  if (select count(*) from public.products where product_code like 'STAGE1-%') <> 1 then raise exception 'Non-admin visibility failed'; end if;
  begin insert into public.categories(name,slug) values ('Bad','stage1-bad'); raise exception 'Non-admin insert allowed'; exception when insufficient_privilege then null; end;
  begin insert into public.admin_profiles(user_id) values ('b8465af0-78bd-4af7-aabc-229852afcc02'); raise exception 'Self elevation allowed'; exception when insufficient_privilege then null; end;
  update public.products set name='Non-admin edit' where product_code='STAGE1-A';
  if found then raise exception 'Non-admin update allowed'; end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub','b8465af0-78bd-4af7-aabc-229852afcc01',true);
select set_config('request.jwt.claims','{"sub":"b8465af0-78bd-4af7-aabc-229852afcc01","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ begin
  if not private.is_admin() then raise exception 'Admin role not recognized'; end if;
  if (select count(*) from public.products where product_code like 'STAGE1-%') <> 2 then raise exception 'Admin visibility failed'; end if;
  if (select count(*) from public.orders where id='b8465af0-78bd-4af7-aabc-229852afcc08') <> 1 then raise exception 'Admin order read failed'; end if;
  update public.products set name='Admin edit' where product_code='STAGE1-A';
  if not found then raise exception 'Admin edit failed'; end if;
  begin update public.product_variants set stock_quantity=99 where sku='STAGE1-A-250'; raise exception 'Unlogged stock overwrite allowed'; exception when insufficient_privilege then null; end;
  begin update public.orders set status='delivered' where id='b8465af0-78bd-4af7-aabc-229852afcc08'; raise exception 'Unsafe order update allowed'; exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'PASS: Stage 1 schema/RLS smoke tests (test data rolled back)' as result;
