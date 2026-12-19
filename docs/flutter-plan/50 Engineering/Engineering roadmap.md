---
tags: [engineering, plan, index]
updated: 2026-12-19
---
# Engineering roadmap

Start here for the production build. Weeks are Claude's estimates for a team of Sherwin + Claude (D14), not promises.

| Order | Phase | Main work | Weeks |
|---|---|---|---|
| 0 | [[Implementation start checklist]] | Decisions, accounts, keys, push of the merged branch | — |
| 1 | [[Phase 0 - Setup]] | Repo, CI, design system, Supabase, Firebase, Cloudflare, OSRM | 1 |
| 2 | [[Phase 1 - Core and login]] | Schemas, RLS, idempotency, state machine, Supabase Auth + Semaphore, fee quotes, maps | 2–3 |
| 3 | [[Phase 2 - Notifications]] | Push outbox, inbox, realtime channels | 1 |
| 4 | [[Phase 3 - Food]] + [[Phase 5 - Admin]] (in parallel) | All MVP flows; admin and CSR | 3–4 |
| 5 | [[Phase 6 - Test and launch]] | Load, security, break-it tests; legal; closed tests; pilot; public | 4–6 |

Total: about **12–15 weeks** to public launch. Start the Play closed test (12 testers × 14 days) with a staging build during Phase 3 to save time.

## Rules for every phase
[[No double actions]] · [[Security plan]] · [[Code standards]] · [[QA and testing]] · [[UI and UX standards]] · [[Deployment and release]] · [[Lean budget]]
