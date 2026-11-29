# MYOON Seller Portal

React + TypeScript web app for boutique owners and staff. **Stage S1A: frontend foundation, fixture data only.** It does not connect to Supabase and needs no credentials.

## Run

From `C:\Users\Tharun\MYOON` (npm workspace root):

```bash
npm install
npm run dev:fixtures --workspace @myoon/seller-portal
```

Open http://localhost:5174, choose a fixture persona on the sign-in page.

Fixtures (synthetic stores, test OTP codes, personas, the fixture banner) are **opt-in**. Only `--mode fixtures` (`dev:fixtures`, `build:fixtures`, `preview:fixtures`) or `VITE_MYOON_SELLER_BACKEND=fixtures` in development turns them on. Plain `npm run dev` and every release build use the real backend, which is not connected yet, so sign-in and registration refuse with a "not connected" message instead of pretending. Fixture builds go to `dist-fixtures/`; `dist/` only ever holds a release build, and `vite build` refuses to run if `VITE_MYOON_SELLER_BACKEND=fixtures` is set without `--mode fixtures`.

## Checks

```bash
npm run verify --workspace @myoon/seller-portal
npm run test:e2e --workspace @myoon/seller-portal
```

`verify` runs type check, ESLint (zero warnings), Vitest, the release build and the bundle scan (secrets, personal data, and any fixture code or text in `dist/`). `test:e2e` makes its own fixture-preview build in `dist-fixtures/`, serves it, and runs at 360, 768 and 1280 px, writing review screenshots under `../docs/screenshots/`.

Playwright uses the installed **Microsoft Edge** by default because Smart App Control on the owner's PC blocks Playwright's unsigned Chromium. Use `PW_CHANNEL=chromium` elsewhere (CI).

## Structure

```text
src/
  app/          bootstrap, config flag, providers, routes, guards, shell layout
  features/
    auth/       session repository interface, sign-in page
    onboarding/ /apply and /apply/status (placeholders)
    stores/     seller context, active store, store picker
    dashboard/  dashboard repository interface, queries, page
    placeholders.tsx  S1B route placeholders (orders, products, inventory, store, team)
  shared/       UI kit (Button, Panel, Badge, Field, DataTable, States, Icon), styles, formatters
  fixtures/     SYNTHETIC data and fixture repositories; only app/bootstrap.ts may import it
```

## Rules in this codebase

- Screens talk to repository **interfaces** (`features/*/domain`). Fixture implementations live in `src/fixtures`; Supabase adapters will be added in S6 without changing screens.
- The role returned by the seller context only decides what to render. The server must re-check every action. No authorisation decision lives only in the browser.
- No direct table writes, no `supabase.rpc` strings outside repositories (ESLint blocks importing `@supabase/supabase-js` in S1A).
- Money is integer paise from `@myoon/contracts`. Prices, stock and order status are never computed or changed optimistically in the browser.
- Query keys include the user id and store id; sign-out clears the whole cache.
- Fixture mode is labelled on every page by the striped banner.
- Only `VITE_MYOON_*` variables reach the browser. Never put a service-role key or other secret in one.
