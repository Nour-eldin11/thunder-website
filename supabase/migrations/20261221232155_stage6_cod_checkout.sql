-- Stage 6: guarded guest COD checkout; closed until pre-production abuse controls and acceptance tests.
create table private.checkout_control (
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false
);
alter table private.checkout_control enable row level security;
revoke all on private.checkout_control from public,anon,authenticated;
insert into private.checkout_control(singleton,enabled) values(true,false);
alter table public.orders add column checkout_request_hash text;
create index orders_phone_created on public.orders(phone,created_at desc);

create function private.checkout_available() returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce((select enabled from private.checkout_control where singleton),false)
$$;
revoke all on function private.checkout_available() from public,anon,authenticated;
grant usage on schema private to anon;
grant execute on function private.checkout_available() to anon,authenticated;
create function public.checkout_available() returns boolean language sql stable security invoker set search_path='' as $$select private.checkout_available()$$;
revoke all on function public.checkout_available() from public,anon,authenticated;
grant execute on function public.checkout_available() to anon,authenticated;

create function private.place_cod_order(p_key uuid,p_name text,p_phone text,p_address text,p_zone uuid,p_shipping_cents bigint,p_items jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 phone_norm text; name_norm text; address_norm text; req_hash text; old_order public.orders%rowtype;
 zone public.shipping_zones%rowtype; item jsonb; variant uuid; qty integer; expected bigint; line_price numeric; line_stock integer;
 prod_name text; variant_label text; variant_sku text; items jsonb:='[]'::jsonb; subtotal numeric:=0; new_order public.orders%rowtype; seen uuid[]:='{}';
begin
 -- Guest route is intentionally public: no client role/identity or monetary claims are trusted.
 -- Existing idempotency keys are accepted only with an exact normalized request hash.
 if p_key is null or p_zone is null or p_shipping_cents is null or p_shipping_cents<0 or p_shipping_cents>999999999999
  or p_name is null or p_phone is null or p_address is null or char_length(p_phone)>40
  or jsonb_typeof(p_items) is distinct from 'array' or octet_length(p_items::text)>20000 then raise exception using errcode='P6001',message='invalid_input';end if;
 if jsonb_array_length(p_items) not between 1 and 50 then raise exception using errcode='P6001',message='invalid_items';end if;
 name_norm:=btrim(p_name);address_norm:=btrim(p_address);
 phone_norm:=regexp_replace(translate(p_phone,'٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789'),'[ ()-]','','g');
 if phone_norm ~ '^\+20[0-9]{10}$' then phone_norm:='0'||substr(phone_norm,4);
 elsif phone_norm ~ '^0020[0-9]{10}$' then phone_norm:='0'||substr(phone_norm,5);end if;
 if char_length(name_norm) not between 2 and 150 or char_length(address_norm) not between 5 and 500 or phone_norm!~'^01[0125][0-9]{8}$'
 or name_norm~'[[:cntrl:]]' or address_norm~'[[:cntrl:]]' then raise exception using errcode='P6001',message='invalid_customer';end if;
 for item in select value from jsonb_array_elements(p_items) loop
  if jsonb_typeof(item) is distinct from 'object' or coalesce(item->>'variant_id','')!~*'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   or coalesce(item->>'quantity','')!~'^[1-9][0-9]?$' or coalesce(item->>'unit_price_cents','')!~'^[1-9][0-9]{0,11}$' then raise exception using errcode='P6001',message='invalid_items';end if;
  variant:=(item->>'variant_id')::uuid;
  if variant=any(seen) then raise exception using errcode='P6001',message='duplicate_variant';end if;
  seen:=array_append(seen,variant);
  items:=items||jsonb_build_array(jsonb_build_object('variant_id',variant,'quantity',(item->>'quantity')::int,'unit_price_cents',(item->>'unit_price_cents')::bigint));
 end loop;
 select jsonb_agg(value order by value->>'variant_id') into items from jsonb_array_elements(items);
 req_hash:=encode(sha256(convert_to(jsonb_build_array(name_norm,phone_norm,address_norm,p_zone,p_shipping_cents,items)::text,'UTF8')),'hex');
 -- Serialized short checkout transaction to protect rate checks and duplicate keys.
 perform pg_advisory_xact_lock(4190601);
 select * into old_order from public.orders where idempotency_key=p_key;
 if found then
  if old_order.checkout_request_hash is distinct from req_hash then raise exception using errcode='P6002',message='idempotency_conflict';end if;
  return jsonb_build_object('order_number',old_order.order_number,'subtotal',old_order.subtotal,'shipping_cost',old_order.shipping_cost,'total',old_order.total);
 end if;
 if not private.checkout_available() then raise exception using errcode='P6003',message='checkout_disabled';end if;
 -- Basic defense against repeated orders; not a substitute for bot protection.
 if (select count(*) from public.orders where phone=phone_norm and created_at>now()-interval '15 minutes')>=3 or
    (select count(*) from public.orders where created_at>now()-interval '1 minute')>=30 then raise exception using errcode='P6004',message='rate_limited';end if;
 select * into zone from public.shipping_zones where id=p_zone and is_active for share;
 if not found then raise exception using errcode='P6005',message='zone_unavailable';end if;
 if zone.fee*100<>p_shipping_cents then raise exception using errcode='P6005',message='shipping_changed';end if;
 -- Lock the authoritative stock and product/category visibility before creating the order.
 for item in select value from jsonb_array_elements(items) loop
  variant:=(item->>'variant_id')::uuid;qty:=(item->>'quantity')::int;expected:=(item->>'unit_price_cents')::bigint;
  select v.price,v.stock_quantity,p.name,v.label,v.sku into line_price,line_stock,prod_name,variant_label,variant_sku
  from public.product_variants v join public.products p on p.id=v.product_id join public.categories c on c.id=p.category_id
  where v.id=variant and v.is_active and p.is_active and c.is_active for update of v for share of p,c;
  if not found then raise exception using errcode='P6005',message='item_unavailable';end if;
  if line_stock<qty then raise exception using errcode='P6005',message='stock_changed';end if;
  if line_price*100<>expected then raise exception using errcode='P6005',message='price_changed';end if;
  subtotal:=subtotal+line_price*qty;
 end loop;
 if subtotal>9999999999.99 or subtotal+zone.fee>9999999999.99 then raise exception using errcode='P6001',message='total_limit';end if;
 insert into public.orders(idempotency_key,customer_name,phone,address,shipping_zone_id,governorate_snapshot,area_snapshot,subtotal,shipping_cost,status,checkout_request_hash)
 values(p_key,name_norm,phone_norm,address_norm,p_zone,zone.governorate,zone.area,subtotal,zone.fee,'new',req_hash) returning * into new_order;
 for item in select value from jsonb_array_elements(items) loop
  variant:=(item->>'variant_id')::uuid;qty:=(item->>'quantity')::int;
  select v.price,p.name,v.label,v.sku into line_price,prod_name,variant_label,variant_sku from public.product_variants v join public.products p on p.id=v.product_id where v.id=variant;
  insert into public.order_items(order_id,variant_id,product_name_snapshot,variant_label_snapshot,sku_snapshot,unit_price_snapshot,quantity)
   values(new_order.id,variant,prod_name,variant_label,variant_sku,line_price,qty);
  update public.product_variants set stock_quantity=stock_quantity-qty where id=variant;
  insert into public.inventory_movements(variant_id,order_id,delta,reason) values(variant,new_order.id,-qty,'order');
 end loop;
 insert into public.order_status_history(order_id,new_status) values(new_order.id,'new');
 return jsonb_build_object('order_number',new_order.order_number,'subtotal',new_order.subtotal,'shipping_cost',new_order.shipping_cost,'total',new_order.total);
end $$;
revoke all on function private.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb) from public,anon,authenticated;
grant execute on function private.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb) to anon,authenticated;
create function public.place_cod_order(p_key uuid,p_name text,p_phone text,p_address text,p_zone uuid,p_shipping_cents bigint,p_items jsonb)
returns jsonb language sql security invoker set search_path='' as $$
 select private.place_cod_order(p_key,p_name,p_phone,p_address,p_zone,p_shipping_cents,p_items)
$$;
revoke all on function public.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb) from public,anon,authenticated;
grant execute on function public.place_cod_order(uuid,text,text,text,uuid,bigint,jsonb) to anon,authenticated;
