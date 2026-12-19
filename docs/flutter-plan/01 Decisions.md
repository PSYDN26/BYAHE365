---
tags: [decisions]
updated: 2026-12-19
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
| D10 | MVP covers only the user types that exist today. Rides, rentals, tours, activities and errands come later. | 2026-12-16 | Sherwin (defaults OK) |
| D11 | **Tickets are NOT in this sprint.** No ticket buying, no organizer portal, no scanner yet. The plan keeps them for a later sprint. | 2026-12-16 | Sherwin |
| D12 | The web app gets its own domain (for example `partners.byahe365.com`). | 2026-12-16 | Sherwin |
| D13 | Test on Android first. Build the iOS app at the same time (IPA in parallel). | 2026-12-16 | Sherwin |
| D14 | Team: Sherwin and Claude only. | 2026-12-16 | Sherwin |
| D15 | Two mobile apps from one code base: **Byahe365** (customer, Android + iOS) and **Byahe365 Partner** (rider now; Android first, iOS-ready). Why (best for scaling and maintainability): (1) background GPS and rider permissions stay only in the Partner app, so the customer app passes store review easily (D19); (2) each app is smaller and faster on low-end phones; (3) each app releases on its own, so a rider fix does not force a customer update; (4) a bug or leak in one app does not expose the other role's screens (D4); (5) one monorepo with shared packages (`byahe_core`, `byahe_ui`) keeps one copy of models, API clients and design, so maintenance cost stays low. | 2026-12-19 | Sherwin asked Claude to choose the best for scaling and maintainability |
| D16 | Build the **prototype UI first** with sample data. See [[Phase A - Prototype UI]]. | 2026-12-16 | Sherwin |
| D17 | **Hex tracking + route confirmation.** Rider confirms a road route before pickup. GPS trail is saved as H3 cells (res 9). Fee uses the confirmed road km, not a straight line. See [[Hex tracking and routes]]. | 2026-12-16 | Sherwin (details: Claude pick) |
| D18 | Own login only (phone/email + password). No Google/Facebook login, so Apple does not require Sign in with Apple. | 2026-12-16 | Claude pick |
| D19 | Background GPS only during an active delivery, with a visible notification. Partner app only. | 2026-12-16 | Claude pick |
| D20 | **Store categories.** Admin manages the category list (add, edit, remove). A store picks 1 to 3 categories. | 2026-12-18 | Sherwin |
| D21 | **Large order deposit.** The large-order rule uses only the order total (₱). The deposit is a % or a fixed ₱, set by the merchant. The customer pays it to the merchant's own QR account, outside Byahe365 (D6 stays true for the app). The deposit is deducted from the cash due at delivery. | 2026-12-18 | Sherwin |
| D22 | **Proof of deposit.** The customer taps "Add proof of deposit" in the order chat and uploads it. FOH or POS verifies it in the order detail. | 2026-12-18 | Sherwin |
| D23 | **Deposit timer.** The chat reminds the customer every 5 minutes until proof is uploaded. At 30 minutes the order cancels automatically. FOH or POS can cancel earlier if no proof is uploaded (for example, last call before closing). | 2026-12-18 | Sherwin |
| D24 | **Cancel after deposit.** The merchant can cancel after the deposit is confirmed. The customer then files a ticket. Byahe365 CSR (admin) resolves the refund. | 2026-12-18 | Sherwin |
| D25 | **One merchant account, modes per device.** After login, each device picks a mode: POS (tablet or computer) or FOH (phone). One device per mode. | 2026-12-18 | Sherwin |
| D26 | **FOH is phone only.** FOH sends chat messages, makes and receives calls, and confirms deposits. Only FOH calls. | 2026-12-18 | Sherwin |
| D27 | **Chat visibility after hand-off.** Merchant: own part, read only. Rider: only the part after hand-off. Customer: the whole history. | 2026-12-18 | Sherwin |
| D28 | **Phone-only merchants.** No new-order pop-up. A blinking strip on top shows new orders; orders blink in the list until accepted. | 2026-12-18 | Sherwin (mechanism: Claude pick) |
| D29 | **New order is acknowledged only by Accept.** Opening the order does not stop the blink. It stops when someone taps Accept (or the order is declined or cancelled). | 2026-12-18 | Sherwin |
| D30 | **POS layout.** Collapsed sidebar on the left, work area (explore) in the middle, live orders on the right. Log out and Switch mode are available to every merchant user in every mode. | 2026-12-19 | Sherwin |
| D31 | **PROPOSED — waits for Sherwin's OK.** One new Supabase project for production (schemas `core`, `food`, `tickets`) instead of 3 projects. Replaces D9 when approved. See [[Database choice]]. | 2026-12-19 | Claude proposal (Sherwin asked) |
| D32 | **DPO is Sherwin** until the company names another. | 2026-12-19 | Sherwin |
| D33 | **SMS OTP through Semaphore** (Sherwin's paid account), via the Supabase Send SMS Hook. See [[SMS OTP with Semaphore]]. | 2026-12-19 | Sherwin |
| D34 | **Free WebRTC calls**: Supabase Realtime signaling + Cloudflare STUN/TURN (free allowance). No paid calls provider. See [[Calls with WebRTC]]. | 2026-12-19 | Sherwin asked for free; details Claude pick |
| D35 | **Lowest-cost stack**: 1 Supabase Pro project, free tiers for dev/staging, tiles on R2, small OSRM server. Target ≈ $35–45/month for the pilot. See [[Budget]]. | 2026-12-19 | Sherwin asked to optimize |
| D36 | **All users 18+.** Give GDPR-level privacy rights to all users. Legal drafts in `docs/legal/` need a Philippine lawyer's review before use. | 2026-12-19 | Claude pick (Sherwin asked for PH + international compliance) |

## Not yet confirmed
- D17 details, D18, D19 are Claude picks. Sherwin can change them.
- Is `byahe365.com` on Sherwin's Cloudflare account? See [[Open questions]] Q3.
