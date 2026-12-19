---
tags: [engineering, deploy, plan]
updated: 2026-12-19
status: proposed
---
# Deployment and release

## Pipeline (GitHub Actions)
| Step | On PR | On merge to `main` | On tag `v*` |
|---|---|---|---|
| Format, analyze, unit + widget tests | ✓ | ✓ | ✓ |
| pgTAP + function tests (local Supabase in CI) | ✓ | ✓ | ✓ |
| Security scans (osv, gitleaks) | ✓ | ✓ | ✓ |
| Build Android (AAB) | ✓ | ✓ | ✓ |
| Build iOS (Codemagic) | — | ✓ | ✓ |
| Deploy DB migrations + functions | — | staging | production (after approval) |
| Deploy web app (Cloudflare Pages) | preview URL | staging | production |
| Upload apps | — | Play internal + TestFlight (staging) | Play + App Store (prod) |

Production deploys need Sherwin's approval in GitHub (environment protection).

## Where things run
| Part | Host |
|---|---|
| API, DB, storage, realtime | Supabase (Singapore) |
| Web app | Cloudflare Pages, `partners.byahe365.com` |
| Maps tiles | Cloudflare R2, `maps.byahe365.com` |
| Routing, search | 2 VPS with Docker, behind Cloudflare |
| Push | Firebase Cloud Messaging |
| Errors | Sentry |

## Release steps
1. Tag the release. CI builds everything.
2. DB migration first (it must work with the old app too).
3. Functions next, then web app.
4. Mobile: Play **staged rollout** 10% → 50% → 100% over 3 days. iOS **phased release**.
5. Watch Sentry and uptime for 1 h after each step.

## Roll back
| Part | How |
|---|---|
| Web app | Cloudflare Pages: restore the last deploy (1 click) |
| Functions | Deploy the last tag |
| DB | Migrations only add (expand/contract), so the old code still works. Real data loss → PITR restore. |
| Mobile | Halt the staged rollout. Turn the feature off with a flag. Ship a fix. |

## Runbooks (short pages in `90 Reference/Runbooks/`)
- API down.
- Routing down.
- Push not arriving.
- Data breach: stop the leak, keep evidence, tell NPC and affected people **within 72 h** ([[Security plan]] §10).
- Restore from backup.

## Launch order
1. Staging + closed tests (Play 12 testers × 14 days, TestFlight).
2. Pilot in Calapan: 5–10 stores, 10–20 riders, invited customers, 2 weeks.
3. Public: Android first, iOS when approved ([[01 Decisions]] D13).
4. Keep the old React PWA online until the pilot passes.

Related: [[Dev workflow]], [[QA and testing]], [[Phase 6 - Test and launch]].
