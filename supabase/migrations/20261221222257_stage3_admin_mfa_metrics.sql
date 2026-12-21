begin;
-- Preserve public catalog access. Every privileged policy already delegates to this helper.
create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = ''
as $$ select coalesce((select auth.jwt()->>'aal') = 'aal2',false) and exists (
 select 1 from public.admin_profiles a where a.user_id=(select auth.uid()) and a.role in ('owner','admin')
) $$;
revoke all on function private.is_admin() from public, anon, authenticated;
grant execute on function private.is_admin() to authenticated;

-- Invoker RPC: authentication, MFA and RLS enforced; no privileged execution.
create function public.admin_dashboard_metrics() returns jsonb
language plpgsql stable security invoker set search_path = ''
as $$
declare result jsonb;
begin
 if not (select private.is_admin()) then raise exception 'Admin MFA required' using errcode='42501'; end if;
 select jsonb_build_object(
  'total_orders',count(*),
  'total_products',(select count(*) from public.products),
  'pending_orders',count(*) filter (where status in ('new','confirmed','processing','shipped')),
  'delivered_sales',coalesce(sum(total) filter (where status='delivered'),0),
  'status_counts',jsonb_build_object('new',count(*) filter(where status='new'),'confirmed',count(*) filter(where status='confirmed'),'processing',count(*) filter(where status='processing'),'shipped',count(*) filter(where status='shipped'),'delivered',count(*) filter(where status='delivered'),'cancelled',count(*) filter(where status='cancelled'))
 ) into result from public.orders;
 return result;
end $$;
revoke all on function public.admin_dashboard_metrics() from public, anon, authenticated;
grant execute on function public.admin_dashboard_metrics() to authenticated;
commit;