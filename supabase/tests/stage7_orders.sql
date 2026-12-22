begin;
insert into auth.users(id,aud,role,email) values('c7777777-0000-4000-8000-000000000001','authenticated','authenticated','stage7-admin@example.invalid'),('c7777777-0000-4000-8000-000000000002','authenticated','authenticated','stage7-user@example.invalid');
insert into public.admin_profiles(user_id,role) values('c7777777-0000-4000-8000-000000000001','admin');
insert into public.categories(id,name,slug) values('c7777777-0000-4000-8000-000000000003','Order test','stage7-test');
insert into public.products(id,product_code,name,slug,category_id,is_active) values('c7777777-0000-4000-8000-000000000004','S7-P','Order test','stage7-p','c7777777-0000-4000-8000-000000000003',true);
insert into public.product_variants(id,product_id,sku,label,price,stock_quantity) values('c7777777-0000-4000-8000-000000000005','c7777777-0000-4000-8000-000000000004','S7-V1','250g',100,30),('c7777777-0000-4000-8000-000000000006','c7777777-0000-4000-8000-000000000004','S7-V2','500g',180,30);
insert into public.shipping_zones(id,code,governorate,fee,is_active) values('c7777777-0000-4000-8000-000000000007','S7-Z','Test',25,true);
update private.checkout_control set enabled=true;
set local role service_role;
do $$ declare i integer; begin
 for i in 1..3 loop
  perform public.place_cod_order(('c7777777-0000-4000-8000-00000000001'||i)::uuid,'Test Customer','01000000000','Test address','c7777777-0000-4000-8000-000000000007',2500,'[{"variant_id":"c7777777-0000-4000-8000-000000000005","quantity":2,"unit_price_cents":10000},{"variant_id":"c7777777-0000-4000-8000-000000000006","quantity":1,"unit_price_cents":18000}]');
 end loop;

end $$;
reset role;
set local role anon;
do $$ begin
 begin perform public.admin_change_order_status(gen_random_uuid(),'new','confirmed');raise exception 'Guest mutation allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claim.sub','c7777777-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"c7777777-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}',true);
set local role authenticated;
do $$ begin
 begin perform public.admin_change_order_status(gen_random_uuid(),'new','confirmed');raise exception 'AAL1 mutation allowed';exception when insufficient_privilege then null;end;
 if exists(select 1 from public.orders) then raise exception 'AAL1 order read allowed';end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub','c7777777-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"c7777777-0000-4000-8000-000000000002","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ begin
 begin perform public.admin_change_order_status(gen_random_uuid(),'new','confirmed');raise exception 'Nonadmin mutation allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claim.sub','c7777777-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"c7777777-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ declare a uuid;b uuid;c uuid;r jsonb; m jsonb;begin
 select id into a from public.orders where idempotency_key='c7777777-0000-4000-8000-000000000011';
 select id into b from public.orders where idempotency_key='c7777777-0000-4000-8000-000000000012';
 select id into c from public.orders where idempotency_key='c7777777-0000-4000-8000-000000000013';
 if (select stock_quantity from public.product_variants where sku='S7-V1')<>24 then raise exception 'Stock before cancellation';end if;
 begin update public.orders set status='delivered' where id=a;raise exception 'Direct mutation allowed';exception when insufficient_privilege then null;end;
 begin perform public.admin_change_order_status(a,'new','delivered');raise exception 'Skipped lifecycle';exception when sqlstate 'P7001' then null;end;
 begin perform public.admin_change_order_status(a,'new','cancelled');raise exception 'Missing cancellation reason accepted';exception when sqlstate 'P7001' then null;end;
 perform public.admin_change_order_status(a,'new','confirmed','Confirmed');
 begin perform public.admin_change_order_status(a,'new','cancelled','Stale');raise exception 'Stale transition allowed';exception when serialization_failure then null;end;
 r:=public.admin_change_order_status(a,'confirmed','cancelled','Customer cancelled');
 if (r->>'restored_quantity')::integer<>3 then raise exception 'Restoration count wrong';end if;
 r:=public.admin_change_order_status(a,'confirmed','cancelled','Customer cancelled');
 if (r->>'changed')::boolean or (select stock_quantity from public.product_variants where sku='S7-V1')<>26 then raise exception 'Repeat restored again';end if;
 if (select count(*) from public.inventory_movements where order_id=a and reason='cancel')<>2 then raise exception 'Missing stock audit';end if;
 if (select count(*) from public.order_status_history where order_id=a and new_status='cancelled' and note='Customer cancelled' and actor_id=auth.uid())<>1 then raise exception 'Missing cancellation audit';end if;
 begin perform public.admin_change_order_status(a,'cancelled','confirmed');raise exception 'Reopen cancelled allowed';exception when sqlstate 'P7001' then null;end;
 perform public.admin_change_order_status(b,'new','confirmed');perform public.admin_change_order_status(b,'confirmed','processing');perform public.admin_change_order_status(b,'processing','shipped');
 begin perform public.admin_change_order_status(b,'shipped','cancelled','Rejected delivery',false);raise exception 'Shipped cancellation without return';exception when sqlstate 'P7001' then null;end;
 perform public.admin_change_order_status(b,'shipped','cancelled','Returned to warehouse',true);
 if (select stock_quantity from public.product_variants where sku='S7-V1')<>28 or (select stock_quantity from public.product_variants where sku='S7-V2')<>29 then raise exception 'Return stock wrong';end if;
 perform public.admin_change_order_status(c,'new','confirmed');perform public.admin_change_order_status(c,'confirmed','processing');perform public.admin_change_order_status(c,'processing','shipped');perform public.admin_change_order_status(c,'shipped','delivered');
 begin perform public.admin_change_order_status(c,'delivered','cancelled','Invalid');raise exception 'Delivered cancel accepted';exception when sqlstate 'P7001' then null;end;
 m:=public.admin_dashboard_metrics();
 if (m->>'total_orders')::int<>3 or (m->>'pending_orders')::int<>0 or (m->>'delivered_sales')::numeric<>405 then raise exception 'Dashboard metrics wrong %',m;end if;
end $$;
reset role;rollback;
select 'PASS: workflow, stale/invalid transitions, cancellation one-time, shipped return, delivered terminal, MFA, audit, metrics' as result;