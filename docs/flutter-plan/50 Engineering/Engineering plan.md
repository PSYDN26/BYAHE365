---
tags: [engineering, index]
updated: 2026-12-19
---
# Engineering plan

Sherwin asked on 2026-12-19 for a plan for maps, routing, back-end, no double actions, security, 10,000 users, senior-level code, and Dev / QA / Deployment / UI-UX.

## Notes
| Note | Answers |
|---|---|
| [[Maps and routing]] | Tiles, OSRM, cheapest route, cache, fallback, rider GPS |
| [[Backend plan]] | State machine, tables, chat RLS, timers, Realtime, files, calls, environments |
| [[No double actions]] | Six layers so a tap, scan or retry gives one result |
| [[Security]] | Top 10 risks, controls, tests, incident plan, RA 10173 |
| [[Scale to 10000 users]] | Load model, SLOs, database and Realtime rules, k6 tests, monitoring |
| [[Code standards]] | Architecture, limits, CI gates, PR checklist, refactor plan |
| [[Dev QA Deployment UIUX]] | Branches, flavors, CI, test levels, release, rollout, design system, user tests |
| [[Database choice]] | Supabase vs others; one new project (D31 proposal) |
| [[Calls with WebRTC]] | Free calls: signaling, STUN, TURN |
| [[SMS OTP with Semaphore]] | Phone OTP via Supabase Send SMS Hook + Semaphore |
| [[Testing and release gates]] | Gemini testing, failure types, gates G1–G7, pilot steps |
| [[Budget]] | Optimized monthly cost |
| `docs/legal/` | Terms, privacy, agreements, rules, retention, breach plan, compliance checklist |

## Order of work
| Step | Do | Phase |
|---|---|---|
| 1 | Repo, flavors, CI, staging + prod projects, Sentry, OSRM server, tile key | [[Phase 0 - Setup]] |
| 2 | `_shared` helpers (auth, role, validation, idempotency), rate limits, `ActionButton`, `byahe_ui` tokens, feature flags | [[Phase 1 - Core and login]] |
| 3 | Outbox + push | [[Phase 2 - Notifications]] |
| 4 | `order_transition`, route quote, chat, deposits, categories, merchant modes, calls | [[Phase 3 - Food]] |
| 5 | Tickets/CSR, audit | [[Phase 5 - Admin]] |
| 6 | Integration tests, load tests, pen test, data export/delete, staged rollout, pilot | [[Phase 6 - Test and launch]] |

## Done when
- All task tables in the notes above are done for the phase.
- The 5 no-double tests pass ([[No double actions]]).
- LT1–LT5 pass on staging ([[Scale to 10000 users]]).
- The pen test has no open high or critical issue ([[Security]]).
