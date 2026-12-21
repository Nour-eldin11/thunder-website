begin;
insert into auth.users(id,aud,role,email,created_at,updated_at) values ('b8465af0-78bd-4af7-aabc-229852afcc80','authenticated','authenticated','stage3-owner@example.invalid',now(),now());
insert into public.admin_profiles(user_id,role) values ('b8465af0-78bd-4af7-aabc-229852afcc80','owner');
insert into public.shipping_zones(id,code,governorate,fee,is_active) values ('b8465af0-78bd-4af7-aabc-229852afcc77','STAGE3-TEST','Test',25,false);
insert into public.orders(idempotency_key,customer_name,phone,address,shipping_zone_id,governorate_snapshot,subtotal,shipping_cost,status) values
('b8465af0-78bd-4af7-aabc-229852afcc78','Test Customer','01000000000','Test address','b8465af0-78bd-4af7-aabc-229852afcc77','Test',100,25,'new'),
('b8465af0-78bd-4af7-aabc-229852afcc79','Test Customer','01000000000','Test address','b8465af0-78bd-4af7-aabc-229852afcc77','Test',175,25,'delivered');
select set_config('request.jwt.claim.sub','b8465af0-78bd-4af7-aabc-229852afcc80',true);
select set_config('request.jwt.claims','{"sub":"b8465af0-78bd-4af7-aabc-229852afcc80","role":"authenticated","aal":"aal1"}',true);
set local role authenticated;
do $$ begin
 if private.is_admin() then raise exception 'AAL1 authorized'; end if;
 if (select count(*) from public.orders)<>0 then raise exception 'AAL1 order leak'; end if;
 if (select count(*) from public.admin_profiles where role='owner' and user_id='b8465af0-78bd-4af7-aabc-229852afcc80')<>1 then raise exception 'Owner onboarding profile unavailable'; end if;
 begin perform public.admin_dashboard_metrics();raise exception 'AAL1 metrics leak';exception when insufficient_privilege then null;end;
 begin insert into public.categories(name,slug) values ('Bad','stage3-bad');raise exception 'AAL1 write allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claims','{"sub":"b8465af0-78bd-4af7-aabc-229852afcc80","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ declare m jsonb; begin
 if not private.is_admin() then raise exception 'AAL2 owner denied'; end if;
 m:=public.admin_dashboard_metrics();
 if (m->>'total_orders')::integer<>2 or (m->>'pending_orders')::integer<>1 or (m->>'delivered_sales')::numeric<>200 then raise exception 'Wrong metrics %',m; end if;
 if (select count(*) from public.orders)<>2 then raise exception 'Owner reads failed'; end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub','b8465af0-78bd-4af7-aabc-229852afcc88',true);
select set_config('request.jwt.claims','{"sub":"b8465af0-78bd-4af7-aabc-229852afcc88","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
do $$ begin
 if private.is_admin() then raise exception 'Non-admin authorized'; end if;
 if (select count(*) from public.orders)<>0 then raise exception 'Non-admin order leak'; end if;
 begin perform public.admin_dashboard_metrics();raise exception 'Non-admin metrics leak';exception when insufficient_privilege then null;end;
end $$;
reset role;set local role anon;
do $$ begin
 if (select count(*) from public.categories)<>4 then raise exception 'Public catalog unavailable';end if;
 begin perform public.admin_dashboard_metrics();raise exception 'Anon metrics leak';exception when insufficient_privilege then null;end;
end $$;
reset role;rollback;
select 'PASS: MFA gates, dashboard totals, non-admin and public access; fixtures rolled back' as result;