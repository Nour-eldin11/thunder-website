# Stage 4B — CSV import/export
Branch stacks on Stage 4; production main remains unchanged.
Use trusted local preview and real admin MFA as described in Stage 3 docs (branch feature/stage-4b-csv).

## CSV format
Download template in the dashboard or admin/thunder-products-template.csv (UTF-8 BOM).
Header: product_code,name,description,category_slug,image_url,product_active,sku,size,price,stock_quantity,variant_active.
Each record is one size/variant. Repeat exactly the same product metadata for additional sizes. Product code and SKU uppercase ASCII letters/digits, hyphen/underscore. Category slug must already exist (see dashboard list). Positive EGP price with up to two decimals, whole nonnegative quantity, lowercase true/false for visibility, optional HTTPS image URL. Fields with commas/newlines/quotes are quoted; comma and semicolon supported. Blank lines ignored; report row numbers are logical records including header, not physical line numbers.

## Safety
Add-only; existing exact variants are skipped, differing metadata/SKU/size is rejected. Same name within category with different code is rejected on import. No silent overwrites. Use Stage 4 UI for edits or direct image upload. Export includes all variants (including inactive), product data and primary image, not gallery photos or products without a variant. CSV is not a full database backup. Formula-like text is apostrophe-escaped on export and decoded on import.
1 MB file limit, up to 1000 nonblank records per batch. Server previews using a rollback subtransaction then compares row outcomes on confirm; changed reviews require a new preview. Each invalid record rolls back independently. A stable batch UUID handles retries; successful outcome recorded in import_batches including counts and row results. All write paths check admin MFA; audit inventory movements with reason import.

## Verification
Database rollback tests: stage4b_csv.sql (mixed records, dry run, duplicate conflicts, idempotent confirm, MFA, stale preview, stock audit), stage4b_csv_500.sql (500 product records previewed and inserted then rolled back). No sample products committed.
`node tests/csv-core.test.cjs` and `node tests/csv-admin.test.cjs` exercise parsing and mocked UI. Stage 3 and 4 mock regressions pass. Real admin-browser CSV upload/download and responsive display still need verification before production. Password-leak protection advisory remains.
