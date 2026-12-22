-- Reversible product deletion. Keep variant IDs, order items and inventory audit intact.
alter table public.products add column archived_at timestamptz;
alter table public.products add constraint products_archived_inactive check (archived_at is null or not is_active);
create function public.admin_archive_product(p_id uuid,p_restore boolean)
returns uuid language plpgsql security invoker set search_path='' as $$
declare result uuid;
begin
 if not (select private.is_admin()) then raise exception 'Admin MFA required' using errcode='42501';end if;
 if p_id is null or p_restore is null then raise exception 'Invalid product' using errcode='22023';end if;
 update public.products set archived_at=case when p_restore then null else now() end,is_active=false
 where id=p_id and ((p_restore and archived_at is not null) or (not p_restore and archived_at is null))
 returning id into result;
 if not found then raise exception 'Product not in expected state' using errcode='P0002';end if;
 return result;
end $$;
revoke all on function public.admin_archive_product(uuid,boolean) from public,anon,authenticated;
grant execute on function public.admin_archive_product(uuid,boolean) to authenticated;
create or replace function public.admin_dashboard_metrics() returns jsonb
language plpgsql stable security invoker set search_path = ''
as $$
declare result jsonb;
begin
 if not (select private.is_admin()) then raise exception 'Admin MFA required' using errcode='42501'; end if;
 select jsonb_build_object(
  'total_orders',count(*),
  'total_products',(select count(*) from public.products where archived_at is null),
  'pending_orders',count(*) filter (where status in ('new','confirmed','processing','shipped')),
  'delivered_sales',coalesce(sum(total) filter (where status='delivered'),0),
  'status_counts',jsonb_build_object('new',count(*) filter(where status='new'),'confirmed',count(*) filter(where status='confirmed'),'processing',count(*) filter(where status='processing'),'shipped',count(*) filter(where status='shipped'),'delivered',count(*) filter(where status='delivered'),'cancelled',count(*) filter(where status='cancelled'))
 ) into result from public.orders;
 return result;
end $$;
revoke all on function public.admin_dashboard_metrics() from public, anon, authenticated;
grant execute on function public.admin_dashboard_metrics() to authenticated;
