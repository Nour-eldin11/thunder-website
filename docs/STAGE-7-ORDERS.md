# Stage 7 — Admin order management
Branch feature/stage-7-orders stacks on Stage 6. Production main and checkout launch gate are unchanged.

## Admin features
- Paginated incoming-order list, manual refresh, status filter and search by order number, phone or customer name.
- Customer name, phone, click-to-call link, delivery address, zone snapshots, product/size/SKU and price snapshots, item quantities, subtotal, shipping and total.
- Status changes through authenticated MFA-only RPC. New → Confirmed → Processing → Shipped → Delivered; cancellation allowed before delivery. Delivered/cancelled are terminal. No post-delivery return workflow in version 1.
- Cancellation requires a reason; shipped orders can be cancelled only after admin confirms goods physically returned. Exact checkout debit is validated. Order and inventory locks, unique cancellation movement index, audit history and rollback protect against duplicate restoration or partial cancellation. A repeated successful status request is a no-op.
- Status history includes note, timestamp and authenticated actor in the database. Dashboard metrics refresh on navigation to overview; only delivered orders count in delivered sales (shipping included).
- No sensitive customer data in local storage, no guest order access, no direct status update grant, no order deletion. Client-side rendered data cleared on logout/navigation.

## Verification
`node tests/orders-admin.test.cjs` and existing admin-auth mock tests pass. Supabase rollback test stage7_orders.sql created three real transactional test orders via checkout, exercised all allowed forward states, invalid/stale/unauthorized transitions, two-variant cancellation, duplicate retry, shipped-return confirmation, terminal states, ledger/history and dashboard delivery totals. Verified no fixture orders, movements or history persisted. Independent parallel concurrency, actual browser admin login/MFA, mobile UI, live checkout API and final production acceptance remain for Stage 8.
Supabase security advisor still reports leaked-password protection disabled. Private checkout control RLS with no policy is intentionally deny-by-default. Checkout enabled=false; do not enable without real zones/catalog and server-side abuse prevention.
