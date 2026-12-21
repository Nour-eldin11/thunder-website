# Stage 4 – Product and inventory administration
Branch stacks on Stage 3; production main remains unchanged. Use the trusted local preview instructions in STAGE-3-ADMIN.md with branch feature/stage-4-catalog.

## Features
- Add product and first size atomically, edit name/description/category/main photo/visibility, search and paginate.
- Edit/add sizes, prices and stock. Product codes and SKUs are stable; disable products or variants instead of deleting historical records.
- Stock changes through guarded RPC, locked stock check and audited delta. Stale changes rejected. Latest 100 movements shown.
- Create/edit/hide categories. Existing storefront navigation remains unchanged; dynamic catalog filters show new active categories (up to current 100-category storefront limit).
- Main photo and up to seven gallery photos via HTTPS URL or JPG/PNG/WebP upload (5 MB limit) to public product-images bucket. Do not store private files. Removed photos detach metadata; storage files are not automatically deleted because they may be shared. Failed saves may leave unreferenced files; review storage before deleting.
- No sample prices/products committed to live DB. CSV is Stage 4B.

## Tests
Run node --check admin/catalog-admin.js, node tests/admin-auth.test.cjs and node tests/catalog-admin.test.cjs.
Database rollback test supabase/tests/stage4_catalog_inventory.sql checks authenticated MFA, duplicate rollback, stock audit, stale update rejection, nonadmin and anon denial.
Mock UI tests verify input validation, storage upload call and product/variant creation logic; not live browser tests. Before release verify actual owner login/MFA, storage upload, browser responsive UI and customer catalog end to end using temporary test data, then remove or disable it. Security advisor still warns leaked-password protection disabled. No API secrets placed in frontend.
