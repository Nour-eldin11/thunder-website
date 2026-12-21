-- Stage 4: stock is changed only through an audited, concurrency-safe operation.
create function private.adjust_stock(p_variant uuid,p_expected integer,p_quantity integer)
returns integer language plpgsql security definer set search_path='' as $$
declare old_qty integer;
begin
 if not private.is_admin() or auth.uid() is null then raise exception 'Admin MFA required' using errcode='42501'; end if;
 if p_expected is null or p_quantity is null or p_quantity<0 or p_expected<0 then raise exception 'Invalid stock quantity' using errcode='22023'; end if;
 select stock_quantity into old_qty from public.product_variants where id=p_variant for update;
 if not found then raise exception 'Variant not found' using errcode='P0002'; end if;
 if old_qty<>p_expected then raise exception 'Stock changed; reload before saving' using errcode='40001'; end if;
 if old_qty<>p_quantity then
  update public.product_variants set stock_quantity=p_quantity where id=p_variant;
  insert into public.inventory_movements(variant_id,delta,reason,actor_id)
   values(p_variant,p_quantity-old_qty,'adjustment',auth.uid());
 end if;
 return p_quantity;
end $$;
revoke all on function private.adjust_stock(uuid,integer,integer) from public,anon,authenticated;
grant execute on function private.adjust_stock(uuid,integer,integer) to authenticated;

create function public.admin_adjust_stock(p_variant uuid,p_expected integer,p_quantity integer)
returns integer language sql security invoker set search_path='' as $$
 select private.adjust_stock(p_variant,p_expected,p_quantity)
$$;
revoke all on function public.admin_adjust_stock(uuid,integer,integer) from public,anon,authenticated;
grant execute on function public.admin_adjust_stock(uuid,integer,integer) to authenticated;

-- Product and its first variant are committed together, including initial stock.
create function public.admin_create_product(
 p_code text,p_name text,p_slug text,p_description text,p_category uuid,p_image text,p_active boolean,
 p_sku text,p_label text,p_price numeric,p_quantity integer)
returns uuid language plpgsql security invoker set search_path='' as $$
declare product uuid; variant uuid;
begin
 if not private.is_admin() then raise exception 'Admin MFA required' using errcode='42501'; end if;
 insert into public.products(product_code,name,slug,description,category_id,image_url,is_active)
 values(p_code,p_name,p_slug,p_description,p_category,p_image,p_active) returning id into product;
 insert into public.product_variants(product_id,sku,label,price) values(product,p_sku,p_label,p_price) returning id into variant;
 perform private.adjust_stock(variant,0,p_quantity);
 return product;
end $$;
revoke all on function public.admin_create_product(text,text,text,text,uuid,text,boolean,text,text,numeric,integer) from public,anon,authenticated;
grant execute on function public.admin_create_product(text,text,text,text,uuid,text,boolean,text,text,numeric,integer) to authenticated;

-- Variant metadata and stock commit together. SKU is a stable identifier.
create function public.admin_save_variant(p_id uuid,p_product uuid,p_sku text,p_label text,p_price numeric,p_active boolean,p_expected integer,p_quantity integer)
returns uuid language plpgsql security invoker set search_path='' as $$
declare variant uuid;
begin
 if not private.is_admin() then raise exception 'Admin MFA required' using errcode='42501'; end if;
 if p_id is null then
  insert into public.product_variants(product_id,sku,label,price,is_active) values(p_product,p_sku,p_label,p_price,p_active) returning id into variant;
  perform private.adjust_stock(variant,0,p_quantity);
 else
  update public.product_variants set label=p_label,price=p_price,is_active=p_active where id=p_id and product_id=p_product returning id into variant;
  if not found then raise exception 'Variant not found' using errcode='P0002'; end if;
  perform private.adjust_stock(variant,p_expected,p_quantity);
 end if;
 return variant;
end $$;
revoke all on function public.admin_save_variant(uuid,uuid,text,text,numeric,boolean,integer,integer) from public,anon,authenticated;
grant execute on function public.admin_save_variant(uuid,uuid,text,text,numeric,boolean,integer,integer) to authenticated;
