begin;
insert into public.categories(id,name,slug,is_active) values('c6666666-0000-4000-8000-000000000001','Checkout test','stage6-test',true);
insert into public.products(id,product_code,name,slug,category_id,is_active) values('c6666666-0000-4000-8000-000000000002','S6-P','Checkout test','stage6-product','c6666666-0000-4000-8000-000000000001',true);
insert into public.product_variants(id,product_id,sku,label,price,stock_quantity,is_active) values('c6666666-0000-4000-8000-000000000003','c6666666-0000-4000-8000-000000000002','S6-V','250g',100.25,10,true),('c6666666-0000-4000-8000-000000000004','c6666666-0000-4000-8000-000000000002','S6-H','Hidden',100,10,false);
insert into public.shipping_zones(id,code,governorate,area,fee,is_active) values('c6666666-0000-4000-8000-000000000005','S6-Z','Test','Area',25,true),('c6666666-0000-4000-8000-000000000006','S6-HZ','Test Hidden','Area',25,false);
set local role anon;
do $$ begin
 if public.checkout_available() then raise exception 'Checkout should be closed';end if;
end $$;
reset role;
set local role service_role;
do $$ begin
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address','c6666666-0000-4000-8000-000000000005',2500,'[{"variant_id":"c6666666-0000-4000-8000-000000000003","quantity":2,"unit_price_cents":10025}]');raise exception 'Closed checkout accepted';exception when sqlstate 'P6003' then null;end;
end $$;
reset role;
update private.checkout_control set enabled=true;
set local role service_role;
do $$ declare
 items jsonb:='[{"variant_id":"c6666666-0000-4000-8000-000000000003","quantity":2,"unit_price_cents":10025}]';
 z uuid:='c6666666-0000-4000-8000-000000000005';k uuid:='c6666666-0000-4000-8000-000000000007';r jsonb;s jsonb;
begin
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','bad','Test address',z,2500,items);raise exception 'Invalid phone accepted';exception when sqlstate 'P6001' then null;end;
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address',z,2499,items);raise exception 'Stale shipping accepted';exception when sqlstate 'P6005' then null;end;
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address',z,2500,'[{"variant_id":"c6666666-0000-4000-8000-000000000003","quantity":2,"unit_price_cents":1}]');raise exception 'Forged price accepted';exception when sqlstate 'P6005' then null;end;
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address',z,2500,'[{"variant_id":"c6666666-0000-4000-8000-000000000003","quantity":11,"unit_price_cents":10025}]');raise exception 'Oversell accepted';exception when sqlstate 'P6005' then null;end;
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address',z,2500,items||items);raise exception 'Duplicate item accepted';exception when sqlstate 'P6001' then null;end;
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address','c6666666-0000-4000-8000-000000000006',2500,items);raise exception 'Hidden zone accepted';exception when sqlstate 'P6005' then null;end;
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address',z,2500,'[{"variant_id":"c6666666-0000-4000-8000-000000000004","quantity":1,"unit_price_cents":10000}]');raise exception 'Hidden product accepted';exception when sqlstate 'P6005' then null;end;
 r:=public.place_cod_order(k,'Test Customer','+20 1000000000','Test address',z,2500,items);
 if (r->>'subtotal')::numeric<>200.50 or (r->>'total')::numeric<>225.50 or r ? 'phone' or r ? 'address' then raise exception 'Wrong totals or private data leaked %',r;end if;
 s:=public.place_cod_order(k,'Test Customer','٠١٠٠٠٠٠٠٠٠٠','Test address',z,2500,items);
 if s is distinct from r then raise exception 'Replay changed';end if;
 begin perform public.place_cod_order(k,'Changed','01000000000','Test address',z,2500,items);raise exception 'Reused key accepted with another payload';exception when sqlstate 'P6002' then null;end;
end $$;
reset role;
do $$ declare oid uuid;begin
 select id into oid from public.orders where idempotency_key='c6666666-0000-4000-8000-000000000007';
 if (select count(*) from public.orders where shipping_zone_id='c6666666-0000-4000-8000-000000000005')<>1 then raise exception 'Duplicate order';end if;
 if (select stock_quantity from public.product_variants where sku='S6-V')<>8 then raise exception 'Wrong stock';end if;
 if (select count(*) from public.order_items where order_id=oid and quantity=2 and unit_price_snapshot=100.25 and product_name_snapshot='Checkout test')<>1 then raise exception 'Missing snapshots';end if;
 if (select sum(delta) from public.inventory_movements where order_id=oid)<>-2 then raise exception 'Stock log wrong';end if;
 if (select count(*) from public.order_status_history where order_id=oid and new_status='new')<>1 then raise exception 'Status log missing';end if;
end $$;
set local role service_role;
do $$ declare items jsonb:='[{"variant_id":"c6666666-0000-4000-8000-000000000003","quantity":1,"unit_price_cents":10025}]';z uuid:='c6666666-0000-4000-8000-000000000005';begin
 perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address',z,2500,items);
 perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address',z,2500,items);
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address',z,2500,items);raise exception 'Rate cap bypass';exception when sqlstate 'P6004' then null;end;
end $$;
reset role;
set local role anon;
do $$ begin
 begin perform count(*) from public.orders;raise exception 'Anon order read allowed';exception when insufficient_privilege then null;end;
 begin update public.product_variants set stock_quantity=0 where id='c6666666-0000-4000-8000-000000000003';raise exception 'Anon direct stock allowed';exception when insufficient_privilege then null;end;
 if has_table_privilege('anon','public.orders','INSERT') then raise exception 'Direct order insert allowed';end if;
 if has_function_privilege('anon','public.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb)','EXECUTE') or has_function_privilege('authenticated','public.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb)','EXECUTE') then raise exception 'Direct checkout allowed'; end if;
 begin perform public.place_cod_order(gen_random_uuid(),'Test Customer','01000000000','Test address','c6666666-0000-4000-8000-000000000005',2500,'[]');raise exception 'Guest bypass allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;rollback;
select 'PASS: COD gate, validation, correct totals, stock, snapshots, status, retry, privacy, rate limit' as result;