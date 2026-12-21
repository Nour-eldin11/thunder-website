begin;
insert into auth.users(id,aud,role,email) values('c3333333-0000-4000-8000-000000000001','authenticated','authenticated','csv-test@example.invalid');
insert into public.admin_profiles(user_id,role) values('c3333333-0000-4000-8000-000000000001','admin');
insert into public.categories(id,name,slug) values('c3333333-0000-4000-8000-000000000003','CSV Test','csv-test');
select set_config('request.jwt.claim.sub','c3333333-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"c3333333-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ declare payload jsonb; p jsonb; a jsonb; bid uuid:=gen_random_uuid(); begin
 select jsonb_agg(jsonb_build_object('product_code','CSV-L'||n,'name','CSV Large '||n,'description','','category_slug','csv-test','image_url','','product_active','true','sku','CSV-LS'||n,'size','Default','price','12.50','stock_quantity','3','variant_active','true') order by n) into payload from generate_series(1,500) n;
 p:=public.admin_import_csv(bid,'large.csv',payload,true);
 if (p->>'added')::int<>500 then raise exception 'Large preview failed %',p;end if;
 if exists(select 1 from public.products where product_code like 'CSV-L%') then raise exception 'Preview persisted';end if;
 a:=public.admin_import_csv(bid,'large.csv',payload,false,p->'rows');
 if (a->>'added')::int<>500 or (select count(*) from public.products where product_code like 'CSV-L%')<>500 then raise exception 'Large batch failed';end if;
end $$;reset role;rollback;
select 'PASS: 500 product rows previewed and imported, transaction rolled back' as result;