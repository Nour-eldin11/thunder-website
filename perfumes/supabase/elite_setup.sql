-- Run once ONLY on the new, dedicated Elite House project after the shared migrations.
begin;
do $$ begin
 if exists(select 1 from public.products) or exists(select 1 from public.orders)
 or exists(select 1 from public.admin_profiles) then
  raise exception 'Refusing setup: this database is not an empty new store';
 end if;
end $$;
-- Adapt the initial catalog categories, without importing Thunder data.
update public.categories set slug='fragrance',name='العطور',sort_order=10 where slug='oil';
update public.categories set slug='oud',name='العود',sort_order=20 where slug='honey';
update public.categories set is_active=false where slug='herbs';
update public.categories set name='العناية',sort_order=30 where slug='care';
alter table public.orders alter column order_number set default ('EH-' || upper(replace(gen_random_uuid()::text,'-','')));
update private.checkout_control set enabled=false where singleton;
commit;
