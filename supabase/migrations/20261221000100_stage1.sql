-- THUNDER Stage 1 | Initial schema for a NEW Supabase project.
-- No storefront changes. Checkout writes remain disabled until Stage 6.
begin;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create table public.admin_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  role text not null default 'admin' check (role in ('owner','admin')),
  created_at timestamptz not null default now()
);

create function private.is_admin() returns boolean
language sql stable security definer set search_path = ''
as $$ select exists (
  select 1 from public.admin_profiles a
  where a.user_id = (select auth.uid()) and a.role in ('owner','admin')
) $$;
revoke all on function private.is_admin() from public, anon, authenticated;
grant execute on function private.is_admin() to authenticated;

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  image_url text check (image_url is null or (image_url ~ '^https://' and char_length(image_url) <= 2048)),
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.products (
  id uuid primary key default gen_random_uuid(),
  product_code text not null unique check (product_code ~ '^[A-Z0-9][A-Z0-9_-]{0,63}$'),
  name text not null check (char_length(btrim(name)) between 1 and 200),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  description text not null default '' check (char_length(description) <= 10000),
  category_id uuid not null references public.categories(id) on delete restrict,
  image_url text check (image_url is null or (image_url ~ '^https://' and char_length(image_url) <= 2048)),
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Every sellable item (including single-size products) has a variant.
-- Price, SKU and stock have ONE authoritative home: product_variants.
create table public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete restrict,
  sku text not null unique check (sku ~ '^[A-Z0-9][A-Z0-9_-]{0,63}$'),
  label text not null check (char_length(btrim(label)) between 1 and 100),
  price numeric(12,2) not null check (price > 0 and price < 'Infinity'::numeric),
  stock_quantity integer not null default 0 check (stock_quantity >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index variant_label_per_product on public.product_variants(product_id, lower(btrim(label)));
create table public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete restrict,
  image_url text not null check (image_url ~ '^https://' and char_length(image_url) <= 2048),
  alt_text text not null default '' check (char_length(alt_text) <= 250),
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);
create table public.shipping_zones (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-Z0-9][A-Z0-9_-]{0,63}$'),
  governorate text not null check (char_length(btrim(governorate)) between 1 and 100),
  area text not null default '' check (char_length(area) <= 150),
  fee numeric(12,2) not null check (fee >= 0 and fee < 'Infinity'::numeric),
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index shipping_zone_name on public.shipping_zones(lower(btrim(governorate)),lower(btrim(area)));
create type public.order_status as enum ('new','confirmed','processing','shipped','delivered','cancelled');
create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique default ('TH-' || upper(replace(gen_random_uuid()::text,'-',''))),
  idempotency_key uuid not null unique,
  customer_name text not null check (char_length(btrim(customer_name)) between 2 and 150),
  phone text not null check (phone ~ '^[+0-9 ()-]{7,25}$'),
  address text not null check (char_length(btrim(address)) between 5 and 500),
  shipping_zone_id uuid not null references public.shipping_zones(id) on delete restrict,
  governorate_snapshot text not null,
  area_snapshot text not null default '',
  subtotal numeric(12,2) not null check (subtotal > 0 and subtotal < 'Infinity'::numeric),
  shipping_cost numeric(12,2) not null check (shipping_cost >= 0 and shipping_cost < 'Infinity'::numeric),
  total numeric(12,2) generated always as (subtotal + shipping_cost) stored,
  currency text not null default 'EGP' check (currency = 'EGP'),
  payment_method text not null default 'COD' check (payment_method = 'COD'),
  status public.order_status not null default 'new',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  variant_id uuid not null references public.product_variants(id) on delete restrict,
  product_name_snapshot text not null,
  variant_label_snapshot text not null,
  sku_snapshot text not null,
  unit_price_snapshot numeric(12,2) not null check (unit_price_snapshot > 0 and unit_price_snapshot < 'Infinity'::numeric),
  quantity integer not null check (quantity > 0),
  unique(order_id, variant_id)
);
create table public.inventory_movements (
  id uuid primary key default gen_random_uuid(),
  variant_id uuid not null references public.product_variants(id) on delete restrict,
  order_id uuid references public.orders(id) on delete restrict,
  delta integer not null check (delta <> 0),
  reason text not null check (reason in ('opening','adjustment','order','cancel','return','import')),
  actor_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create table public.order_status_history (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  old_status public.order_status,
  new_status public.order_status not null,
  actor_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create table public.import_batches (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id) on delete set null,
  filename text not null check (char_length(filename) between 1 and 255),
  status text not null default 'pending' check (status in ('pending','processing','completed','failed')),
  rows_total integer not null check (rows_total >= 0),
  rows_added integer not null default 0 check (rows_added >= 0),
  rows_updated integer not null default 0 check (rows_updated >= 0),
  rows_skipped integer not null default 0 check (rows_skipped >= 0),
  rows_failed integer not null default 0 check (rows_failed >= 0),
  created_at timestamptz not null default now(),
  check (rows_added::bigint + rows_updated + rows_skipped + rows_failed <= rows_total)
);
create index products_category on public.products(category_id);
create index product_images_order on public.product_images(product_id, sort_order);
create index orders_status_date on public.orders(status, created_at desc);
create index orders_created on public.orders(created_at desc);
create index orders_zone on public.orders(shipping_zone_id);
create index order_items_variant on public.order_items(variant_id);
create index inventory_variant_date on public.inventory_movements(variant_id, created_at desc);
create index inventory_order on public.inventory_movements(order_id);
create index history_order_date on public.order_status_history(order_id,created_at desc);
create index import_batches_actor on public.import_batches(actor_id);

create function private.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$ begin new.updated_at := now(); return new; end $$;
revoke all on function private.touch_updated_at() from public, anon, authenticated;

-- Explicit grants. Never rely on Supabase's default table privileges.
do $$ declare t text; begin
  foreach t in array array['admin_profiles','categories','products','product_variants','product_images','shipping_zones','orders','order_items','inventory_movements','order_status_history','import_batches'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on table public.%I from public, anon, authenticated',t);
  end loop;
  foreach t in array array['categories','products','product_variants','shipping_zones','orders'] loop
    execute format('create trigger touch_updated_at before update on public.%I for each row execute function private.touch_updated_at()',t);
  end loop;
end $$;

-- Public catalog reads only. Hidden categories hide their products and variants.
grant select on public.categories, public.products, public.product_variants, public.product_images, public.shipping_zones to anon, authenticated;
create policy categories_public_read on public.categories for select to anon, authenticated using (is_active);
create policy products_public_read on public.products for select to anon, authenticated using (
  is_active and exists(select 1 from public.categories c where c.id=category_id and c.is_active)
);
create policy variants_public_read on public.product_variants for select to anon, authenticated using (
  is_active and exists(select 1 from public.products p join public.categories c on c.id=p.category_id
  where p.id=product_id and p.is_active and c.is_active)
);
create policy images_public_read on public.product_images for select to anon, authenticated using (
  exists(select 1 from public.products p join public.categories c on c.id=p.category_id
  where p.id=product_id and p.is_active and c.is_active)
);
create policy zones_public_read on public.shipping_zones for select to anon, authenticated using (is_active);

-- Admin read + catalog edits. Product/variant hard DELETE intentionally disabled.
-- Stage 4 will add atomic stock adjustment and logged bulk import functions.
do $$ declare t text; begin
  foreach t in array array['categories','products','product_variants','product_images','shipping_zones'] loop
    execute format('create policy %I on public.%I for select to authenticated using ((select private.is_admin()))', t||'_admin_read',t);
    execute format('create policy %I on public.%I for insert to authenticated with check ((select private.is_admin()))', t||'_admin_insert',t);
    execute format('create policy %I on public.%I for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()))',t||'_admin_update',t);
  end loop;
end $$;
grant insert, update on public.categories, public.products, public.product_images, public.shipping_zones to authenticated;
-- Stock and SKU changes are intentionally withheld until audited mutations in Stage 4.
grant insert (product_id,sku,label,price,is_active) on public.product_variants to authenticated;
grant update (label,price,is_active) on public.product_variants to authenticated;
grant delete on public.product_images to authenticated;
create policy images_admin_delete on public.product_images for delete to authenticated using ((select private.is_admin()));

grant select on public.admin_profiles to authenticated;
create policy admin_self_read on public.admin_profiles for select to authenticated using (user_id=(select auth.uid()));

-- Read-only operational data now; only vetted functions will mutate these tables.
grant select on public.orders, public.order_items, public.inventory_movements, public.order_status_history, public.import_batches to authenticated;
do $$ declare t text; begin
  foreach t in array array['orders','order_items','inventory_movements','order_status_history','import_batches'] loop
    execute format('create policy %I on public.%I for select to authenticated using ((select private.is_admin()))',t||'_admin_read',t);
  end loop;
end $$;

-- Public product photographs ONLY; never store customer documents here.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('product-images','product-images',true,5242880,array['image/jpeg','image/png','image/webp']);
create policy thunder_images_admin_select on storage.objects for select to authenticated
using (bucket_id='product-images' and (select private.is_admin()));
create policy thunder_images_admin_insert on storage.objects for insert to authenticated
with check (bucket_id='product-images' and (select private.is_admin()));
create policy thunder_images_admin_update on storage.objects for update to authenticated
using (bucket_id='product-images' and (select private.is_admin()))
with check (bucket_id='product-images' and (select private.is_admin()));
create policy thunder_images_admin_delete on storage.objects for delete to authenticated
using (bucket_id='product-images' and (select private.is_admin()));

-- Actual categories present in the approved THUNDER website. No invented prices/stock.
insert into public.categories(name,slug,sort_order) values
('الزيوت الطبيعية','oil',10),('العسل','honey',20),('الأعشاب','herbs',30),('العناية','care',40);
commit;
