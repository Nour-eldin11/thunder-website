-- Stage 4B: server-validated CSV batches, dry-run rollback, and idempotent confirmation.
alter table public.import_batches add column result jsonb, add column request_hash text;

create function private.import_catalog_csv(p_batch uuid,p_filename text,p_rows jsonb,p_preview boolean,p_expected jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r jsonb; n integer:=0; p public.products%rowtype; v public.product_variants%rowtype;
 c uuid; product_id uuid; variant_id uuid; product_code text; sku text; nm text; descr text; cat text; img text; lbl text;
 price numeric; qty integer; pa boolean; va boolean;
 state text; detail text; records jsonb:='[]'::jsonb; result jsonb; old public.import_batches%rowtype; fingerprint text;
 added integer:=0; skipped integer:=0; failed integer:=0;
begin
 if auth.uid() is null or not private.is_admin() then raise exception 'Admin MFA required' using errcode='42501'; end if;
 if p_batch is null or p_filename is null or char_length(btrim(p_filename)) not between 1 and 255 or p_preview is null or
    jsonb_typeof(p_rows) is distinct from 'array' or octet_length(p_rows::text)>2500000 then raise exception 'Invalid batch' using errcode='22023'; end if;
 if jsonb_array_length(p_rows) not between 1 and 1000 then raise exception 'Batch limit 1-1000 rows' using errcode='22023'; end if;
 fingerprint:=md5(p_filename||':'||p_rows::text);
 -- serialize imports; normal admin edits still protected by uniqueness and row locks
 perform pg_advisory_xact_lock(4190402);
 if not p_preview then
   select * into old from public.import_batches where id=p_batch;
   if found then
     if old.actor_id is distinct from auth.uid() or old.request_hash is distinct from fingerprint or old.result is null then raise exception 'Batch conflict' using errcode='22023'; end if;
     return old.result;
   end if;
   if jsonb_typeof(p_expected) is distinct from 'array' then raise exception 'Preview is required' using errcode='22023'; end if;
 end if;
 begin
  for r in select value from jsonb_array_elements(p_rows) loop
   n:=n+1; state:='added';detail:='added';
   begin
    if jsonb_typeof(r) is distinct from 'object' then raise exception using errcode='P4001',message='invalid_row';end if;
    product_code:=btrim(coalesce(r->>'product_code',''));sku:=btrim(coalesce(r->>'sku',''));nm:=btrim(coalesce(r->>'name',''));descr:=coalesce(r->>'description','');cat:=btrim(coalesce(r->>'category_slug',''));img:=nullif(btrim(coalesce(r->>'image_url','')),'');lbl:=btrim(coalesce(r->>'size',''));
    if product_code!~'^[A-Z0-9][A-Z0-9_-]{0,63}$' or sku!~'^[A-Z0-9][A-Z0-9_-]{0,63}$' then raise exception using errcode='P4001',message='invalid_code';end if;
    if char_length(nm) not between 1 and 200 or char_length(descr)>10000 or char_length(lbl) not between 1 and 100 then raise exception using errcode='P4001',message='invalid_text';end if;
    if coalesce(r->>'price','')!~'^[0-9]{1,10}(\.[0-9]{1,2})?$' then raise exception using errcode='P4001',message='invalid_price';end if;
    price:=(r->>'price')::numeric;if price<=0 then raise exception using errcode='P4001',message='invalid_price';end if;
    if coalesce(r->>'stock_quantity','')!~'^[0-9]{1,10}$' or (r->>'stock_quantity')::numeric>2147483647 then raise exception using errcode='P4001',message='invalid_stock';end if;
    qty:=(r->>'stock_quantity')::integer;
    if coalesce(r->>'product_active','') not in ('true','false') or coalesce(r->>'variant_active','') not in ('true','false') then raise exception using errcode='P4001',message='invalid_active';end if;
    pa:=(r->>'product_active')::boolean;va:=(r->>'variant_active')::boolean;
    if img is not null and (char_length(img)>2048 or img!~'^https://[^[:space:]/?#@]+([/?#][^[:space:]]*)?$') then raise exception using errcode='P4001',message='invalid_image';end if;
    select id into c from public.categories where slug=cat;
    if not found then raise exception using errcode='P4001',message='unknown_category';end if;
    select * into p from public.products x where x.product_code=import_catalog_csv.product_code for update;
    if found then
     product_id:=p.id;
     if p.name is distinct from nm or p.description is distinct from descr or p.category_id is distinct from c or p.image_url is distinct from img or p.is_active is distinct from pa then raise exception using errcode='P4001',message='product_conflict';end if;
    else
     if exists(select 1 from public.products x where x.category_id=c and lower(btrim(x.name))=lower(nm)) then raise exception using errcode='P4001',message='name_conflict';end if;
     insert into public.products(product_code,name,slug,description,category_id,image_url,is_active) values(product_code,nm,'csv-'||lower(replace(product_code,'_','-'))||'-'||substr(md5(product_code),1,8),descr,c,img,pa) returning id into product_id;
    end if;
    select * into v from public.product_variants x where x.sku=import_catalog_csv.sku for update;
    if found then
     if v.product_id=product_id and v.label=lbl and v.price=price and v.stock_quantity=qty and v.is_active=va then state:='skipped';detail:='duplicate_exact';
     else raise exception using errcode='P4001',message='sku_conflict';end if;
    else
     if exists(select 1 from public.product_variants x where x.product_id=import_catalog_csv.product_id and lower(btrim(x.label))=lower(lbl)) then raise exception using errcode='P4001',message='label_conflict';end if;
     insert into public.product_variants(product_id,sku,label,price,stock_quantity,is_active) values(product_id,sku,lbl,price,qty,va) returning id into variant_id;
     if qty>0 then insert into public.inventory_movements(variant_id,delta,reason,actor_id) values(variant_id,qty,'import',auth.uid());end if;
    end if;
   exception when sqlstate 'P4001' then state:='failed';detail:=sqlerrm;
    when unique_violation then state:='failed';detail:='duplicate_conflict';
    when check_violation or not_null_violation or foreign_key_violation or numeric_value_out_of_range or invalid_text_representation then state:='failed';detail:='invalid_data';
   end;
   if state='added' then added:=added+1;elsif state='skipped' then skipped:=skipped+1;else failed:=failed+1;end if;
   records:=records||jsonb_build_array(jsonb_build_object('row',n+1,'status',state,'detail',detail));
  end loop;
  result:=jsonb_build_object('added',added,'skipped',skipped,'failed',failed,'total',n,'rows',records);
  if p_preview then raise exception using errcode='P4444',message='preview rollback';end if;
  if records is distinct from p_expected then raise exception using errcode='40001',message='Catalog changed; preview again';end if;
  insert into public.import_batches(id,actor_id,filename,status,rows_total,rows_added,rows_skipped,rows_failed,result,request_hash)
  values(p_batch,auth.uid(),p_filename,'completed',n,added,skipped,failed,result,fingerprint);
 exception when sqlstate 'P4444' then
  if not p_preview then raise;end if;
 end;
 return result;
end $$;
revoke all on function private.import_catalog_csv(uuid,text,jsonb,boolean,jsonb) from public,anon,authenticated;
grant execute on function private.import_catalog_csv(uuid,text,jsonb,boolean,jsonb) to authenticated;

create function public.admin_import_csv(p_batch uuid,p_filename text,p_rows jsonb,p_preview boolean,p_expected jsonb default null)
returns jsonb language sql security invoker set search_path='' as $$
 select private.import_catalog_csv(p_batch,p_filename,p_rows,p_preview,p_expected)
$$;
revoke all on function public.admin_import_csv(uuid,text,jsonb,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.admin_import_csv(uuid,text,jsonb,boolean,jsonb) to authenticated;
