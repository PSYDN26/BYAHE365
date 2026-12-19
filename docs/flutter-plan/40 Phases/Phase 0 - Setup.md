---
tags: [phase]
phase: 0
updated: 2026-12-19
---
# Phase 0 — Setup (≈ 1 week)

Before starting, finish [[Implementation start checklist]].

## Tasks
1. Repo layout from [[Folder structure]]: `apps/customer`, `apps/partner`, `apps/web`, shared packages; move the prototype to `apps/prototype`.
2. Lints, format, flavors (dev / staging / prod), `env/*.json` ([[Code standards]], [[Dev workflow]]).
3. `byahe_ui` design system from the prototype teal theme: tokens, `ActionButton`, states, golden tests ([[UI and UX standards]]).
4. Supabase: new prod project (Pro) + free staging project + local Docker. Extensions (by migration): PostGIS, pg_cron, pgmq, pg_partman, pg_trgm, pgtap. H3 via `h3-js` (no h3-pg on Supabase) ([[Backend changes]] M1).
5. Firebase project: Android, iOS, web apps; FCM; Crashlytics.
6. Sentry projects (apps + functions).
7. CI on GitHub Actions; iOS builds on Codemagic ([[Deployment and release]]).
8. Cloudflare: `partners.`, `api.`, `maps.` subdomains; Pages; R2 bucket.
9. Routing on a Cloudflare Container with OSRM (Mindoro, `moto-cheapest` + `moto-fast`) + keep-awake Cron Worker ([[Maps and routing]], D35).

## Done when
All three apps build in CI, show a themed empty home, and run against staging.
