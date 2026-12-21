begin;
insert into public.categories(id,name,slug,is_active) values('c5555555-0000-4000-8000-000000000001','Cart test','stage5-test',true),('c5555555-0000-4000-8000-000000000002','Hidden test','stage5-hidden',false);
insert into public.products(id,product_code,name,slug,category_id,is_active) values('c5555555-0000-4000-8000-000000000003','S5-P','Test','stage5-product','c5555555-0000-4000-8000-000000000001',true),('c5555555-0000-4000-8000-000000000004','S5-H','Test hidden','stage5-product-hidden','c5555555-0000-4000-8000-000000000001',false),('c5555555-0000-4000-8000-000000000005','S5-C','Hidden category','stage5-product-cat','c5555555-0000-4000-8000-000000000002',true);
insert into public.product_variants(id,product_id,sku,label,price,stock_quantity,is_active) values('c5555555-0000-4000-8000-000000000006','c5555555-0000-4000-8000-000000000003','S5-V','250g',100.25,3,true),('c5555555-0000-4000-8000-000000000007','c5555555-0000-4000-8000-000000000003','S5-VH','500g',200,3,false),('c5555555-0000-4000-8000-000000000008','c5555555-0000-4000-8000-000000000004','S5-VP','250g',100,3,true),('c5555555-0000-4000-8000-000000000009','c5555555-0000-4000-8000-000000000005','S5-VC','250g',100,3,true);
set local role anon;
do $$ begin
 if (select count(*) from public.product_variants where sku like 'S5-%')<>1 then raise exception 'Hidden variants exposed';end if;
 if (select price from public.product_variants where sku='S5-V')<>100.25 or (select stock_quantity from public.product_variants where sku='S5-V')<>3 then raise exception 'Public price or stock unavailable';end if;
 begin update public.product_variants set stock_quantity=0 where sku='S5-V';raise exception 'Anonymous stock write permitted';exception when insufficient_privilege then null;end;
 if has_table_privilege('anon','public.orders','INSERT') then raise exception 'Anonymous order write grant';end if;
end $$;
reset role;rollback;select 'PASS: cart public reads, hidden variants/products/categories, blocked writes' as result;