# Deploy the backend to a Supabase project

Use this for **staging** first (`byahe365-staging`, ref `jpvzoqzzxdulxlvomofe`),
then for production when it exists. Never paste keys into chat or Git.

## 1. Database
```
supabase login
supabase link --project-ref jpvzoqzzxdulxlvomofe
supabase db push            # applies supabase/migrations in order
```
`db push` asks for the database password. If nobody has it, reset it in
Dashboard → Project Settings → Database → Reset password.

## 1b. Data API
Dashboard → Project Settings → Data API → Exposed schemas: add `core` and `food`
(keep `public`). Tables stay closed unless a grant + RLS policy opens them.

## 2. Edge Functions
```
supabase functions deploy sms-send --no-verify-jwt     # called by Auth, signed with the hook secret
supabase functions deploy account-delete               # called by signed-in users (closes an account or one role; asks for the password)
supabase functions deploy staff-mfa-prepare            # KYC reviewers: internal email so TOTP can enroll
supabase functions deploy quote-create                 # server delivery fee
supabase functions deploy call-ice                     # in-app calls: relay (TURN) login for the two people on a call
supabase functions deploy kyc-face-check --use-api    # step 1 of KYC: ID face against live selfie; needs the model files, see below
supabase functions deploy turn-usage                   # admin dashboard: relay use this month (managers and up)
supabase functions deploy wipe-test-data              # STAGING ONLY, never production: the super admin's Wipe test data button
supabase functions deploy setup-test-data             # STAGING ONLY, never production: the super admin's Set up test accounts button
supabase functions deploy otp-ticket --no-verify-jwt   # before every SMS code: Turnstile (web), IP + device limits
supabase functions deploy staff-setup --no-verify-jwt  # staff first sign-in: email + one-time code + own password (5 tries per code)
supabase functions deploy ops-watch --no-verify-jwt    # hourly cron: Semaphore credit check (x-cron-secret)
supabase functions deploy data-retention --no-verify-jwt # daily cron: erases closed accounts and records past their date (x-cron-secret)
```
Deploy `otp-ticket` together with migration `20261221007000_otp_guard_and_ops_alerts.sql`
and the new apps: from then on the Send SMS hook refuses codes without a ticket,
so older app builds can no longer sign up until updated.

## 3. Secrets (Dashboard → Edge Functions → Secrets, or CLI)
| Name | Where it comes from |
|---|---|
| `SEMAPHORE_API_KEY` | Semaphore dashboard → Account → API |
| `SEMAPHORE_SENDER_NAME` | `BYAHE365` |
| `SEND_SMS_HOOK_SECRET` | Made in step 4 (Auth → Hooks → Send SMS) |
| `ROUTING_URL` | `https://routing.byahe365.com` (infra/routing) |
| `ROUTING_TOKEN` | Long random text; the same value is set on the routing Worker |
| `TURNSTILE_SECRET_KEY` | Cloudflare → Turnstile → widget secret. Unset = web check skipped (staging only). Build web with `--dart-define=TURNSTILE_SITE_KEY=<site key>` |
| `SEMAPHORE_LOW_CREDIT` | Optional. Alert below this balance (default 1000) |
| `CRON_SECRET` | Long random text; also in Vault as `cron_secret` (notify-send, ops-watch, data-retention) |

`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` and `SUPABASE_DB_URL` are given to
functions automatically.

## 4. Auth settings (Dashboard → Authentication)
1. **Sign In / Providers → Phone**: enable. Turn on "Confirm phone".
   OTP expiry 300 s, OTP length 6.
2. **Hooks → Send SMS**: type HTTPS, URL
   `https://<ref>.supabase.co/functions/v1/sms-send`. Generate the secret and
   save it as `SEND_SMS_HOOK_SECRET` (step 3).
3. **Hooks → Customize Access Token**: type Postgres, schema `core`,
   function `custom_access_token_hook`.
4. **Rate limits**: SMS sent per hour = 100 for the pilot (our own per-number
   limits are in `core.otp_try_reserve`).
5. **MFA**: enable TOTP (admins and CSR must enrol; Phase 5).

## 5. Apps
Copy the **publishable** key (Project Settings → API Keys) into
`env/staging.json` → `SUPABASE_PUBLISHABLE_KEY`. It is public by design.

## Check
- Sign up in the customer app with a real PH number → SMS arrives from BYAHE365.
- In SQL editor: `select role, status from core.profiles order by created_at desc limit 1;`

## 6. Push notifications (Phase 2)
Nothing is sent until these exist. Order and chat events still queue in
`core.notification_outbox` (kept 7 days).
1. Firebase project → Project settings → Service accounts → Generate new
   private key. Put the whole JSON text into the Supabase secret
   `FIREBASE_SERVICE_ACCOUNT` (Edge Functions → Secrets). Never commit it.
2. Make a long random `CRON_SECRET` and add it to Edge Function secrets.
3. Database → Extensions: enable `pg_net`. Then in the SQL editor:
   `select vault.create_secret('https://<ref>.supabase.co', 'project_url');`
   `select vault.create_secret('<same CRON_SECRET>', 'cron_secret');`
   and re-run the `notify-send` cron block from migration `20261221005000_core_notifications.sql` (it is
   skipped when pg_net is off).
4. Deploy: `supabase functions deploy notify-send --no-verify-jwt`.
5. Apps: put the Firebase public app values in `env/*.json`
   (FIREBASE_API_KEY, FIREBASE_PROJECT_ID, FIREBASE_SENDER_ID,
   FIREBASE_APP_ID_ANDROID, FIREBASE_APP_ID_IOS, FIREBASE_APP_ID_WEB,
   FIREBASE_VAPID_KEY). iOS also needs an APNs key uploaded in Firebase.
6. Web: nothing by hand. `tools/push/write_web_sw.py` (run by MVP CI and
   web-deploy before the web builds) writes `web/firebase-messaging-sw.js`
   from those env values, and removes it while they are empty.
7. Android: nothing more (the apps pass the Firebase values in code, so no
   `google-services.json`). Channels `byahe_alert` / `byahe_default` exist.
8. iOS (on the Mac, once): Xcode → Runner → Signing & Capabilities → add
   "Push Notifications" (writes `aps-environment` in Runner.entitlements).
   `remote-notification` background mode is already in Info.plist.
9. Check: sign in on a phone, see a row in `core.device_tokens`, place a test
   order, the merchant/rider phone rings. Until steps 1–4 are done the
   outbox only fills up (kept 7 days); nothing is sent.

## In-app calls relay (Cloudflare TURN, B365-033)

Approved by Sherwin on 2026-12-26 (first 1,000 GB a month free, then US$0.05 per GB).
Without these secrets calls still work with free STUN only (most mobile networks).

1. Cloudflare token `byahe365-github-deploy` (GitHub secret `CLOUDFLARE_API_TOKEN`) needs
   Account > Realtime > Edit. Optional: a read-only token with Account Analytics Read as
   GitHub secret `CLOUDFLARE_ANALYTICS_TOKEN` (for the dashboard usage card).
2. GitHub Actions > "Cloudflare TURN set-up" > step `check`, then step `create`. It makes
   the TURN key and sets Supabase secrets `TURN_KEY_ID`, `TURN_KEY_SECRET`,
   `CLOUDFLARE_ACCOUNT_ID` and (when given) `CLOUDFLARE_ANALYTICS_TOKEN`. Secrets are masked.
3. Deploy `call-ice` and `turn-usage` (staging-db step `functions`).

## Face match models (B365-082)

`kyc-face-check` reads `yunet.bin` and `sface.bin` from the private bucket `kyc-engine`. The staging-db step `kyc-engine`
makes them from the OpenCV model zoo (`tools/face-engine/export.py`, hashes checked), uploads them, deploys the function
and runs a self test with times. Run that step once per project and after a model change. Without the files the function
answers 503 and all papers wait for staff.

Real phone check (B365-091). Without these steps the check only says "no answer" and stops nobody:

1. Google Cloud, project `byahe365` (the Firebase project): turn on the Play Integrity API,
   https://console.cloud.google.com/apis/library/playintegrity.googleapis.com?project=byahe365 . Free, 10,000 a day.
2. Supabase → Edge Functions → Secrets: `APPLE_TEAM_ID` = the 10 letters and digits from
   https://developer.apple.com/account → Membership details.
3. Run `staging-db.yml` step `kyc-engine`: it prints `"google":"ready"` and `"apple_team":true`.

Models: YuNet (MIT) and SFace (Apache-2.0), https://github.com/opencv/opencv_zoo. SFace was trained on public research
face photos (CASIA-WebFace, VGGFace2, MS-Celeb-1M): a lawyer must confirm business use before launch.
