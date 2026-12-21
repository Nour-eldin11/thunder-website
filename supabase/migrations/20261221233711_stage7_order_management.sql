-- Stage 7: audited order workflow and one-time inventory restoration.
alter table public.order_status_history add column note text not null default '' check(char_length(note)<=500);
create unique index inventory_cancel_once on public.inventory_movements(order_id,variant_id) where reason='cancel' and order_id is not null;

create function private.change_order_status(p_order uuid,p_expected public.order_status,p_next public.order_status,p_note text default '',p_return_confirmed boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare o public.orders%rowtype; item record; note_text text; restored integer:=0;
begin
 if auth.uid() is null or not private.is_admin() then raise exception using errcode='42501',message='Admin MFA required';end if;
 if p_order is null or p_expected is null or p_next is null then raise exception using errcode='P7001',message='invalid_status';end if;
 note_text:=btrim(coalesce(p_note,''));
 if char_length(note_text)>500 then raise exception using errcode='P7001',message='invalid_note';end if;
 select * into o from public.orders where id=p_order for update;
 if not found then raise exception using errcode='P7001',message='order_not_found';end if;
 -- A retry of an already-completed transition is a no-op, never a second stock change.
 if o.status=p_next then return jsonb_build_object('status',o.status,'changed',false,'restored_quantity',0);end if;
 if o.status<>p_expected then raise exception using errcode='40001',message='order_status_changed';end if;
 if not (
  (o.status='new' and p_next in ('confirmed','cancelled')) or
  (o.status='confirmed' and p_next in ('processing','cancelled')) or
  (o.status='processing' and p_next in ('shipped','cancelled')) or
  (o.status='shipped' and p_next in ('delivered','cancelled'))
 ) then raise exception using errcode='P7001',message='invalid_transition';end if;
 if p_next='cancelled' then
  if char_length(note_text)<2 then raise exception using errcode='P7001',message='cancel_reason_required';end if;
  if o.status='shipped' and p_return_confirmed is distinct from true then raise exception using errcode='P7001',message='return_required';end if;
  -- No restoration without the original checkout debit. Legacy/manual orders need reconciliation.
  if not exists(select 1 from public.order_items where order_id=o.id) or
     exists(select 1 from public.order_items i where i.order_id=o.id and
      coalesce((select sum(m.delta) from public.inventory_movements m where m.order_id=o.id and m.variant_id=i.variant_id and m.reason='order'),0)<>-i.quantity)
     or exists(select 1 from public.inventory_movements where order_id=o.id and reason in ('cancel','return'))
  then raise exception using errcode='P7002',message='stock_audit_mismatch';end if;
  for item in select i.variant_id,i.quantity from public.order_items i where i.order_id=o.id order by i.variant_id loop
   update public.product_variants set stock_quantity=stock_quantity+item.quantity where id=item.variant_id;
   if not found then raise exception using errcode='P7002',message='stock_audit_mismatch';end if;
   insert into public.inventory_movements(variant_id,order_id,delta,reason,actor_id)
    values(item.variant_id,o.id,item.quantity,'cancel',auth.uid());
   restored:=restored+item.quantity;
  end loop;
 end if;
 update public.orders set status=p_next where id=o.id;
 insert into public.order_status_history(order_id,old_status,new_status,actor_id,note)
  values(o.id,o.status,p_next,auth.uid(),note_text);
 return jsonb_build_object('status',p_next,'changed',true,'restored_quantity',restored);
end $$;
revoke all on function private.change_order_status(uuid,public.order_status,public.order_status,text,boolean) from public,anon,authenticated;
grant execute on function private.change_order_status(uuid,public.order_status,public.order_status,text,boolean) to authenticated;
create function public.admin_change_order_status(p_order uuid,p_expected public.order_status,p_next public.order_status,p_note text default '',p_return_confirmed boolean default false)
returns jsonb language sql security invoker set search_path='' as $$
 select private.change_order_status(p_order,p_expected,p_next,p_note,p_return_confirmed)
$$;
revoke all on function public.admin_change_order_status(uuid,public.order_status,public.order_status,text,boolean) from public,anon,authenticated;
grant execute on function public.admin_change_order_status(uuid,public.order_status,public.order_status,text,boolean) to authenticated;
