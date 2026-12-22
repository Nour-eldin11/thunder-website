-- Only the trusted Edge Function may execute checkout.
revoke all on function public.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb) from public,anon,authenticated;
revoke all on function private.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb) from public,anon,authenticated;
grant usage on schema private to service_role;
grant execute on function public.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb) to service_role;
grant execute on function private.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb) to service_role;
update private.checkout_control set enabled=false where singleton;
