# Stage 3 – Admin access
This branch builds on Stage 2. Main / production Pages is not changed.

## Local trusted preview
```sh
git clone -b feature/stage-3-admin https://github.com/Nour-eldin11/thunder-website.git
cd thunder-website
python -m http.server 8000 --bind 127.0.0.1
```
Open http://127.0.0.1:8000/admin/ in your own browser. Sign in with the Supabase owner account. On first login, enroll with an authenticator app, retain recovery arrangements securely, and enter the current six-digit code. Do not enter real credentials or MFA secrets into third-party HTML preview sites. No signup is exposed by the UI; disable public signup in Supabase Auth settings before production. No service role key is used in the browser.

## Scope
Arabic RTL dashboard, owner/admin role guard, mandatory TOTP MFA with AAL2 enforced by database RLS, recent orders and actual metrics, sign-out, responsive stylesheet. Delivered sales includes shipping; pending means new/confirmed/processing/shipped. Product, inventory, CSV and order actions are future stages.

## Tests
- `node --check admin/admin.js` and `node --check admin/auth-client.js`
- `node tests/admin-auth.test.cjs` uses a mocked SDK; it does not authenticate with a live account.
- Stage 3 SQL tests run in a rollback transaction on the empty development project; simulate JWT claims to check RLS and metric math. Stage 1 smoke test updated to use AAL2. Do not run fixture tests against production.
- Real browser login, authenticator setup, mobile layout and logout must still be verified on a trusted origin before merging. Review Auth configuration and pin/self-host SDK or add independently verified SRI before production.
- Supabase security advisor warns leaked-password protection is disabled; review options before production.
