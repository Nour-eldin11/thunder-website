begin;
insert into auth.users(id,aud,role,email) values('c3333333-0000-4000-8000-000000000001','authenticated','authenticated','csv-test@example.invalid'),('c3333333-0000-4000-8000-000000000002','authenticated','authenticated','csv-other@example.invalid');
insert into public.admin_profiles(user_id,role) values('c3333333-0000-4000-8000-000000000001','admin');
insert into public.categories(id,name,slug) values('c3333333-0000-4000-8000-000000000003','CSV Test','csv-test');
select set_config('request.jwt.claim.sub','c3333333-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"c3333333-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}',true);
set local role authenticated;
do $$ begin
 begin perform public.admin_import_csv(gen_random_uuid(),'test.csv','[]',true);raise exception 'AAL1 allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claims','{"sub":"c3333333-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ declare
 base jsonb:='{"product_code":"CSV-P","name":"Test CSV","description":"Description","category_slug":"csv-test","image_url":"","product_active":"true","sku":"CSV-S1","size":"250g","price":"100","stock_quantity":"5","variant_active":"true"}';
 payload jsonb; preview jsonb; actual jsonb; replay jsonb; bid uuid:='c3333333-0000-4000-8000-000000000004';
begin
 payload:=jsonb_build_array(base, base||'{"sku":"CSV-S2","size":"500g","price":"180","stock_quantity":"3"}',base,base||'{"sku":"CSV-S3","size":"1kg","price":"-1"}',base||'{"product_code":"CSV-P2","sku":"CSV-S4"}',base||'{"sku":"CSV-S1","stock_quantity":"99"}',base||'{"sku":"CSV-S5","category_slug":"missing"}');
 preview:=public.admin_import_csv(bid,'test.csv',payload,true);
 if (preview->>'added')::int<>2 or (preview->>'skipped')::int<>1 or (preview->>'failed')::int<>4 then raise exception 'Unexpected preview %',preview;end if;
 if exists(select 1 from public.products where product_code like 'CSV-%') or exists(select 1 from public.import_batches where id=bid) then raise exception 'Preview wrote data';end if;
 begin perform public.admin_import_csv(bid,'test.csv',payload,false,'[]');raise exception 'Unconfirmed data written';exception when serialization_failure then null;end;
 if exists(select 1 from public.products where product_code like 'CSV-%') then raise exception 'Mismatched preview wrote data';end if;
 actual:=public.admin_import_csv(bid,'test.csv',payload,false,preview->'rows');
 if actual is distinct from preview then raise exception 'Mismatch';end if;
 if (select count(*) from public.products where product_code like 'CSV-%')<>1 or (select count(*) from public.product_variants where sku like 'CSV-%')<>2 then raise exception 'Unexpected catalog';end if;
 if (select sum(m.delta) from public.inventory_movements m join public.product_variants v on v.id=m.variant_id where v.sku like 'CSV-%' and m.reason='import')<>8 then raise exception 'Stock audit failed';end if;
 if (select rows_failed from public.import_batches where id=bid)<>4 then raise exception 'Batch audit failed';end if;
 replay:=public.admin_import_csv(bid,'test.csv',payload,false,preview->'rows');
 if replay is distinct from actual then raise exception 'Replay failed';end if;
 if (select count(*) from public.inventory_movements m join public.product_variants v on v.id=m.variant_id where v.sku like 'CSV-%')<>2 then raise exception 'Replay duplicated stock';end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub','c3333333-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"c3333333-0000-4000-8000-000000000002","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ begin
 begin perform public.admin_import_csv(gen_random_uuid(),'test.csv','[]',true);raise exception 'Non-admin allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;set local role anon;
do $$ begin
 begin perform public.admin_import_csv(gen_random_uuid(),'test.csv','[]',true);raise exception 'Anon allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;rollback;
select 'PASS: dry-run, CSV validation, duplicates, confirmation, stock audit, replay and MFA' as result;