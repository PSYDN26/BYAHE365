---
tags: [index]
updated: 2026-12-19
---
# Byahe365 Flutter plan — Index

This vault is the plan to move Byahe365 from the React PWA to Flutter.
Start here. Open only the notes that you need.

## Read first
- [[01 Decisions]] — what Sherwin decided. These rules are fixed.
- [[02 Users and apps]] — who uses which app.
- [[03 MVP scope (MoSCoW)]] — what is in the MVP and what is not.

## Architecture
- [[Overview]] — two apps, one shared code package, same backends.
- [[Accounts and roles]] — one role for each account.
- [[Alerts and notifications]] — push, sound and in-app alerts.
- [[Backend changes]] — what we must add or change in Supabase.
- [[Folder structure]] — the repo layout.
- [[Packages]] — the Flutter libraries we use.
- [[Hex tracking and routes]] — H3 grid, route confirm, fee.

## Engineering (production plan)
- [[Engineering plan]] — start here: order of work
- [[Maps and routing]] — tiles, OSRM, cheapest route, GPS
- [[Backend plan]] — state machine, tables, timers, Realtime
- [[No double actions]] — taps, scans and retries give one result
- [[Security]] — risks, controls, tests, privacy law
- [[Scale to 10000 users]] — load model, SLOs, load tests
- [[Code standards]] — senior-level rules and CI gates
- [[Dev QA Deployment UIUX]] — process from code to store
- [[Database choice]] — one new Supabase project (proposal D31)
- [[Calls with WebRTC]] — free voice calls
- [[SMS OTP with Semaphore]] — phone codes
- [[Testing and release gates]] — Gemini testing, iOS/Android gates, pilot
- [[Budget]] — optimized monthly cost
- Legal pack: `docs/legal/README.md` (drafts for lawyer review)

## Mobile app
- [[Customer app]]
- [[Rider app]]
- [[Organizer scanner]] — next sprint

## Web app
- [[Admin portal]]
- [[Merchant portal]]
- [[Organizer portal]] — next sprint

## Build phases
- [[Phase A - Prototype UI]] — clickable screens first
- [[Phase A2 - Merchant upgrade]] — done in the prototype (2026-12-18)
- [[Phase 0 - Setup]]
- [[Phase 1 - Core and login]]
- [[Phase 2 - Notifications]]
- [[Phase 3 - Food]]
- [[Phase 4 - Tickets and scanner]] — next sprint
- [[Phase 5 - Admin]]
- [[Phase 6 - Test and launch]]

## Reference
- [[Open questions]]
- [[Source map]] — which old React file matches which new Flutter screen.
- [[Store rules 2026]] — Google Play and App Store checks.
- [[Writing rules]] — how to write notes in this vault.

## How Claude uses this vault
1. Read this index.
2. Read [[01 Decisions]].
3. Read only the notes for the current task.
4. When a decision changes, update [[01 Decisions]] first. Then update the other notes.
