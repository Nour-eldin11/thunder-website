# THUNDER – Stage 1 / Supabase setup

Scope: THUNDER only. Leave /perfumes untouched. EGP, guest COD, zone-based shipping, separate variants (including a single default variant for products without sizes). Existing site remains unchanged. This branch is development only.

## Apply to a new project
1. In https://supabase.com/dashboard create `thunder-store` in your organization, Free for development. Choose a nearby available region. Keep the database password private.
2. In SQL Editor, run the complete migration both files in `supabase/migrations/` in timestamp order, once, on a blank project. It is transactional. If using CLI instead, apply the migration using the CLI; do not apply it both ways.
3. Run the complete `supabase/tests/stage1_smoke.sql` in SQL Editor as the postgres role. It inserts fictitious records inside a transaction and rolls them back. Expected last result: PASS. If anything fails, stop; investigate the error before proceeding. An unsuccessful run is not a pass.
4. In Authentication settings disable public email signups (guest customers will not need accounts). In Authentication > Users create the owner account privately, confirming the email if appropriate. Copy its user UUID, not its password.
5. In SQL Editor, run the following with the verified owner UUID replacing the placeholder:
   `insert into public.admin_profiles(user_id, role) values ('OWNER_AUTH_USER_UUID', 'owner');`
   Verify `select user_id, role from public.admin_profiles;` and confirm only authorized administrators appear. Set MFA for the owner in Stage 3 before live use.
6. In Project Settings / Connect locate the Project URL and publishable key (or legacy anon key). Never publish the database password, secret key, or service_role key. Do not put any customer data into the public GitHub repository.
7. Configure real delivery zones and prices only after the owner confirms them. No made-up shipping rates or sellable inventory are seeded.

## Schema
- products = parent listing, product_code; product_variants = unique normalized SKU, size label, price, stock. Each product needs at least one active variant to be sellable. Stage 2 must not show a purchasable card until it has an active variant.
- categories and shipping_zones seeded only with actual category names; no zones are enabled yet.
- orders store COD, EGP, server-generated total and address/shipping snapshots; order_items store variant/name/price snapshots.
- Product image bucket is public for display, admin-only write, 5 MiB maximum JPEG/PNG/WebP. Do not upload private information.
- Anonymous users read only active catalog, variants, images and zones. Stock quantity is publicly readable at this stage; if private stock is required, change the public API to a restricted projection before launch.
- Authenticated non-admins get only public catalog access. Admins can read order and inventory data, but cannot grant themselves roles, directly change stock or order status or hard-delete historical products. Stock changes, imports, order transitions and checkout requests will use transactional server-validated functions in later stages.
- CSV: product_code groups rows, sku identifies a variant, variant_label represents size, price and stock belong to variant. Import details and preview implemented during Stage 4B, not now.
- Future checkout Edge Function + restricted DB RPC: validate current price, active zone and variant, lock inventory, idempotency, atomic order/items/stock/history transaction, abuse controls.

## Verification status
On the thunder-store development project both migrations were applied and the rollback smoke tests returned PASS twice. Security Advisor had no findings; two missing foreign-key indexes and five overlapping read policies were resolved. Only new, unused-index informational notices remain. Auth owner provisioning and disabling public signups are still pending. Do not rerun the applied migrations manually. No database credentials are included. Do not merge into the current production branch before review.
