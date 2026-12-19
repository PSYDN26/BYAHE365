---
tags: [architecture, admin, customer-home]
---
# Homepage manager and suggestions

Decision: [[01 Decisions]] D21. Scope: D20.

## What the admin controls
| Part | What admin can do |
|---|---|
| Hero photos | Add, replace, hide, delete, change order. Photos rotate every 4.5 s. |
| Featured deals | Add, edit text, hide, delete. Each deal opens one service: Food, Express or Pasalubong. |
| Featured food | Mode **Manual** (admin picks stores, in order) or **Automatic** (score). Show top 3, 4 or 5. |

## Automatic score
Each customer gets an own list. Closed stores are skipped.

`score = sum(weight x factor) / sum(weights)`. Each factor is 0 to 1.

| Factor | Formula | Default weight |
|---|---|---|
| Previous orders | orders by this customer at the store / most orders at one store | 35% |
| Recommendations | share of customers who recommend the store | 20% |
| Distance | 1 - 0.9 x road km / farthest road km (from the delivery address) | 25% |
| Merchant reviews | Bayesian rating: ((rating x n + 4.0 x 20) / (n + 20) - 3) / 2 | 20% |

The customer card shows the 2 strongest reasons, for example "You ordered 3x" and "94% recommend".

## Backend (Phase B)
- Table `home_content` (hero photos, deals, mode, weights, manual picks). Admin only can write.
- Compute the score in a Supabase function per customer. Cache 10 minutes.
- New stores with few reviews get the Bayesian prior (4.0), so one 5-star review does not put them on top.

## Prototype
Admin → Homepage. Customer Home reads the same data, so changes show at once.
