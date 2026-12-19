---
tags: [engineering, process]
updated: 2026-12-19
---
# Dev, QA, Deployment and UI/UX

Team: Sherwin and Claude (D14). The process is small but strict.

## 1. Development
| Item | Rule |
|---|---|
| Branches | `main` is always releasable. Work on `feature/<task-id>-short-name`. Merge by PR only. |
| Environments | dev → staging → prod. Each has its own Supabase projects and app flavor ([[Backend plan]]). |
| App flavors | `dev`, `staging`, `prod`. Different app ID suffix, icon badge and API URLs. |
| Config | `--dart-define-from-file=env/<flavor>.json`. Files with secrets stay out of Git. |
| Commits | Short imperative title. "Add deposit timer job". |
| Feature flags | Table `feature_flags` (key, on, roles, min_app_version). Turn a broken feature off without a release. |
| Versions | `major.minor.patch+build`. The server can force an update below `min_app_version`. |

### CI (GitHub Actions) on every PR
1. `dart format --set-exit-if-changed`, `dart analyze`, `flutter test`.
2. `deno lint`, `deno test`, pgTAP on a temporary database.
3. Secret scan and dependency audit.
4. Build Android APK (staging) and web (staging) as artifacts.

## 2. QA
### Test levels
| Level | Tool | Covers |
|---|---|---|
| Unit | `flutter test`, `deno test` | Fee, gates, deposit math, transitions |
| SQL | pgTAP | `order_transition`, RLS per role, constraints |
| Widget + golden | `flutter test`, `alchemist` | Each screen, light theme, 3 text sizes |
| Integration | `patrol` on Android emulator | Full flows: order → deliver, deposit, chat hand-off, cancel → ticket |
| Load | k6 | [[Scale to 10000 users]] |
| Security | ZAP, pen test | [[Security]] |
| Manual | Test cases list | Real phones, real streets in Calapan |

### Device list (manual)
| Device | Why |
|---|---|
| Low-end Android (2 GB RAM, Android 10) | Most riders |
| Mid Android (Android 14) | Most customers |
| iPhone (iOS 17+) | Customers |
| Android tablet + laptop (Chrome) | POS mode |
| Slow network (3G profile) | Rural roads |

### Bug rules
| Severity | Example | Fix before |
|---|---|---|
| S1 Blocker | Order lost, double order, wrong fee, data leak | Now. Stop the release. |
| S2 Major | Push missing, chat not loading | This release |
| S3 Minor | Layout wrong on one phone | Next release |
| S4 Cosmetic | Text typo | When possible |

### Release checklist
1. All CI green. No open S1/S2.
2. Integration flows pass on staging.
3. Manual smoke test on the device list (30 min).
4. Migrations ran on staging first.
5. Release notes written in simple English.

## 3. Deployment
| Part | Where | How |
|---|---|---|
| Database | Supabase prod | `supabase db push` from CI after approval. Forward-only migrations. |
| Edge functions | Supabase prod | `supabase functions deploy` from CI, same commit as the migration. |
| Web app | Cloudflare Pages (partners domain, D12) | Auto-deploy on tag. Keep the last 5 versions for rollback. |
| Android | Google Play | Internal → closed test (pilot) → production with staged rollout 10 % → 50 % → 100 %. |
| iOS | App Store | TestFlight → production with phased release (D13). |
| OSRM | VPS with Docker | Blue/green: build the new map, start it, switch the load balancer, stop the old one. |
| Tiles | Cloudflare R2 + CDN | Upload the new PMTiles file with a new name, then switch the URL. |

### Rollback
- Web: promote the previous version (1 click).
- Mobile: stop the staged rollout; turn the feature off with its flag; ship a fix.
- Database: never roll back a migration. Write a new forward fix. Use PITR only for data loss.

## 4. UI/UX
### Design system
- Start from the prototype theme: teal palette, 60-30-10 rule, ink sidebar, fonts and spacing (see [[Phase A - Prototype UI]]).
- Move tokens to `byahe_ui`: colors, text styles, spacing (4-pt grid), radius, shadows.
- One component for each pattern: `ActionButton`, `StatusChip`, `OrderCard`, `ChatBubble`, `Blink`, `EmptyState`, `ErrorState`.

### Rules
| Area | Rule |
|---|---|
| Tap targets | ≥ 48 × 48 dp |
| Contrast | WCAG AA (4.5 : 1 for text) |
| Text size | Works at 130 % system text size |
| Language | English first. Filipino/Taglish labels later through l10n files. |
| States | Every screen has loading, empty, error and offline states |
| Busy actions | Spinner on the button, no double tap ([[No double actions]]) |
| Interruptions | No pop-ups for new orders (D28–D30). Use strips, badges and blink. |
| Sound | New-order sound for merchants, clear and short. Can be turned off. |

### Research with real users
1. Pilot users: 3 restaurants, 5 riders, 10 customers in Calapan.
2. Watch them do 5 tasks each (place order, accept, deliver, confirm deposit, report).
3. Measure: task success, time, mistakes. Fix the top 5 problems before public launch.
4. Add analytics events for each step of order and delivery (no PII).

## Tasks
| # | Task | Phase |
|---|---|---|
| DQ1 | CI workflow + flavors + env files | [[Phase 0 - Setup]] |
| DQ2 | Feature flags + force update | [[Phase 1 - Core and login]] |
| DQ3 | `byahe_ui` tokens and components from the prototype | [[Phase 1 - Core and login]] |
| DQ4 | Patrol integration flows | [[Phase 6 - Test and launch]] |
| DQ5 | Release checklist + staged rollout | [[Phase 6 - Test and launch]] |
| DQ6 | Pilot usability sessions | [[Phase 6 - Test and launch]] |
