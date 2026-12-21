begin;
insert into auth.users(id,aud,role,email) values('c6666666-0000-4000-8000-000000000010','authenticated','authenticated','stage6-test@example.invalid');
insert into public.admin_profiles(user_id,role) values('c6666666-0000-4000-8000-000000000010','admin');
select set_config('request.jwt.claim.sub','c6666666-0000-4000-8000-000000000010',true);
select set_config('request.jwt.claims','{"sub":"c6666666-0000-4000-8000-000000000010","role":"authenticated","aal":"aal1"}',true);
set local role authenticated;
do $$ begin
 begin insert into public.shipping_zones(code,governorate,fee) values('STAGE6-BAD','Test',10);raise exception 'AAL1 allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select set_config('request.jwt.claims','{"sub":"c6666666-0000-4000-8000-000000000010","role":"authenticated","aal":"aal2"}',true);
set local role authenticated;
insert into public.shipping_zones(code,governorate,area,fee,is_active) values('STAGE6-Z','Test','Area',0,true),('STAGE6-H','Test Hidden','Area',10,false);
update public.shipping_zones set fee=25 where code='STAGE6-Z';
reset role;set local role anon;
do $$ begin
 if (select count(*) from public.shipping_zones where code like 'STAGE6-%')<>1 or (select fee from public.shipping_zones where code='STAGE6-Z')<>25 then raise exception 'Shipping visibility wrong';end if;
 begin update public.shipping_zones set fee=0 where code='STAGE6-Z';raise exception 'Anon zone mutation accepted';exception when insufficient_privilege then null;end;
end $$;
reset role;rollback;
select 'PASS: shipping zone admin MFA, free shipping input, public active-only read and blocked mutation' as result;