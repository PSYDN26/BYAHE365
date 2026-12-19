---
tags: [engineering, dev, plan]
updated: 2026-12-19
status: proposed
---
# Dev workflow

## Environments
| Env | Back-end | Apps | Who uses it |
|---|---|---|---|
| Local | `supabase start` (Docker) + local OSRM | Debug build, flavor `dev` | Claude, Sherwin |
| Staging | Supabase project `byahe365-staging` (same size as prod during load tests) | Flavor `staging`: Play internal test, TestFlight, `staging.partners.byahe365.com` | Testers, pilot stores |
| Production | Supabase project `byahe365-prod` | Flavor `prod`: stores, `partners.byahe365.com` | Public |

- Each flavor has its own app id (`com.byahe365.app.staging`), icon badge and config file (`--dart-define-from-file=env/staging.json`).
- Test data lives only in local and staging. Seed scripts make sample stores, riders and orders.

## Branches (trunk-based)
1. `main` is always ready to release. Protected: PR + green CI + Sherwin's approval.
2. Work on short branches: `feat/deposit-reminder`, `fix/pos-blink`. Merge in 1–3 days.
3. Release = git tag `v1.4.0`. CI builds and ships from the tag.
4. Unfinished features hide behind a flag in `remote_config`, not on long branches.

## Day to day (Sherwin + Claude)
1. Sherwin asks for a change in the project.
2. Claude updates [[01 Decisions]] and the feature note first if a rule changes.
3. Claude builds on a branch, adds tests, opens a PR with screenshots.
4. CI runs. Claude fixes red checks.
5. Sherwin reviews the preview and merges.
6. Merge to `main` deploys to staging automatically.

## Versions
- Semantic version `MAJOR.MINOR.PATCH`. Build number = CI run number.
- `remote_config.min_app_version`: older apps see "Please update" (for breaking changes only).

## Tools
| Need | Tool |
|---|---|
| Code host, CI | GitHub + GitHub Actions |
| iOS build without a Mac | Codemagic (or GitHub macOS runner) |
| Store upload | Fastlane / Codemagic publishing |
| Errors | Sentry |
| Tasks | GitHub Issues with labels `must`, `should`, `bug`, `security` |

Related: [[Code standards]], [[QA and testing]], [[Deployment and release]].
