# How to enter the Semaphore API key (safe way)

The key must **never** be typed into chat, a Claude message, a document, or committed to GitHub. It goes only into Supabase "secrets".

## Option A — Supabase dashboard (easiest, no terminal)
1. Open the Byahe365 Supabase project → **Edge Functions** → **Secrets** (Manage secrets).
2. Add these three secrets:

| Name | Value |
|---|---|
| `SEMAPHORE_API_KEY` | Your key from Semaphore → Account → API |
| `SEMAPHORE_SENDER_NAME` | `BYAHE365` |
| `SEND_SMS_HOOK_SECRET` | From step 4 below |

3. Deploy the function `sms-send` (Claude does this from the repo; file `supabase/functions/sms-send/index.ts`).
4. **Authentication → Hooks → Send SMS hook** → type HTTPS → URL `https://<project-ref>.supabase.co/functions/v1/sms-send` → click **Generate secret** → copy it into `SEND_SMS_HOOK_SECRET` (step 2) → Save.
5. Authentication → Sign In / Providers → **Phone**: enable phone sign-up. Set OTP expiry to 300 seconds and keep the SMS rate limits on.

## Option B — terminal on your PC (Supabase CLI)
1. Copy `supabase/functions/.env.example` to `supabase/functions/.env`.
2. Open `.env` in Notepad and paste the key after `SEMAPHORE_API_KEY=`. Save.
3. Run: `supabase secrets set --env-file supabase/functions/.env`
4. The `.env` file stays on your PC only (`.gitignore` blocks it).

## Test
Sign up in the app with your own 09 number. You should get: "Your Byahe365 code is 123456. It expires in 5 minutes…". Each OTP uses 2 Semaphore credits.

## If the key leaks
Semaphore dashboard → regenerate the API key → update the secret in Supabase. Old key stops working at once.
