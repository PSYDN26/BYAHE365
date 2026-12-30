# BYAHE365 — Playwright Automated Testing Report

- **Branch / Commit tested:** `feat/free-kyc-cod` @ `206b692`
- **Date:** 2026-12-24 (Manila) / 2026-12-24 01:13 UTC
- **Tool / Harness:** Antigravity (Headless Chromium via Playwright `1.65.2`)
- **Test Script:** `tools/playwright/test_web_apps.py`
- **Builds Tested:** Local release web builds compiled from `206b692`:
  - `apps/customer/build/web` (`flutter build web --release --dart-define-from-file=../../env/staging.json`)
  - `apps/web/build/web` (`flutter build web --release --dart-define-from-file=../../env/staging.json`)
- **Result:** **8 / 8 Playwright E2E test methods passed** (`80.86s`, 0 failures, 0 uncaught page errors, 0 unexpected console errors, **0 forbidden SMS/OTP calls**).

## Safety & Isolation Notes

- All Supabase Auth, PostgREST (`core` / `food`), Storage, and map-tile requests were deterministically intercepted via Playwright `page.route()`.
- A hard network guard aborts and fails any test that attempts a request to `otp-ticket`, `sms-send`, `notify-send`, `/auth/v1/otp`, `/auth/v1/signup`, `/auth/v1/verify`, or `/auth/v1/recover`.
- **Zero live SMS/OTPs** were sent and **zero writes** were made to `byahe365-staging` (`jpvzoqzzxdulxlvomofe`).
- No real KYC documents, secrets, or user PII were used.

---

## 1. What WAS Tested (Playwright E2E Evidence)

| # | App | Test Case | Viewport | Flows & Assertions Verified | Result |
| --- | --- | --- | --- | --- | --- |
| 1 | `apps/customer` | `test_01_customer_welcome_manifest_and_protected_redirect` | 390×844 | App boots cleanly; `<title>` contains `Byahe365`; `/manifest.json` returns HTTP 200; Welcome screen shows `Your daily journey partner`, `Food`, `Express`, `Pasalubong`, `Create account`, `Log in`; signed-out deep-link `/#/home` redirects to `/sign-in` (`Log in to your Byahe365 account`). | **PASS** |
| 2 | `apps/customer` | `test_02_customer_signup_validation_and_sms_guard` | 390×844 | Opens Sign-up screen (`Full name`, SMS notice, Terms/Privacy consent); submitting empty form (`Send SMS code`) triggers client validation (`Enter your name.`) with **0 SMS/OTP requests**. | **PASS** |
| 3 | `apps/customer` | `test_03_customer_sign_in_and_full_journey` | 390×844 | Wrong password (`400 invalid_grant`) stays on Sign-in; valid mocked login lands on Home (`Good morning, Juan`, default address `Balite, City of Calapan`, featured store `Calapan Grill`, `Mindoro Delights`); verifies **no horizontal overflow** (`scrollWidth <= clientWidth`); combined Food + Pasalubong search (`/search`) + `Pasalubong` chip filter; Food tab → `Calapan Grill` store page → `Add Chicken Inasal` (`₱165`, cart badge `1`) → `Drinks` category tab (`Calamansi Juice`); bottom pill tabs (`Activity` showing `2× Chicken Inasal`, `Preparing`, `₱379`; `Express`; `Profile` showing `Juan Dela Cruz`, `BYAHE-C0001`, `Verified`); `Saved addresses` (`12 Rizal St`, `DEFAULT`, `Near blue gate`); `My documents` (`Cash on delivery enabled`, `Valid government ID`). | **PASS** |
| 4 | `apps/web` | `test_04_ops_welcome_staff_setup_and_email_toggle` | 1280×800 | Ops portal boots cleanly; `<title>` & `/manifest.json` HTTP 200; Welcome screen shows `Merchant, admin and support portal`, `Apply as a merchant`, `Log in`, `First time as staff? Set up your account`; `/staff-setup` renders (`Set up your staff account`); Sign-in toggles between phone and `Staff? Log in with email` (`Staff email` / `Log in with mobile number`). | **PASS** |
| 5 | `apps/web` | `test_05_ops_wrong_app_and_pending_merchant_waiting_room` | 1280×800 | **Multi-role routing:** customer-only account signing into Ops Web redirects to `/wrong-app` offering `Apply as a merchant`. **Pending merchant:** redirects to `/pending` WaitingRoom showing `We are checking your application`, `BYAHE-M0002`, `1 of 4 documents sent`, local promo `Calapan Partner Welcome Guide`, and `Send my documents`. | **PASS** |
| 6 | `apps/web` | `test_06_ops_merchant_portal_orders_history_menu_store` | 1280×800 | Active merchant login opens `DesktopShell` (`Orders`, `History`, `Menu`, `Store`); `Live orders` board displays `BY-000123`; `History` displays `Today` / `Last 7 days` / `Last 30 days` and delivered order `BY-000120` (`₱450`); `Menu` displays categories (`Rice Meals`, `Drinks`), items, and filters on `Drinks`; `Store` renders `Calapan Grill` settings and deposit section. | **PASS** |
| 7 | `apps/web` | `test_07_ops_super_admin_portal_all_sections_and_responsive_drawer` | 1280×800 & 700×800 | Super Admin email sign-in opens `DesktopShell` and verifies all **13 staff sections**: `Dashboard` (active ops alert + 7 overview counts), `Orders`, `Reports`, `Ads & infomercials`, `Place suggestions`, `Identity reviews` (**`MfaGate` enforces authenticator/AAL2 at `aal1`**), `Partners`, `Stores`, `Deposit QR`, `Store categories`, `Service areas`, `Homepage`, and `User management`; resizing to `700×800` (`<900px`) collapses fixed sidebar into the responsive `Open navigation menu` drawer. | **PASS** |
| 8 | `apps/web` | `test_08_ops_staff_first_password_forced_redirect` | 1280×800 | Email-only staff account with `pw_changed: false` is redirected to `/new-password` (`Set a new password` / `Save password`) before accessing the admin portal. | **PASS** |

---

## 2. What was NOT Tested (and Why)

| Area / Feature | Reason Not Covered by This Playwright Run | Recommended Verification |
| --- | --- | --- |
| **Live SMS / Semaphore OTP (`sms-send`, `otp-ticket`, `/otp`, password reset)** | Hard project rule: no live SMS without Sherwin's coordination; blocked by network guard. | Deno tests + coordinated staging test with Sherwin. |
| **Real Staging DB, RLS, Triggers & Edge Functions (`order-place`, `quote-create`, `order-move`, `rider-grab`, `staff-setup`, `account-delete`)** | Mocked HTTP responses to avoid mutating `byahe365-staging`. | Local `supabase test db` (pgTAP) + Deno `_shared/*_test.ts` + CI. |
| **Live OSRM Routing & Express Fee Quotes (`routing.byahe365.com`, `quote-create`)** | Backend calls mocked; no live signed-in Express quote + order placement round-trip. | Manual staging QA retest on Express + `routing-deploy.yml` smoke test. |
| **Rider Mobile App (`apps/partner`)** | Mobile-only app (Android/iOS; not built or deployed for web). | `flutter test` + manual staging APK / signed iOS device QA. |
| **Native Mobile Hardware & OS Flows** | Browser cannot test camera/gallery pickers, Android `retrieveLostData` recovery, on-device ML Kit OCR/face KYC hints, native GPS (`geolocator`), APK `INTERNET` permission / R8 rules, or iOS signing. | Physical Android/iOS device QA on staging builds. |
| **Real Binary File Uploads & Storage Policies (`kyc`, `deposit-qr`, `media`, `chat`, `place-photos`)** | No real files uploaded to Supabase Storage buckets in mocked browser run. | `supabase/tests/storage_upload_test.sql` + manual staging QA upload retest (BUG-001/002). |
| **Full TOTP AAL2 Verification & Live KYC Review Submission** | Verified `MfaGate` blocks `Identity reviews` at `aal1`, but did not submit a live 6-digit TOTP code or call `core.review_kyc_case`. | Manual staging QA with an authenticator app on a staff account. |
| **End-to-End Write Mutations in UI** | Address create/edit, checkout `order-place`, Deposit QR submit/review, Service Area polygon draw/save, Community Place suggest/review, Promo/Category/Banner edits, and User Management role/hold writes were not committed to a real DB. | Local `supabase start` E2E run or manual staging QA. |
| **Cloudflare Turnstile Web Widget** | `env/staging.json` has `TURNSTILE_SITE_KEY: ""` and bot checks are not automated. | Manual web QA once Turnstile keys are set. |
| **Supabase Realtime WebSockets & Live Streaming** | Mocked HTTP only; `liveOrPoll` fell back to REST reads cleanly, so live WebSocket push updates, rider 10 s GPS pings, and live order chat delivery were not tested over a real socket. | Multi-device staging QA (customer + merchant + rider). |
| **Deployed Cloudflare Pages URLs (`byahe365-staging-app.pages.dev` & `byahe365-staging-ops.pages.dev`)** | Tested local release builds from HEAD `206b692`, not the deployed Pages URLs directly. | Smoke check on deployed Pages URLs after next `web-deploy.yml` run. |
| **Firebase Push Notifications & Unbuilt Roadmap Features** | Firebase keys not yet configured; WebRTC calls, web push service worker, and background GPS are not built yet per `AGENTS.md`. | Deferred until Firebase setup / future milestones. |

---

## 3. Minor UX Observations (from Visual Screenshot Review)

1. **Lingering sign-in SnackBar after login:** On `apps/customer`, after a failed password login (`Something went wrong.`) followed immediately by a successful login, the failure SnackBar briefly lingered onto the Home screen. Clearing active SnackBars on successful sign-in (`ScaffoldMessenger.of(context).clearSnackBars()`) would polish this transition.
2. **Staging ribbon overlap on narrow mobile viewport (390×844):** The diagonal `STAGING` corner banner slightly overlaps the top-right profile initials avatar on Customer Web (staging-only banner; not shown in production).

---

## 4. How Any Harness Can Re-Run

```bash
# 1. Build both Flutter Web apps locally (staging env)
(cd apps/customer && flutter build web --release --dart-define-from-file=../../env/staging.json)
(cd apps/web && flutter build web --release --dart-define-from-file=../../env/staging.json)

# 2. Run the Playwright E2E suite (Python 3 + playwright chromium)
python3 tools/playwright/test_web_apps.py
```

Screenshots and `results.json` are written to `tools/playwright/artifacts/` (gitignored) or `$PLAYWRIGHT_SCREENSHOT_DIR`.
