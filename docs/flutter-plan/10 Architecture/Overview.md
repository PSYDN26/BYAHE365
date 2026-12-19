---
tags: [architecture]
updated: 2026-12-19
---
# Overview

## The parts
| Part | What | Notes |
|---|---|---|
| **Byahe365** app | Customer. Flutter, Android + iOS. | [[Customer app]] |
| **Byahe365 Partner** app | Rider now (later: other partners). Android first, iOS-ready. | [[Rider app]] |
| **Partners web** | Flutter Web: merchant (POS / FOH / One-phone), admin, CSR. `partners.byahe365.com` | [[Merchant portal]], [[Admin portal]] |
| Shared packages | Models, API, login, design system, maps. | [[Folder structure]] |
| Back-end | **One new Supabase project** (Postgres, Auth, Edge Functions, Realtime, Storage). Schemas `core`, `food` (later `tickets`). | [[Back-end plan]], [[Database options]] |
| Maps | Tiles on Cloudflare R2, OSRM in a Cloudflare Container (D35). | [[Maps and routing]] |
| Push, calls, SMS | FCM; WebRTC + Cloudflare TURN; Semaphore OTP. | [[Alerts and notifications]], [[Realtime and calls]], [[SMS OTP (Semaphore)]] |

```
Byahe365 app ─┐                          ┌─ Supabase: Auth, Postgres (core, food), Functions, Realtime, Storage
Partner app ──┼─ shared packages ─ HTTPS ┼─ OSRM (Cloudflare Container)
Partners web ─┘     (Cloudflare in front)└─ FCM push · Cloudflare TURN · Semaphore SMS
```

## Rules
1. All **writes** go through Edge Functions → one SQL function → one transaction ([[Back-end plan]] §3).
2. **Reads** may go straight to tables, with RLS on every table.
3. The server decides money and fees. The app never sends a fee or km that the server trusts.
4. Every create/change has an idempotency key ([[No double actions]]).
5. Order status names stay the same as the old app, plus `awaiting_deposit`.
6. The old React PWA and old Supabase projects stay online until the pilot passes.

## Why Flutter Web for the partners web
One language and shared packages. Merchant and admin screens are forms and tables. First load is heavier, which is fine for staff tools.
