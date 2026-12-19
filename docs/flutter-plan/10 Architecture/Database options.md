---
tags: [architecture, backend, decision-input]
updated: 2026-12-19
status: proposed
---
# Database options

Sherwin asked: stay on Supabase, use another database, or make a new Supabase project?

## What Byahe365 needs from a database
1. Orders, money and status changes must be all-or-nothing (transactions).
2. Map queries: stores near me, service area, hex cells (PostGIS, H3).
3. Live updates (new order, rider location, chat).
4. Strong access rules per role.
5. Low cost now, and room for 10,000 users.
6. Easy to leave later if we must (no lock-in).

## Options compared
| Option | Transactions | Map queries | Live updates | Ops work for us | Cost at pilot | Lock-in | Fit |
|---|---|---|---|---|---|---|---|
| **New Supabase project (Postgres)** | Yes | Yes (PostGIS; H3 in functions) | Built in | Low | $25/mo | Low: it is plain Postgres, we can move with `pg_dump` | **Best** |
| Self-hosted Supabase on a VPS | Yes | Yes | Built in | High: we run updates, backups, security | $10–20/mo | Low | Cheaper, but one person must keep it alive 24/7 |
| Firebase (Firestore) | Limited | Weak (no PostGIS) | Built in | Low | Pay per read; grows fast with live screens | High (NoSQL, Google only) | Poor for orders and maps |
| Neon / plain Postgres + own API server | Yes | Yes | We build it | Medium-high | $0–20 + server | Low | More code to write and test |
| AWS (RDS + API Gateway + AppSync) | Yes | Yes | Yes | High | $50+ | Medium | Too heavy for a 2-person team |
| PocketBase / Appwrite (self-host) | Partial | Weak | Yes | Medium | $5–10 | Medium | One server; not proven for 10,000 at once |

## Recommendation
**Make one new Supabase project** for production (`byahe365-prod`) and move Core + Food into it (see [[Back-end plan]] §2).
- It is still Postgres, so the data and SQL are portable. If Supabase gets too costly later, we move the same database to any Postgres host.
- A new, clean project lets us build the new tables, RLS and functions without breaking the old React app. The old projects stay online until the pilot passes.
- Staging can use a **free** Supabase project (it sleeps when unused; fine for tests).

Related: [[Lean budget]], [[Back-end plan]].
