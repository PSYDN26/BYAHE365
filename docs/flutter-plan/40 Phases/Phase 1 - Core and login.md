---
tags: [phase]
phase: 1
updated: 2026-12-19
---
# Phase 1 — Core, login and maps (≈ 2–3 weeks)

## Tasks
1. Schemas `core` + `food`, RLS deny-by-default, pgTAP tests per role ([[Back-end plan]], [[Security plan]]).
2. `idempotency_keys`, `order_move()` state machine, `order_events`, `audit_log` ([[No double actions]]).
3. Supabase Auth: phone + password, Semaphore SMS hook, OTP limits, admin TOTP ([[SMS OTP (Semaphore)]], [[Accounts and roles]]).
4. Sign up / log in / OTP / log out / delete account screens in all 3 apps; role redirect; "wrong app" message.
5. Profile, saved addresses (PSGC + pin), KYC upload for riders and merchants (private bucket).
6. Fee quotes: `quote-create`, `fare_config`, `route_cache`, service-area polygon ([[Maps and routing]] §4–5).
7. Map widget with R2 tiles and H3 in `byahe_maps`.
8. Consent texts and legal links in sign-up ([[09 Consent and notice texts]]).

## Done when
Each role logs in to its own app; a fee quote in the app equals the server value; RLS tests pass.
