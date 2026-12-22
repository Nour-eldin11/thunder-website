begin;
insert into auth.users(id,aud,role,email) values('c8888888-0000-4000-8000-000000000001','authenticated','authenticated','archive-admin@example.invalid'),('c8888888-0000-4000-8000-000000000002','authenticated','authenticated','archive-user@example.invalid');
insert into public.admin_profiles(user_id,role) values('c8888888-0000-4000-8000-000000000001','admin');
insert into public.categories(id,name,slug,is_active) values('c8888888-0000-4000-8000-000000000003','Archive fixture','archive-fixture',true);
insert into public.products(id,product_code,name,slug,category_id,is_active) values('c8888888-0000-4000-8000-000000000004','ARCHIVE-FIXTURE','Archive fixture','archive-fixture','c8888888-0000-4000-8000-000000000003',true);
insert into public.product_variants(id,product_id,sku,label,price,stock_quantity,is_active) values('c8888888-0000-4000-8000-000000000005','c8888888-0000-4000-8000-000000000004','ARCHIVE-FIXTURE-1','250g',100,8,true);
insert into public.inventory_movements(variant_id,delta,reason) values('c8888888-0000-4000-8000-000000000005',8,'opening');
select set_config('request.jwt.claim.sub','c8888888-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"c8888888-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}',true);
set local role authenticated;
do $$ begin
 begin perform public.admin_archive_product('c8888888-0000-4000-8000-000000000004',false);raise exception 'AAL1 archive allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claims','{"sub":"c8888888-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ declare n bigint;begin
 n:=(public.admin_dashboard_metrics()->>'total_products')::bigint;
 perform public.admin_archive_product('c8888888-0000-4000-8000-000000000004',false);
 if not exists(select 1 from public.products where product_code='ARCHIVE-FIXTURE' and archived_at is not null and not is_active) then raise exception 'Archive failed';end if;
 if (public.admin_dashboard_metrics()->>'total_products')::bigint<>n-1 then raise exception 'Metric includes archived product';end if;
 if (select stock_quantity from public.product_variants where sku='ARCHIVE-FIXTURE-1')<>8 then raise exception 'Stock lost';end if;
 if (select sum(delta) from public.inventory_movements where variant_id='c8888888-0000-4000-8000-000000000005')<>8 then raise exception 'History lost';end if;
 begin update public.products set is_active=true where product_code='ARCHIVE-FIXTURE';raise exception 'Archived reactivated directly';exception when check_violation then null;end;
end $$;
reset role;
set local role anon;
do $$ begin
 if exists(select 1 from public.products where product_code='ARCHIVE-FIXTURE') or exists(select 1 from public.product_variants where sku='ARCHIVE-FIXTURE-1') then raise exception 'Archived leaked publicly';end if;
 begin perform public.admin_archive_product('c8888888-0000-4000-8000-000000000004',true);raise exception 'Anon restore allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claim.sub','c8888888-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"c8888888-0000-4000-8000-000000000002","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ begin
 begin perform public.admin_archive_product('c8888888-0000-4000-8000-000000000004',true);raise exception 'Nonadmin restore allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claim.sub','c8888888-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"c8888888-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ begin
 perform public.admin_archive_product('c8888888-0000-4000-8000-000000000004',true);
 if not exists(select 1 from public.products where product_code='ARCHIVE-FIXTURE' and archived_at is null and not is_active) then raise exception 'Restore failed';end if;
 update public.products set is_active=true where product_code='ARCHIVE-FIXTURE';
end $$;
reset role;
set local role anon;
do $$ begin
 if not exists(select 1 from public.products where product_code='ARCHIVE-FIXTURE') then raise exception 'Restored product absent';end if;
end $$;
reset role;rollback;
select 'PASS: archive, restore, history preservation, metrics, guest / non-admin / AAL1 protection' result;