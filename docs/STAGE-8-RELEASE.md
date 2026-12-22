# Stage 8 — release preparation (not published)
The main branch and existing live site must remain unchanged until the owner approves launch. Checkout is disabled in the database. No real catalog, shipping rates or orders have been entered.

## Changes
- Guest checkout now requires a Cloudflare Turnstile token and passes through the thunder-checkout Supabase Edge Function.
- Direct execution of place_cod_order is revoked for anon and authenticated roles; trusted service_role only.
- The server validates CAPTCHA hostname and action, whitelists RPC arguments, limits payload size, and returns no customer PII.
- Browser retries reuse the same order idempotency key with a new CAPTCHA token.

## Owner setup (do not commit or share secrets)
1. Create a Managed Turnstile widget for nour-eldin11.github.io.
2. In Supabase project Edge Functions > Secrets add TURNSTILE_SITE_KEY and TURNSTILE_SECRET_KEY. Never put the secret key in frontend code or a Git commit.
3. Import approved products, images, variants, stock and shipping zones from the admin dashboard. Confirm prices are EGP.
4. Verify real owner login, MFA enrollment/challenge, sign out, and denial for non-admin users. Disable self-registration if not needed. Leaked-password protection is currently disabled; enable if supported by the chosen plan.
5. Run browser checks on desktop and mobile, real CAPTCHA success/failure, real order lifecycle including cancellation and stock restoration, and CSV import/export. Test on a controlled staging setup before accepting live orders.
6. With owner approval only, merge to main, check GitHub Pages and enable checkout after the acceptance tests pass. Keep a database backup and rollback plan. If issues occur, shut the checkout gate first and revert frontend if necessary.

## Verification
Run Node 24: `for file in tests/*.test.cjs; do node "$file" || exit 1; done`. The SQL tests use rollback fixtures and must run on an isolated or closed checkout database. Live CAPTCHA, real browser MFA, and real mobile acceptance are not yet verified.
