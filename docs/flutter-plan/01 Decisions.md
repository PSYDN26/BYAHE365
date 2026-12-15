---
tags: [decisions]
updated: 2026-12-15
---
# Decisions

These rules are fixed. Do not change them without Sherwin's approval.

| # | Decision | Date | Source |
|---|---|---|---|
| D1 | Build in Flutter. One mobile app (Android and iOS). One web app (Flutter Web). | 2026-12-15 | Sherwin |
| D2 | Mobile app is for customers, delivery riders and the organizer scanner. | 2026-12-15 | Sherwin |
| D3 | Web app is for admins, merchants, event organizers. | 2026-12-15 | Sherwin |
| D4 | **One role for each account.** No persona switch. A merchant who wants to order food uses a second, customer account. | 2026-12-15 | Sherwin |
| D5 | Keep screens simple. Each role sees only its own menu. | 2026-12-15 | Sherwin |
| D6 | **Cash only** for the MVP. No GCash, no card, no wallet. | 2026-12-15 | Sherwin |
| D7 | **Alerts and notifications are very important.** They are a Must for every role. See [[Alerts and notifications]]. | 2026-12-15 | Sherwin |
| D8 | Event organizers get a **Scanner** in the mobile app. | 2026-12-15 | Sherwin |
| D9 | Keep the current Supabase backends (Core, Food, Tickets). Flutter calls the same edge functions. | 2026-12-15 | Claude suggestion |
| D10 | MVP covers only the user types that exist today. Rides, rentals, tours, activities and errands come later. | 2026-12-15 | Claude default, not yet confirmed |

## Not yet confirmed
- The MoSCoW form had no answers saved when this plan was made. The plan uses Claude's default answers. See [[03 MVP scope (MoSCoW)]].
- See [[Open questions]].
