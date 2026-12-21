begin;
insert into auth.users(id,aud,role,email) values('c2222222-0000-4000-8000-000000000001','authenticated','authenticated','s4admin@example.invalid'),('c2222222-0000-4000-8000-000000000002','authenticated','authenticated','s4user@example.invalid');
insert into public.admin_profiles(user_id,role) values('c2222222-0000-4000-8000-000000000001','admin');
insert into public.categories(id,name,slug) values('c2222222-0000-4000-8000-000000000003','Stage 4 test','stage4-test');
select set_config('request.jwt.claim.sub','c2222222-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"c2222222-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}',true);
set local role authenticated;
do $$ begin
 begin perform public.admin_adjust_stock(null,0,5);raise exception 'AAL1 allowed';exception when insufficient_privilege then null;end;
 begin perform public.admin_create_product('S4-P','Test','s4-p','','c2222222-0000-4000-8000-000000000003',null,true,'S4-S','250g',100,5);raise exception 'AAL1 creation allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claims','{"sub":"c2222222-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ declare p uuid;v uuid;v2 uuid; begin
 p:=public.admin_create_product('S4-P','Test','s4-p','','c2222222-0000-4000-8000-000000000003',null,true,'S4-S','250g',100,5);
 select id into v from public.product_variants where product_id=p;
 if (select stock_quantity from public.product_variants where id=v)<>5 then raise exception 'Stock not created';end if;
 if (select sum(delta) from public.inventory_movements where variant_id=v)<>5 then raise exception 'Opening stock not logged';end if;
 perform public.admin_save_variant(v,p,'S4-S','250g',120,true,5,9);
 if (select price from public.product_variants where id=v)<>120 then raise exception 'Price failed';end if;
 if (select sum(delta) from public.inventory_movements where variant_id=v)<>9 then raise exception 'Stock log failed';end if;
 begin perform public.admin_save_variant(v,p,'S4-S','250g',999,true,5,1);raise exception 'Stale allowed';exception when serialization_failure then null;end;
 if (select price from public.product_variants where id=v)<>120 then raise exception 'Atomic rollback failed';end if;
 begin perform public.admin_adjust_stock(v,9,-1);raise exception 'Negative allowed';exception when invalid_parameter_value then null;end;
 begin update public.product_variants set stock_quantity=12 where id=v;raise exception 'Direct stock allowed';exception when insufficient_privilege then null;end;
 v2:=public.admin_save_variant(null,p,'S4-S2','500g',180,true,0,2);
 if (select stock_quantity from public.product_variants where id=v2)<>2 then raise exception 'Second variant failed';end if;
 begin perform public.admin_create_product('S4-ROLLBACK','Bad','s4-rollback','','c2222222-0000-4000-8000-000000000003',null,true,'S4-S','250g',100,5);raise exception 'Duplicate allowed';exception when unique_violation then null;end;
 if exists(select 1 from public.products where product_code='S4-ROLLBACK') then raise exception 'Partial product';end if;
 update public.products set is_active=false where id=p;
end $$;
reset role;
select set_config('request.jwt.claim.sub','c2222222-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"c2222222-0000-4000-8000-000000000002","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ begin
 if exists(select 1 from public.products where product_code='S4-P') then raise exception 'Hidden product leaked';end if;
 begin perform public.admin_save_variant(null,null,'S4-X','bad',10,true,0,10);raise exception 'Nonadmin mutation allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;set local role anon;
do $$ begin
 begin perform public.admin_adjust_stock(null,0,1);raise exception 'Anon allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;rollback;
select 'PASS: Stage 4 atomic creation, stock audit, concurrency, duplicate rollback, MFA and RLS' as result;