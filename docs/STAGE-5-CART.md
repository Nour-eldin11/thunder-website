# Stage 5 – Shopping cart
Branch feature/stage-5-cart stacks on Stage 4B; production main is unchanged.
Cart in the main Thunder store only; perfumes subsite is unchanged.
- Header cart count, size and quantity selector in existing product dialog, right-to-left drawer, modify/remove items and display current subtotal in EGP.
- Browser localStorage stores variant ID + quantity only; no customer data or prices. Same browser/origin, not synced to accounts/devices. If storage fails, memory-only fallback.
- Validate from public read-only product_variants API on add/open/refresh/increase. RLS hides inactive variants/products/categories. Unavailable entries remain visible for removal; invalid or offline totals are suppressed. Prices calculated with integer piastres. 50 distinct variants, 99 per variant, also capped by current stock. Quantities are not reserved and checkout must revalidate price, stock, shipment and totals in one server transaction.
- Checkout expressly disabled until Stage 6. Shipping not included in subtotal.
- Main site HTML changed only for header button, cart dialog and stylesheet/script references; existing hero and site sections kept.
## Tests
`node tests/cart-core.test.cjs`, `node tests/cart-ui.test.cjs`, and existing `node tests/catalog.mock.cjs` pass with a simulated API/DOM. Supabase rollback test stage5_cart_reads.sql passed for anonymous reads, hidden rows, and blocked stock/order writes. Actual browser/mobile layout and end-to-end REST test still required; local Chromium executable missing. No new database migration needed.
