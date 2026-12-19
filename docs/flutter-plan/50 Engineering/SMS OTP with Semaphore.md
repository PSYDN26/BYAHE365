---
tags: [engineering, auth, sms]
updated: 2026-12-19
---
# SMS OTP with Semaphore

Sherwin has a paid Semaphore account (2026-12-19). We use it for phone OTP.
Source: Semaphore API docs (https://semaphore.co/docs), read 2026-12-19.

## Semaphore API (what we use)
| Item | Value |
|---|---|
| Base URL | `https://api.semaphore.co/api/v4` |
| Send OTP-type message | `POST /priority` (or `POST /otp`) |
| Parameters | `apikey`, `number`, `message`, `sendername` (optional; default = registered sender name) |
| `/otp` extra | Message may contain `{otp}`. Semaphore makes the code and returns it in `code`. You can pass your own code (parameter name in the docs is not consistent: `code` / `otp` — test it). |
| Response | JSON array: `message_id`, `recipient`, `status` (Queued, Pending, Sent, Failed, Refunded), `network`, `code` (OTP only) |
| Cost | Priority and OTP: **2 credits per 160-character SMS**. Homepage price: ₱0.56 per text (ex VAT) → about **₱1.12 + VAT per OTP** |
| Rate limits | `/priority` and `/otp`: not rate limited. `/messages`: 120/min. `/account`: 2/min |
| Numbers | Philippine numbers. Examples: `09998887777`, `639998887777` |
| Do not | Start a message with "TEST". Semaphore ignores it silently. |
| Sender name | Register "BYAHE365" in the Semaphore account (needs approval) |

## Design
We let **Supabase Auth make and check the OTP**. Semaphore only delivers the SMS.
Supabase Auth has a **Send SMS Hook**: it calls our HTTPS endpoint instead of its built-in SMS provider.

```
App → Supabase Auth (signInWithOtp phone)
        → Send SMS Hook → edge function `sms-send`
              → Semaphore POST /priority (message has the OTP from Supabase)
App ← user types code → Supabase Auth verifies → session
```

Why `/priority` with our own text: Supabase already generated the code, so we do not need Semaphore to make one. Same cost as `/otp`.

## `sms-send` edge function
1. Verify the hook signature (Standard Webhooks secret `SEND_SMS_HOOK_SECRET`). Reject anything else.
2. Read `user.phone` and `sms.otp` from the payload.
3. Allow only `+63` numbers. Others get email OTP instead.
4. Change `+639XXXXXXXXX` to `639XXXXXXXXX`.
5. Message (under 160 characters, never starts with "TEST"):
   `Byahe365 code: 123456. Valid for 5 minutes. Do not share this code with anyone, including Byahe365 staff.`
6. Call `POST https://api.semaphore.co/api/v4/priority` with `apikey` (secret `SEMAPHORE_API_KEY`), `number`, `message`, `sendername=BYAHE365`. Timeout 8 s.
7. Save `message_id`, masked number (`63917****567`), status, time in `sms_log`. **Never save or log the OTP.**
8. On failure: return an error to Supabase Auth. The app shows "We could not send the SMS. Try again or use email."

## When we send an OTP (to save money)
| Event | OTP? |
|---|---|
| Sign-up (verify phone) | Yes |
| Login on a new device | Yes |
| Login on a known device | No. Password only (D18). |
| Change phone number | Yes (to the new number) |
| Password reset | Yes |
| Merchant POS/FOH device (D25) | Yes, the first time on each device |

## Abuse limits
| Limit | Value |
|---|---|
| Same number | 1 OTP per 60 s, 5 per hour, 10 per day |
| Same IP | 10 per hour |
| Same device | 5 per hour |
| Wrong code | 5 tries, then wait 15 min |
| Code life | 5 minutes |

Supabase Auth rate limits are set in the dashboard. Our `sms-send` function also checks the table `sms_log` (defence in depth). This stops "SMS pumping" fraud that burns credits.

## Watch the balance
- A daily job calls `GET /account` (limit 2/min, so once a day is fine) and saves the credit balance.
- Alert Sherwin when credits fall under 1,000.

## Tasks
| # | Task | Phase |
|---|---|---|
| OTP1 | Register sender name BYAHE365 in Semaphore | [[Phase 0 - Setup]] |
| OTP2 | `sms-send` hook function + `sms_log` table + tests (mock Semaphore) | [[Phase 1 - Core and login]] |
| OTP3 | Turn on phone auth + Send SMS Hook in each Supabase project | [[Phase 1 - Core and login]] |
| OTP4 | Daily balance check + alert | [[Phase 2 - Notifications]] |
| OTP5 | Test on Globe, Smart and DITO numbers | [[Phase 6 - Test and launch]] |
