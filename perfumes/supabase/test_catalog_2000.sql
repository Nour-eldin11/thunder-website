-- Dedicated test project only; test fixtures and CSV import history are rolled back.
-- This measures SQL/RLS behavior, not browser or production traffic.
begin;
insert into auth.users(id,aud,role,email) values('e2000000-0000-4000-8000-000000000001','authenticated','authenticated','elite-load-test@example.invalid');
insert into public.admin_profiles(user_id,role) values('e2000000-0000-4000-8000-000000000001','admin');
insert into public.categories(id,name,slug) values('e2000000-0000-4000-8000-000000000002','ELITE test only','elite-load-test');
select set_config('request.jwt.claim.sub','e2000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"e2000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ declare payload jsonb; preview jsonb; confirmed jsonb; batch_id uuid; st timestamptz; batch_no int; begin
 for batch_no in 0..1 loop
  batch_id:=gen_random_uuid();
  select jsonb_agg(jsonb_build_object('product_code','EH-LOAD-'||n,'name','Elite Test Perfume '||lpad(n::text,4,'0'),'description','Synthetic performance fixture','category_slug','elite-load-test','image_url','','product_active','true','sku','EH-LOAD-SKU-'||n,'size','50ml','price','150.00','stock_quantity','10','variant_active','true') order by n)
  into payload from generate_series(batch_no*1000+1,(batch_no+1)*1000) n;
  st:=clock_timestamp();
  preview:=public.admin_import_csv(batch_id,'elite-load.csv',payload,true);
  if (preview->>'added')::int<>1000 then raise exception 'Preview failed: added %, failed %',preview->>'added',preview->>'failed';end if;
  if (select count(*) from public.products where product_code like 'EH-LOAD-%')<>batch_no*1000 then raise exception 'Preview persisted';end if;
  raise notice 'CSV preview batch %: % ms',batch_no+1,round(extract(epoch from clock_timestamp()-st)*1000);
  st:=clock_timestamp();
  confirmed:=public.admin_import_csv(batch_id,'elite-load.csv',payload,false,preview->'rows');
  if (confirmed->>'added')::int<>1000 then raise exception 'Import failed';end if;
  raise notice 'CSV confirmed batch %: % ms',batch_no+1,round(extract(epoch from clock_timestamp()-st)*1000);
  if public.admin_import_csv(batch_id,'elite-load.csv',payload,false,preview->'rows') is distinct from confirmed then raise exception 'Import is not idempotent';end if;
 end loop;
 if (select count(*) from public.products where product_code like 'EH-LOAD-%')<>2000 then raise exception 'Expected 2000 products';end if;
end $$;
reset role;
-- Clear administrator JWT claims before exercising the public role.
select set_config('request.jwt.claim.sub','',true);
select set_config('request.jwt.claims','{"role":"anon"}',true);
set local role anon;
do $$ begin
 if (select count(*) from public.products where category_id='e2000000-0000-4000-8000-000000000002')<>2000 then raise exception 'Public catalog incomplete';end if;
 if (select count(*) from (select p.id from public.products p where p.category_id='e2000000-0000-4000-8000-000000000002' and exists(select 1 from public.product_variants v where v.product_id=p.id and v.is_active) order by p.name,p.id limit 13 offset 1980) s)<>13 then raise exception 'Pagination failed';end if;
 if (select count(*) from public.products where name ilike '%Perfume 1999%' and category_id='e2000000-0000-4000-8000-000000000002')<>1 then raise exception 'Search failed';end if;
 if public.checkout_available() then raise exception 'Public checkout must stay closed';end if;
 if has_table_privilege(current_user,'public.orders','SELECT') or has_function_privilege(current_user,'public.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb)','EXECUTE') then raise exception 'Public access to sensitive order operation';end if;
end $$;
explain (analyze,buffers)
select p.id,p.name,p.image_url from public.products p
where p.is_active and p.category_id='e2000000-0000-4000-8000-000000000002'
and exists(select 1 from public.product_variants v where v.product_id=p.id and v.is_active)
order by p.name,p.id limit 13;
reset role;
rollback;
select 'PASS: 2000 synthetic products, two 1000-row CSV batches, search, pagination, access control; fixture data rolled back' as result;
