# Stage 2 – Dynamic storefront (development only)

The existing THUNDER hero, category cards, story, footer and perfumes page are unchanged. The catalog now loads active categories and active products with active variants using the public Supabase Data API. It supports name search, filtering, 12-product pagination, detail dialog, variant prices/availability, empty/error states, retry and existing WhatsApp contact. No ordering or cart is enabled yet. The project has 4 categories, but no real products/prices/stock have been provided. Do not publish until real items are entered and the storefront is tested in a browser.

## Files
- index.html: catalog markup and references; preserved mobile navigation/year script.
- css/catalog.css: responsive catalog-only styling.
- js/supabase-client.js: read-only REST wrapper, uses only the publishable key.
- js/catalog.js: safe DOM rendering, filters/search/pagination and product details.
- tests/catalog.mock.cjs: mock DOM/REST unit/integration test with fictitious items, run `node tests/catalog.mock.cjs`.

## Verified
- Supabase SQL test: confirmed owner authorization and anon catalog RLS reads PASS.
- JS syntax check and mock DOM/API test PASS (pagination, filtering, search, detail variant prices and stock, text injection prevention, retry, publishable-key header).
- Existing hero/header/story/footer unchanged at source level except added stylesheet and scripts.
- Real Chrome browser + live Supabase REST integration PASS on isolated HTML preview with 5 temporary products and 7 variants: catalog count, actual categories, search, variant selection (100→180 EGP), out-of-stock selection, and empty state.
- Responsive Chrome viewport test PASS at 1536px desktop and 390px mobile: 2-column mobile grid, visible mobile menu, no horizontal overflow, detail dialog within screen.
- Temporary fixtures deleted after tests; verified 0 products, 0 variants, 4 categories and 0 orders. Preview host was a temporary read-only HTML preview of the development commit; not a production deployment.
- Pagination/retry tested with simulated data in the mock tests, not hundreds of live records. Production hosting and physical device tests remain for Stage 8.
- Disable public email signups in Supabase Authentication settings before launch; enforce MFA in Stage 3.

## Next
Stage 3: auth and admin dashboard. Stage 4: real product/variant management, approved prices and stock, storage uploads. Stage 5: cart.
