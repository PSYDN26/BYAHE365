---
tags: [engineering, backend, decision-proposal]
updated: 2026-12-19
---
# Database choice

Sherwin asked (2026-12-19): stay on Supabase, use another database, or make a new Supabase?

## Short answer
**Make one new Supabase project for production.** Put Core, Food and Tickets in it as three Postgres schemas (`core`, `food`, `tickets`).
Keep the code standard Postgres, so we can move later without a rewrite.

This changes D9 (keep the 3 current projects). It is **proposed D31**. It waits for Sherwin's OK.

## Options compared
| Option | Good | Bad | Fit for Byahe365 |
|---|---|---|---|
| **New single Supabase project** | Postgres (orders, money, joins, transactions). Auth, Realtime, Storage, cron, edge functions in one place. One JWT. One bill. | Vendor features (Realtime, Auth) need care to stay portable. | **Best.** Small team (D14), relational data, low cost. |
| Keep 3 Supabase projects (today) | No migration. | 3 bills (each extra project pays its own compute). Cross-project calls for every order. No single transaction across Core and Food. 3 JWT setups. | Works, but costs more and is harder to keep correct. |
| Firebase (Firestore) | Very easy realtime and push. | NoSQL: orders, deposits and reports need joins and transactions. Cost grows with every read. Hard to leave. | Poor fit for orders and money. |
| AWS (RDS + Cognito + API Gateway + Lambda) | Scales to anything. | Many services to set up and secure. Higher ops work and base cost. | Too heavy for a 2-person team now. |
| Self-hosted Supabase on a VPS | Lowest monthly price. Same code. | We do backups, updates, security and uptime ourselves. | Exit option later, not for launch. |
| Neon / plain Postgres + own API server | Pure Postgres, cheap. | We must build auth, realtime, file storage and jobs. | More code to maintain. |
| PocketBase | One small server, very cheap. | Single server (SQLite). No horizontal scale. Small ecosystem. | Not for 10,000 users with realtime. |
| Appwrite Cloud | All-in-one like Supabase. | Document database. Fewer Postgres features. | Weaker fit than Supabase. |

## Why one project, not three
| Item | 3 projects | 1 project |
|---|---|---|
| Place an order (user + address + order + push) | Calls across 2–3 projects. A failure in the middle leaves bad data. | One transaction ([[Backend plan]] `order_transition`). |
| Login | JWT from Core, checked in Food and Tickets | One Supabase Auth |
| Cost at launch | 3 × compute | 1 × compute (see [[Budget]]) |
| Migrations, backups, monitoring | 3 times | Once |
| Security (RLS) | 3 sets of rules that must agree | One set, tested once |

Separation stays clear: each feature has its own schema, its own edge functions and its own tests.

## Stay portable (exit plan)
1. Business logic in SQL functions and Deno edge functions. No dashboard-only settings that are not in Git.
2. Auth: use Supabase Auth, but our tables use our own `core.users` table, linked by user id.
3. Realtime: wrap it in one client class in `byahe_core`. Polling fallback already exists.
4. Storage: S3-compatible API only.
5. Monthly test: `pg_dump` of production restores into a plain Postgres. If it works, we can leave.

## Migration from the current projects
1. Write the new schema as migrations in `supabase/migrations` (from the [[Backend plan]]).
2. Copy reference data: PSGC tables, categories, fee settings.
3. Users: the current projects hold test data only (please confirm, [[Open questions]] Q-DB1). If true, no user migration.
4. Point the new Flutter apps at the new project. Keep the old projects for the React PWA until the pilot passes ([[Phase 6 - Test and launch]]).

## Projects to create
| Project | Plan | Use |
|---|---|---|
| `byahe365-dev` | Free | Daily work |
| `byahe365-staging` | Free (upsize for load tests for a few hours) | QA, pilot rehearsal |
| `byahe365-prod` | Pro, PITR when users grow | Real users |
