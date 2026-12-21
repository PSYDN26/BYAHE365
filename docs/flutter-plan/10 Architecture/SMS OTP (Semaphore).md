---
tags: [architecture, auth, sms]
updated: 2026-12-19
status: proposed
---
# SMS OTP with Semaphore

Decision: [[01 Decisions]] D32 (Sherwin has a paid Semaphore account).
Source: Semaphore API docs, https://semaphore.co/docs (read 2026-12-19).

## Semaphore API facts
| Item | Value |
|---|---|
| Base URL | `https://api.semaphore.co/api/v4/` |
| OTP endpoint | `POST /otp` — params `apikey`, `number`, `message`, `sendername`, optional `code` |
| Placeholder | `{otp}` in `message` marks where the code goes |
| Cost | **2 credits per 160-character SMS** on `/otp` (priority route, not rate limited). 1 credit = 1 normal SMS. |
| Normal send | `POST /messages`, 120 calls/min, 1 credit — for non-urgent texts only |
| Status | `GET /messages/{id}` → Queued, Pending, Sent, Failed, Refunded |
| Balance | `GET /account` → `credit_balance` (2 calls/min) |
| Numbers | Philippine numbers only |
| Watch out | A message that starts with "TEST" is silently dropped. A registered sender name is required. |

## Our flow (Supabase Auth + Send SMS hook)
1. App asks Supabase Auth for a phone OTP (+ Cloudflare Turnstile token on web).
2. Supabase Auth makes the 6-digit code, stores it safely, sets expiry (5 min) and checks it later. We write no OTP crypto ourselves.
3. Auth calls our **Send SMS hook** (Edge Function `sms-send`). The hook checks our extra limits (below).
4. The hook calls Semaphore `POST /otp` with `code` = the code from Auth, `sendername` = `BYAHE365`, message:
   `Your Byahe365 code is {otp}. It expires in 5 minutes. Never share this code, even with Byahe365 staff.`
5. The hook saves Semaphore `message_id` and never logs the code.
6. App verifies with Supabase Auth. Wrong tries are limited; the code works once.

## When we send an OTP (to keep cost low)
| Event | OTP? |
|---|---|
| Sign up (phone check) | Yes |
| Log in on a new device | Yes |
| Forgot password, change phone | Yes |
| Normal log in on a known device | No (password + device token) |
| Order updates | No — use push (free) |

## Limits (stop SMS abuse and cost spikes)
| Limit | Value |
|---|---|
| Same number | 1 per 60 s, 5 per hour, 10 per day |
| Same device / IP | 10 per hour |
| Whole app | Alert at 500 OTPs/hour (normal is far lower) |
| Web | Cloudflare Turnstile (free) before sending |
| Number format | `09XXXXXXXXX` or `639XXXXXXXXX` only |

## Built (Dec 21, 2026)
| Item | Where |
|---|---|
| Per-number limits | `core.otp_try_reserve` (1/60 s, 5/h, 10/day) |
| Per-IP and per-device limit (10/h each) | `otp-ticket` Edge Function + `core.otp_ticket_issue`. The Auth hook has no IP, so the app gets a ticket first; the hook sends only with an unused ticket |
| Turnstile on web | `otp-ticket` checks the token when `TURNSTILE_SECRET_KEY` is set; Flutter web shows the box when built with `TURNSTILE_SITE_KEY` |
| Whole-app alert / stop | Alert at 500 per hour, hard stop at 1500 per hour (`core.ops_alerts`, push to managers) |
| Credit check | `ops-watch` Edge Function, hourly cron, alert below `SEMAPHORE_LOW_CREDIT` (default 1000) |
| Admin view | Web admin dashboard shows open alerts with Resolve |

Tests use mocks only (pgTAP `otp_guard_test.sql`, Deno `_shared/otp_guard_test.ts`). No live SMS.

## Jobs
- Hourly: `GET /account`. If `credit_balance` < 1,000, alert Sherwin to top up.
- After 60 s: `GET /messages/{id}`. If Failed, let the user tap "Resend" (counts in limits).

## Code and key setup
- Hook code: `supabase/functions/sms-send/index.ts` (in `/mnt/project-files/byahe365-implementation/` until the repo push).
- How to enter the API key safely: `SECRETS SETUP (Semaphore).md` in the same folder.

## Setup tasks (Sherwin)
1. Register sender name `BYAHE365` in the Semaphore dashboard (telcos must approve it).
2. Put the API key in Supabase secrets as `SEMAPHORE_API_KEY`. Never in the app or Git.
3. Check the price per credit on your plan. 1 OTP = 2 credits.

## Non-PH numbers
Semaphore sends only to PH numbers. Foreign users (tourists) verify by **email OTP** instead (low-cost email service, for example Amazon SES or Resend free tier).

Related: [[Security plan]], [[Lean budget]].
