---
tags: [index]
updated: 2026-12-19
---
# Byahe365 Flutter plan — Index

The plan to rebuild Byahe365 in Flutter. Start here. Open only the notes you need.
**Next step: implementation.** Begin with [[Implementation start checklist]], then [[Engineering roadmap]].

## 1. Read first
- [[01 Decisions]] — fixed rules (D1–D35) and proposals waiting for OK (P3–P6).
- [[02 Users and apps]] — who uses which app.
- [[03 MVP scope (MoSCoW)]] — what is in the MVP.
- [[Open questions]] — what Sherwin still needs to answer.

## 2. Architecture
| Note | About |
|---|---|
| [[Overview]] | The parts and the main rules |
| [[Folder structure]] | The only repo layout |
| [[Packages]] | Flutter and server libraries |
| [[Back-end plan]] | Functions, state machine, tables, jobs, realtime, storage, push |
| [[Database options]] | Why one new Supabase project |
| [[Backend changes]] | Moving from the old back-ends |
| [[Accounts and roles]] | Login, roles, merchant modes |
| [[Alerts and notifications]] | Who gets which alert |
| [[Maps and routing]] | Tiles, OSRM cheapest route, fee quotes, rider GPS |
| [[Hex tracking and routes]] | H3 rules, corridor, off-route |
| [[Realtime and calls]] | WebSocket vs WebRTC, in-app calls |
| [[SMS OTP (Semaphore)]] | OTP flow, limits, cost |
| [[Homepage manager and suggestions]] | Admin homepage, featured food score |

## 3. Apps and screens
- Mobile: [[Customer app]] · [[Rider app]] · [[Organizer scanner]] (later)
- Web: [[Merchant portal]] · [[Merchant POS, FOH, deposit and chat hand-off]] · [[Admin portal]] · [[Organizer portal]] (later)

## 4. Build phases
[[Implementation start checklist]] → [[Phase 0 - Setup]] → [[Phase 1 - Core and login]] → [[Phase 2 - Notifications]] → [[Phase 3 - Food]] + [[Phase 5 - Admin]] → [[Phase 6 - Test and launch]]
Done: [[Phase A - Prototype UI]]. Later: [[Phase 4 - Tickets and scanner]].

## 5. Engineering rules
| Note | About |
|---|---|
| [[Engineering roadmap]] | Order of work and weeks |
| [[No double actions]] | No double taps, scans, orders, pushes |
| [[Security plan]] | Login, RLS, data, fraud, privacy |
| [[Scale to 10000 users]] | Load model, limits, load tests |
| [[Lean budget]] | ≈ $30–35/month pilot, ≈ $50–65 at 10k users |
| [[Code standards]] | Senior-level structure and PR rules |
| [[Dev workflow]] | Environments, branches, flavors |
| [[QA and testing]] | Test layers, 10 core flows, release gate |
| [[Fail-proof mobile testing]] | Gemini test agent, break-it list, rollout stages |
| [[Deployment and release]] | CI/CD, rollout, roll back, runbooks |
| [[UI and UX standards]] | Design system, accessibility, speed budgets |

## 6. Legal (drafts — lawyer review before launch)
- [[00 Compliance register]] — NPC, DTI, NTC, DICT, DOST, BIR, LGU, DOLE, LTO, app stores, GDPR.
- Public: [[01 Terms of Service]] · [[02 Privacy Policy]] · [[05 Community Rules]] · [[06 Cancellation, Refund and Deposit Policy]]
- Partners: [[03 Rider Partner Agreement]] · [[04 Merchant Agreement]] · [[07 Data Processing Agreement]]
- Internal / app copy: [[08 Privacy Manual]] · [[09 Consent and notice texts]]

## 7. Reference
[[Source map]] · [[Store rules 2026]] · [[Writing rules]]

## How Claude uses this vault
1. Read this index, then [[01 Decisions]].
2. Read only the notes for the current task.
3. When a rule changes, update [[01 Decisions]] first, then the other notes.
