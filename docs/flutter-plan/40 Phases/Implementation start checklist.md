---
tags: [phase, checklist]
updated: 2026-12-19
---
# Implementation start checklist

What must be ready before [[Phase 0 - Setup]] starts. Owner: **S** = Sherwin, **C** = Claude.

## Decisions
| Item | Owner | Status |
|---|---|---|
| OK on one new Supabase project + Supabase Auth (D33, D34) | S | **Done** (2026-12-19) |
| Old Supabase projects: real users or test data? | S | **Test data only** — no copy |
| Merge the PC branch and the cloud plan + prototype into `prototype-ui`, then **push** to GitHub | S says "push", C does it | Waiting |

## Accounts and keys — when each is needed
Sherwin creates them (paid or ID-checked accounts must be in his name). Keys go into GitHub / Supabase secrets, never in chat or Git. Claude asks for each one at its phase.

| When | Account | Needed for | Status |
|---|---|---|---|
| Phase 0 (start) | Supabase organization **Byahe365** (Free) + project **byahe365-staging** (Singapore, ref `jpvzoqzzxdulxlvomofe`, RLS on new tables). Prod project on Pro when the pilot is near. | Back-end | **Done 2026-12-19** (staging) |
| Phase 0 | Cloudflare access to `byahe365.com` (Pages, R2, Turnstile, TURN) | Web, maps, calls | **Have** — domain is on the app.byahe365 account |
| Phase 0 | Firebase project | Push, crashes, Gemini test agent | To do |
| Phase 0 | Cloudflare **Workers Paid** plan ($5/month) for the routing container | OSRM routing (D35) | To do |
| Phase 0 | Sentry (free) | Errors | To do |
| Phase 1 | **Semaphore:** sender name `BYAHE365` + API key → Supabase secrets ([SECRETS SETUP](../../byahe365-implementation/SECRETS%20SETUP%20(Semaphore).md)) | OTP | Sender name ready; key goes in at Phase 1 |
| Phase 3 | Google Play Console ($25 once) | Closed test (12 testers × 14 days) | Check |
| Phase 3 | **Apple Developer Program** ($99/year, ID check can take days) + Codemagic | TestFlight / iOS builds | Not created yet — create by Phase 3 |
| Phase 6 | Supabase Pro for production | Pilot and launch | To do |

## First week deliverables (Claude)
1. Repo restructured ([[Folder structure]]), CI green.
2. Design system package from the prototype.
3. Staging back-end with Auth + first migrations.
4. OSRM server answering Calapan test routes.

Order of all work: [[Engineering roadmap]].
