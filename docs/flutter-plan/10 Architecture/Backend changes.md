---
tags: [architecture, backend, migration]
updated: 2026-12-19
---
# Backend changes (move from the old back-ends)

The new design is in [[Back-end plan]]. This note is only the **move**: from the old Core and Food Supabase projects to the one new project.

## Steps
| # | Step | Note |
|---|---|---|
| M1 | Make the new project (prod) and a free staging project. Enable PostGIS, pg_cron, pgmq, pg_partman (by migration). H3 via `h3-js`. | [[Phase 0 - Setup]] |
| M2 | Write fresh migrations for schemas `core` and `food`. Reuse old table and status names where they still fit. | Do not copy old RLS blindly; write and test new policies. |
| M3 | Switch login to **Supabase Auth** (phone + password, Semaphore SMS hook). Keep the old `BYAHE-XXXXXX` id as a public id column. | [[Accounts and roles]], [[SMS OTP (Semaphore)]] |
| M4 | One number, several roles (D38). Old users with many roles keep them all as rows in `core.account_roles`; rider and merchant rows still need approval. | [[Accounts and roles]] |
| M5 | **No data copy**: the old projects hold test data only (Sherwin, 2026-12-19). Seed staging with fresh test data. | |
| M6 | No password import needed (no real users). | |
| M7 | Move images to the new storage as WebP. | D25 |
| M8 | Keep PSGC address tables and order status names. | |
| M9 | Freeze the old projects (read-only) after the pilot passes; delete them only after Sherwin says so. | |

## Removed from the old design
- Persona switching and multi-role accounts.
- Pending-offer rider flow (`rider-pending-offers`, `rider-respond`): the order **pool** is primary.
- Payment fields other than cash (D6).
- Separate JWT checks per project.
