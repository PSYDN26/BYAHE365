# AGENTS.md: the one handoff file for every AI agent

This file is the **single source of truth** for any AI agent or harness working in this repo: Claude Code, ChatGPT/Codex, Gemini, Cursor, or anything else.
If your session stops (token limit, crash, hand-over), the next agent starts here and continues without asking Sherwin again.

**Rule: update this file in the same commit as your work.** Every time you finish a step, change the plan, learn a gotcha, or find a new blocker, edit sections 4–7 below and push. Keep it short. Use dates (Manila time is fine) and commit refs.

---

## 1. Hard rules (Sherwin's, do not break)

| Rule | Detail |
| --- | --- |
| ONE BRANCH ONLY | All work goes on `feat/free-kyc-cod` (draft PR #3 → `test/staging-connected`). Never create or push another branch or worktree unless Sherwin explicitly says so. You may *suggest* a branch, but you need his approval first. |
| Staging DB only | Supabase `byahe365-staging`, ref `jpvzoqzzxdulxlvomofe`. Never reset it, create a replacement, or touch production. Never replay migrations blindly: use `migration list` → `db push --dry-run` → `db push`. |
| No live OTPs | Do not trigger real SMS (Semaphore) without coordinating with Sherwin. Use mocks in tests. |
| Secrets | Never commit or print secrets, service-role keys, DB passwords or private KYC files. `env/*.json` hold public values only. |
| Money | No paid service or plan upgrade without Sherwin's approval. Collect needs into the list in section 7. |
| Authorization | Never trust editable user metadata for roles. Roles come from `core.profiles` and the access-token hook. KYC review needs MFA (aal2). |
| Honest testing | Never claim a feature passes without evidence (test output, CI run, screenshot). Never claim an unsigned iOS build installs on a phone. |
| UI | Reproduce the approved teal prototype (`apps/prototype`, TEAL build). Do not redesign. Teal/white/orange in a 60/30/10 split, Plus Jakarta Sans, Font Awesome, 4-pt grid, shared `byahe_ui`. Every enabled button must really work, and nothing may be faked as working. |
| Scope | MVP services are Food, Express (parcel) and Pasalubong only. Cash (COD) only. One role per account. |
| Preserve | The Android `INTERNET` permission and its CI check. `sms-send` returns JSON 200 on success, checks the hook signature and keeps its rate limits. Session refresh after sign-up (no logout/login needed). |

## 2. Read first (in this order)

1. This file.
2. `supabase/README.md`: staging bootstrap, migration order, what is applied.
3. `supabase/DEPLOY.md`: functions, secrets, hooks, cron.
4. `docs/flutter-plan/00 Index.md`: plan vault (decisions D1–D35, phases). Read only the notes you need.
5. The package you will touch (`packages/<name>/lib/...`) and its tests.

Ignore the old React/Vite app at the root (`src/`, `index.html`, `package.json`, root `*.md` plans, `legacy/`). It is reference only, so do not edit it.

## 3. Layout

| Path | What |
| --- | --- |
| `apps/customer` | Customer app (Android/iOS/web), `com.byahe365.app` |
| `apps/partner` | Rider app (Android/iOS; `web/` holds its favicon and icons, not built in CI or deployed), `com.byahe365.partner`. Own helmet B-pin icon; in-app logo set by `BrandScope(mark: BrandMark.rider)` |
| `apps/web` | Merchant + CSR/admin web (role-aware `DesktopShell`) |
| `apps/prototype` | Approved UI reference (mock data). Build with `--dart-define=TEAL=true` |
| `packages/byahe_core` | AppEnv, backend init, Money, IdempotencyKey, AppRole, failures |
| `packages/byahe_ui` | Tokens, theme, kit (BCard, PageHead, ChipRow…), ActionButton, shells, states |
| `packages/feature_auth` | Sign-in/up, OTP, session, MfaGate, account actions |
| `packages/feature_profile` | Profile, addresses (PSGC), KYC upload |
| `packages/feature_orders` | Stores, cart, checkout, Express, orders, chat, merchant board/menu/store, rider jobs |
| `packages/feature_admin` | Dashboard, partners/KYC, stores, orders support, reports, categories, homepage, staff |
| `packages/byahe_notify` | FCM push (off until Firebase keys exist) |
| `packages/byahe_maps` | flutter_map raster tiles |
| `supabase/migrations` | SQL (schemas `core`, `food`); `supabase/tests` = pgTAP |
| `supabase/functions` | Edge functions (Deno) |
| `infra/routing` | OSRM (Mindoro, cheapest route) on Cloudflare Containers. DEPLOYED 2026-12-22 at https://routing.byahe365.com (token-protected; warm 6 AM-11 PM Manila, ~$10/mo total). |
| `.github/workflows` | `mvp-ci.yml` (every push), `staging-db.yml` (manual), `release-builds.yml` (manual) |

Stack: Flutter 3.50 pub workspace, Riverpod 3, go_router 18, supabase_flutter 2.18, very_good_analysis, Supabase CLI 3.7.0.

## 4. Current status (update me)

_Last updated: 2026-12-22 Manila by ChatGPT; verified `deb2b93` on `feat/free-kyc-cod` before this handoff-only commit._

- **CI:** Green on `95d32ae` (MVP CI #36, run 50778880553): format/analyze/tests, both staging web builds, both staging Android APK builds, APK network-permission check, artifact upload, pgTAP and Edge Function checks all passed. Artifact `mvp-builds-bc0757db26b7663a2d002d2dc103aa20ba853ad3` (ID 17428078897; expires 2027-01-04) contains both APKs and both web builds. Previous local format/analyze and widget tests for the remaining teal screens also passed per Antigravity.
- **Latest CI:** MVP CI run 50972304617 completed successfully on `deb2b93` (Claude rider icon change). Not manual device acceptance.
- **QA tracker:** Private standalone hosted BYAHE365 QA Tracker published 2026-12-22 in Sherwin's ChatGPT Sites. Separate storage, no BYAHE365 app/backend integration; Customer/Rider enabled, unavailable Merchant/Admin disabled, reported results and consolidated backlog seeded. Local TypeScript, build and SQLite revision/isolation smoke tests passed; authenticated hosted save/reload and device QA still need confirmation. Export backlog/QA results for agent handoff; never include real KYC documents or secrets.
- **iOS:** Release builds run 50790522428 (`46be371`, `platform=ios`) completed successfully; artifact 17434565408 includes unsigned customer/rider IPA and archives. Device installation/signing and iOS manual QA remain pending.
- **Builds on `6e817c7` / `d25b7ea` (2026-12-22, Claude, includes ENH-001 + ENH-002):** MVP CI run 51006810541 green (pgTAP incl. service_area_test, analyze, tests, staging APKs, web) → artifact 17526231924. Release builds run 51006767199 (`platform=ios`) green → artifact 17525469464, UNSIGNED customer + rider IPA. Staging web redeployed (run 51006771562). No device acceptance yet.
- **Builds on `9b8610a` (2026-12-22, Claude):** MVP CI run 50985562691 green (format/analyze/tests, pgTAP 147 incl. storage uploads, Edge checks + routing tests, customer/rider staging APKs, both web builds) → artifact `mvp-builds-…` 17516554459. Release builds run 50985575128 (`platform=ios`) green → artifact `ios-staging-9b8610a…` 17517625146, UNSIGNED customer + rider IPA (includes new rider icon). No device acceptance yet.
- **AUTH-001 checked (Claude, 2026-12-22, via `staging-db.yml` status step, read-only):** phone sign-in on, phone confirmation required (sms_autoconfirm false), OTP 6 digits / 300 s, custom access-token hook on (`core.custom_access_token_hook`), Send SMS hook on → `sms-send`, TOTP enroll+verify on, refresh-token rotation on, JWT 1 h, Auth rate limits SMS 30/h, verify 30. Finding: deployed `sms-send` (v5) is the version BEFORE the OTP guard (the DB already requires an otp-ticket, so the old function answers a missing ticket with the misleading "Too many codes for this number"). Fix = redeploy repo `sms-send` (step `functions-external`), held for Sherwin's go. `site_url` is still `http://localhost:3000` (only matters for email links). Secrets present: SEMAPHORE_API_KEY, SEND_SMS_HOOK_SECRET (+ built-ins); missing: ROUTING_URL/TOKEN, TURNSTILE_SECRET_KEY, CRON_SECRET, FIREBASE_SERVICE_ACCOUNT.
- **DEP-001 DONE (2026-12-22, Claude):** `web-deploy.yml` run 50998088157 green. Customer web → https://byahe365-staging-app.pages.dev, merchant/admin/CSR web → https://byahe365-staging-ops.pages.dev (staging env, noindex). Not yet browser-tested by Sherwin. Repo secrets `CLOUDFLARE_API_TOKEN` (token `byahe365-github-deploy`: Workers/Containers/Pages edit, DNS + Workers Routes edit on byahe365.com) and `CLOUDFLARE_ACCOUNT_ID` are set.
- **BUG-004 FIXED (Claude, 2026-12-22, ready for retest):** home search bar opened the Food tab only. New `StoreSearchScreen` (`/search`, `?q=` optional) searches food and pasalubong together, grouped by service with All/Food/Pasalubong chips, See all per service, loading/empty/error states; `Store.matches` (name, categories, street, description) also used by the store lists. Tests: `feature_orders/test/search_test.dart`.
- **BUG-003 FIXED in infra, needs app retest (2026-12-22, Claude):** Workers Paid subscribed by Sherwin. `routing-deploy.yml` run 50998091428 green: Worker + OSRM container live at `https://routing.byahe365.com`, shared ROUTING_TOKEN set as Worker secret and Supabase secrets ROUTING_URL/ROUTING_TOKEN (never printed); smoke test Calapan 121.1803,13.4115 → 121.1966,13.4235 answered Ok, 2,536 m / 279 s. Root cause was: OSRM never deployed + no ROUTING_URL, so quote-create threw and answered 503 "busy". Code: `_shared/routing.ts` + fixture tests; missing config → 503 `routing_not_configured` with honest message; no straight-line fallback. Not yet verified: a signed-in Express quote end to end (needs Sherwin's app retest; no live OTP sent by Claude).
- **BUG-001/BUG-002 FIXED (Claude, 2026-12-22, ready for retest):** root cause = every Storage upload (KYC, store photos, chat/deposit proof) was refused with `permission denied for function chat_actor`: Postgres evaluates all INSERT policies on `storage.objects`, and `chat_parties_insert` called private `food.chat_actor()`. Fix migration `20261222001000_fix_storage_chat_policy.sql` (SECURITY DEFINER `food.can_upload_chat_photo`, chat_actor stays private) + regression test `supabase/tests/storage_upload_test.sql` (8 tests: allowed uploads, other folders/roles/orders refused). Reproduced and verified fixed locally with real signed-in rider/customer API calls; pgTAP 147/147 pass. Rule: never call a non-granted function inside a storage.objects policy.
- **Manual QA (Sherwin, reported 2026-12-21; not independently reproduced):** P0 BUG-001 rider Send My Documents opens, verification upload fails ("Upload failed. Please try again"); BUG-002 customer file uploads fail (identify which screens/types); BUG-003 Express fee after picking points returns "Delivery fee check is busy. Try again in a minute"; DEP-001 merchant/admin staging web URL not yet provided. P1 BUG-004 food/pasalubong search leads only to Food Delivery. These block acceptance; capture sanitized error metadata, not personal KYC documents. Do not bypass KYC/COD or fake fare success.
- **Staging app config:** `env/staging.json` already has the correct staging URL and its publishable key matches an active project publishable key (verified without exposing it). The staging project reports `ACTIVE_HEALTHY`.
- **Staging DB:** all 17 migrations are applied and the history matches the repo (`migration list` shows local = remote). The 9 bootstrap rows were repaired on 2026-12-21, and the 8 pending ones were pushed (KYC, food stores/orders/media/chat, notifications, admin, OTP guard). Data API exposes `public, graphql_public, food, core`.
- **Staging functions deployed:** account-delete, staff-mfa-prepare, quote-create, order-place, order-move, rider-grab, order-items-unavailable, otp-ticket.
- **Not deployed on purpose:** `sms-send`, `notify-send`, `ops-watch` (they call Semaphore/FCM). Use workflow step `functions-external` only after Sherwin says go.
- **UI ported to the teal look:** customer (home, store list, store, checkout, activity, order, Express, profile, KYC upload, saved addresses & editor, chat), rider (jobs, earnings), web (shell, live orders board, menu editor, store settings, identity reviews, dashboard, partners detail, stores, orders support, reports, store categories, homepage manager, staff, page heads), shared theme.
- **ENH-001 Use my current location: BUILT (2026-12-22, Claude), needs device retest.** `byahe_maps` `my_location.dart` (`LocationSource`, `DeviceLocationSource` on `geolocator` 14, one reading only, no background tracking; results `LocationFix` with accuracy / `LocationProblem` serviceOff, denied, deniedForever, timeout, unavailable with user messages + Open settings). `PinPickerScreen` has a "Use my current location" button (busy state, rough fix > 50 m warns, user still confirms with "Use this spot"); `startWithMyLocation` option. Express pick-up/drop-off sheet has "Use my current location". Saved address editor and store setup get the button through the picker. Android FINE/COARSE location + iOS NSLocationWhenInUseUsageDescription in customer and partner apps. Tests: `byahe_maps/test/pin_picker_test.dart` (6 with a fake source). Web needs HTTPS (Pages is HTTPS).
- **ENH-002 Service-area check: BUILT (2026-12-22, Claude), migration `20261222002000_service_area_checks.sql` (pgTAP `service_area_test.sql` 19 pass locally; APPLIED to staging 2026-12-22 via staging-db push run 51006250801, dry-run showed only this file; quote-create v3 deployed run 51006384218; staging refuses guests on `service_area_shapes` (42501, checked)).** Server: `core.service_area_at(lat,lng)`, `core.service_area_shapes()` (GeoJSON, signed-in only), `create_fee_quote` raises `pickup_outside_service_area` / `dropoff_outside_service_area`, `quote-create` checks both points BEFORE calling OSRM (422 with a clear message), `food.create_my_store` refuses pins outside. Admin (staff level 2+, audited): `core.admin_service_areas()`, `admin_save_service_area` (valid polygon, inside PH box, max 25,000 km2), `admin_set_service_area_active` (last active area cannot be turned off). App: `ServiceAreaMap` (byahe_maps, point-in-polygon, holes, edge = inside), `serviceAreaProvider` (feature_orders; null on error so server still decides), pin picker shades the area and disables "Use this spot" outside, Express refuses saved addresses outside, store setup pin checks too. Web admin menu "Service areas" (`ServiceAreasAdmin` map + list + on/off, `ServiceAreaEditor` tap corners, undo, clear, save). Tests: byahe_maps service_area_test (4) + picker outside test, feature_admin 2 new widget tests. Saved address editor does NOT block (people may save any address).
- **Rider live location: BUILT (2026-12-22, Claude), migration `20261222003000_rider_live_location.sql`, pgTAP `rider_location_test.sql` (14) pass locally.** `food.rider_locations` (latest point per order, no direct access), `food.rider_ping` (assigned rider only, statuses accepted..picked_up, PH box, pings under 4 s ignored), `food.order_tracking` (customer, store owner or rider of that order; rider point only while active and < 10 min old), trigger deletes the point when the order ends or the rider changes, hourly cron purge > 1 day. App: `RiderLocationSharer` on the rider Jobs screen (foreground only, every 10 s, permission/offline messages, stops when the job ends), `OrderTrackingMap` on the order page (pick-up, drop-off, rider; "updated N s ago"; polls every 10 s; quiet error). Tests: `feature_orders/test/tracking_test.dart` (8). Not built: background GPS, H3 route deviation warning.
- **D21 automatic Featured food: BUILT (2026-12-22, Claude), migration `20261222004000_home_suggestions.sql`, pgTAP `home_suggestions_test.sql` (11) pass locally.** `core.home_settings` (mode manual/auto, count 3-5, weights; write only via `core.admin_save_home_settings`, staff 2+, audited). `food.home_suggestions(kind, lat, lng)` (anon + signed-in): manual = admin picks; auto = per-customer score of open live stores: own delivered orders, distance, Bayesian reviews; recommendations have no data source yet so that weight is skipped. DISTANCE FACTOR IS STRAIGHT-LINE KM FOR RANKING ONLY (never shown, never used for fees; fees stay road-route D22). Returns up to 2 reasons ("You ordered 3x", "Near you", "Rated 4.8"). App: home loader asks the server first (default saved address as the point), falls back to the old list; featured cards show reasons; admin Homepage has a Featured food card (Manual/Automatic, count, weight sliders). Default mode stays MANUAL until an admin switches.
- **D27 merchant deposit QR: BUILT (2026-12-22, Claude), migration `20261222005000_deposit_qr.sql`, pgTAP `deposit_qr_test.sql` (16) + storage_upload_test still pass.** Private bucket `deposit-qr` (path `<store_id>/qr-<id>.webp`), `food.deposit_qrs` (pending/approved/rejected), `food.submit_deposit_qr` (owner; any change goes back to pending), `food.admin_review_deposit_qr` (staff 2+, reason to reject, audited), `food.deposit_qr_for_order` (customer of an awaiting_deposit order, approved only). Storage helper functions are granted to `authenticated` (lesson from BUG-001). App: merchant Store settings → deposit section has `DepositQrSection` (account name + upload, status, reason); customer order page shows `DepositQrCard` while awaiting deposit (or "ask the store in chat"); web admin "Deposit QR" page (`DepositQrReview`: waiting/approved/rejected, approve/reject). Widget tests: feature_orders deposit_qr_test (3), feature_admin (1).
- **Auth/KYC:** session refresh after sign-up is fixed. MfaGate (TOTP, aal2) sits before Identity reviews, and phone-only reviewers get an internal email through `staff-mfa-prepare`. COD needs approved KYC (`core.kyc_approved_for`).

## 5. Next steps (in order, update me)

0. ENH-003/004 proposal written (Claude Doc "Place search and community map proposal", https://claude.ai/artifact/LzX7MwUs58sRzPfYEQJqZ1): own OSM-seeded index in Supabase ($0/mo), community places in a separate moderated table (ODbL Collective Database), no paid map API. WAITING for Sherwin's approval of Phase A/B before building.
1. Finish staging Auth settings verification: staging URL/key already verified; confirm Phone provider + phone confirmation, OTP expiry/length, custom access-token hook (`core.custom_access_token_hook`), TOTP and rate limits in the staging dashboard per `supabase/DEPLOY.md` (needs Sherwin's confirmation/screenshots; Supabase MCP token lacks management read permissions). Do not enable external functions or send a live OTP. CI #36 and #37 are green; APKs/web available for smoke testing (not full acceptance); latest verified run 50972304617 on `deb2b93` completed successfully. iOS unsigned build now passed. Prioritize reported manual QA blockers: reproduce and diagnose rider/customer uploads (storage policy, file validation/type/size, auth/session and sanitized logs), quote-create error (check routing configuration and function logs; OSRM is not deployed per status), and Food/Pasalubong search service filtering. Keep all security controls; test against staging only.
2. OSRM is deployed (see BUG-003). Next: Sherwin retests the Express fee in the app; if a quote fails, read quote-create logs.
3. `functions-external` deploy plus Semaphore/Firebase secrets, after Sherwin's go.
4. iOS: unsigned IPAs build (Release builds, `platform=ios`). Next: Sherwin signs with Sideloadly + his Apple ID for a first install, or add CI signing (needs a development certificate .p12 + provisioning profile with his iPhone UDID as secrets). App Store waits for DUNS.
5. Continue manual testing in Sherwin's private hosted QA tracker; record build, pass/fail/blocked, notes, export consolidated backlog after each QA run, and retest fixes on staging. First manually confirm hosted save/refresh. Manual QA checklist given to Sherwin: common auth/session/network, customer home/search/cart/KYC/address/Express/fee/order/chat, rider KYC/jobs/status/earnings, merchant order/menu/store modes, admin MFA/KYC/partner/store/order/report/staff/RBAC, and cross-platform data/security. For web testing, green MVP CI #37 run 50782817204 artifact 17431157021 includes `customer/build/web` and `web/build/web`; serve the latter locally for merchant and admin/CSR by role. No deployed staging web URL has been verified. Prepare separate staging-only Cloudflare Pages customer and operator deployments when access/destination are confirmed; no production or paid changes.
   - Map enhancement (Sherwin request): “Use my location” DONE (ENH-001). Remaining: confirm exact pin and display place/address; server and client validate service-area polygons and pickup/drop-off independently; searchable local place index (public landmarks, establishments, barangays, aliases) with proximity ranking and optional licensed map-data import; community suggestions with coordinates, name/category and optional evidence, duplicate detection, moderation/approval, reporting/correction, audit history and privacy controls (no public personal home addresses). Phase 1 pin + service-area validation, phase 2 curated place search, phase 3 moderated contributions. Keep D22 road-route fees and D35 Cloudflare; place search extends proposed P3, so confirm architecture/data/licensing and cost before implementation.
6. Not built yet: WebRTC calls, web push service worker.

## 6. How to work and check

- **Flutter checks:** `dart format --set-exit-if-changed .`, then `flutter analyze` and `flutter test` in each changed package/app. CI runs them all plus the web and APK builds.
- **DB tests (local):** `supabase start` (CLI 3.7.0; skip unused services with `-x studio,imgproxy,logflare,vector,supavisor,mailpit,edge-runtime,realtime,postgres-meta`), then `supabase test db`. `supabase/seed.sql` is local only (seed ids `5eed0000-…`).
- **Functions:** `deno check <fn>/index.ts` in `supabase/functions`. Add new functions to the `mvp-ci.yml` deno list, `staging-db.yml` and `DEPLOY.md`.
- **Staging (GitHub Actions → "Staging database and functions" → Run workflow):** steps `status` → `dry-run` → `push` → `functions`. Read the log between steps. `repair-history` was a one-time step and is done; do not run it again.
- **Manual workflows** (`staging-db.yml`, `release-builds.yml`) are registered from this branch by a `push` trigger on their own file (GitHub only lists `workflow_dispatch` workflows that are on the default branch). Keep that trigger; jobs check `github.event_name == 'workflow_dispatch'`. macOS runner minutes cost 10x, so run iOS only when needed (`platform=ios`).
- **CI concurrency** cancels older runs on new pushes. Let a run finish before you push again if you need its artifact. `mvp-ci.yml` currently triggers on PR path changes or manual dispatch; its direct push filters match `mvp`/`mvp/**`, not `feat/free-kyc-cod`.

### Gotchas

- supabase-dart `.order()` (and stream `.order()`) sorts **descending** by default. Always pass `ascending:`.
- PostgREST self-join embed: use `city:parent_code(name)`, not a `!fkey` hint (PGRST200).
- Realtime may be down. Streams use `liveOrPoll` (`feature_orders/lib/src/data/live.dart`) so screens never spin forever.
- GoTrue TOTP enroll fails for phone-only users ("AccountName must be set"). `staff-mfa-prepare` fixes it for reviewers.
- Supabase CLI 3.7: remote commands need `--remote`, hosted changes need `--yes`, and the password must be passed as `--password="$VAR"` (a value that starts with `-` is read as a flag). `migration list` prints an empty table without a TTY, so use `--output-format json`.
- The CLI disables phone login locally unless an SMS provider is on. `config.jsonc` uses a placeholder plus the no-op hook from `seed.sql`.

## 7. Needs from Sherwin (give as one list at the end)

Cloudflare Turnstile site key + secret · staging Auth settings confirmation (Phone, access-token hook, TOTP, rate limits; publishable key already verified) · Apple ad hoc signing (cert + profile) for sideload · Google Play $25 · Firebase project · Sentry · Supabase Pro for production · Semaphore key into Supabase secrets + go for live SMS · company legal details + lawyer review of `docs/legal` · support phone/email · final app IDs OK.

## 8. Change log (newest first, one line each)

- 2026-12-22 Claude: D27 merchant deposit QR (private bucket, admin review, customer card, pgTAP + widget tests).
- 2026-12-22 Claude: D21 automatic featured food (server score, reasons, admin mode + weights, pgTAP + widget tests).
- 2026-12-22 Claude: rider live location on the order map (server functions, rider sharer, customer/store map, pgTAP + widget tests).
- 2026-12-22 Claude: builds after ENH-001/002 batch (CI 51006810541, iOS 51006767199, web 51006771562).
- 2026-12-22 Claude: ENH-002 service areas (per-point server checks before OSRM, app warnings, admin map editor, pgTAP + widget tests).
- 2026-12-22 Claude: ENH-001 "Use my current location" in the pin picker + Express sheet, location permissions, 6 widget tests. Sherwin: Google Play only after all QA passes.
- 2026-12-22 Claude: Cloudflare token + GitHub secrets set; staging web live on Pages; OSRM live at routing.byahe365.com (smoke test Ok).
- 2026-12-22 Claude: Workers Paid approved; routing-deploy.yml sets the token on both sides and smoke-tests a route.
- 2026-12-22 Claude: builds on 9b8610a (CI 50985562691, iOS 50985575128).
- 2026-12-22 Claude: AUTH-001 read-out (old sms-send deployed), DEP-001 Pages workflow (needs Cloudflare secrets).
- 2026-12-22 Claude: BUG-004 combined food/pasalubong search.
- 2026-12-22 Claude: BUG-003 root cause (no ROUTING_URL / OSRM not deployed), honest error + routing fixture tests; staging-db status shows secret names.
- 2026-12-22 Claude: BUG-001/002 root cause + fix (storage chat policy), new storage upload pgTAP test.

- 2026-12-22 ChatGPT: published separate private QA tracker with role/app matrix, QA runs, saved results and editable/exportable consolidated backlog; local TypeScript/build and SQLite smoke tests passed, hosted authenticated round-trip not yet confirmed. Verified MVP CI run 50972304617 success. No BYAHE365 app, Supabase, production, paid-service or live-message changes.
- 2026-12-22 Claude: Rider app has its own icon (Sherwin's helmet B-pin, white on orange-teal gradient): Android legacy + adaptive + themed, all iOS sizes, new `apps/partner/web` favicon/manifest, and in-app logo through `BrandScope` in `byahe_ui`. Customer and web portals keep the standard mark. Local analyze, partner and byahe_ui tests, and partner web build passed. No backend changes.
- 2026-12-21 ChatGPT: recorded Sherwin's first device QA defects (KYC/file upload, quote failure, Food/Pasalubong search, web access); supplied role-based manual QA checklist and proposed GPS pin/geofence/place search/community contribution phases. Verified iOS run 50790522428 and CI #37 artifact. No fixes, deployments, database changes, paid services or live OTPs executed.
- 2026-12-21 Claude: iOS compiles. Release builds run 50790522428 (`46be371`, `platform=ios`, macos-15 + Xcode 26.3) green; artifact `ios-staging-46be371…` has unsigned customer/rider `.ipa` (~10 MB each) + xcarchives. Fixes: macos-latest arm64 queue timeout → macos-15; firebase-ios-sdk 13 needs Xcode 26 (select step). Not signed, so not installable until signed with Sherwin's Apple ID.
- 2026-12-21 Claude: `Release builds` now registered from this branch (push trigger on its own file; jobs skip on push) so it can be run by hand or via `gh api .../workflows/release-builds.yml/dispatches`; new input `platform` (all/android/ios); iOS job also uploads unsigned `.ipa` files for a sideload tool to sign.
- 2026-12-21 ChatGPT: verified MVP CI #36 green on `95d32ae` and artifact 17428078897 (customer/rider APKs plus both web builds). Staging release workflow dispatch unavailable in ChatGPT; Sherwin can run it manually for unsigned iOS compile. No UI/backend/prod/live SMS changes.
- 2026-12-21 Antigravity: teal port of remaining screens (KYC upload & review, saved addresses & editor, admin dashboard, partners detail, stores, orders support, reports, store categories, homepage manager, staff) + widget tests; local format/analyze/tests green.
- 2026-12-21 ChatGPT: verified staging config/key and project health; confirmed green staging build evidence (run 50747898651) and unchanged app/env since; latest run 50774148276 still building Android; Auth dashboard timed out, verification pending. No backend/data/UI changes or live OTPs. Branch read via GitHub connector (local git TLS error).
- 2026-12-21 Claude: staging synced (history repair + 8 migrations + 8 functions); staging-db workflow fixed for CLI 3.7; AGENTS.md created.
- 2026-12-21 Claude: teal chat/menu/store/theme (`52e484f`), MfaGate + staff-mfa-prepare (`96e6529`), teal web shell, rider app, customer screens.
- 2026-12-21 ChatGPT → Claude handoff: staging bootstrap + Free KYC (`20261220193425`) merged with Phase 2–6.
