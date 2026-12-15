---
tags: [architecture, notifications]
---
# Alerts and notifications

Decision: [[01 Decisions]] D7 — this is very important.

## Three layers
1. **Push** — the phone shows it when the app is closed. Use Firebase Cloud Messaging (FCM).
2. **In-app inbox** — a list of all notifications. It uses the current `notifications` table.
3. **Live alert** — a loud sound and a full-screen card while the app is open.

## Who gets what
| Event | Customer | Rider | Merchant (web) | Admin (web) |
|---|---|---|---|---|
| New order | — | — | Live alert + sound + browser notification | Live list |
| Order accepted / rejected | Push | — | — | — |
| Order ready for pickup | — | Push + sound to riders in the city | — | — |
| Rider picked up | Push | — | Update | — |
| Delivered | Push | — | Update | — |
| Order is late (SLA) | — | Push | Alert | Alert |
| KYC approved / rejected | Push | Push | Email or inbox | — |
| Application approved | Push | Push | Inbox | — |
| Ticket bought | Push | — | — | — |
| Event reminder (1 day before) | Push | — | — | — |

## Rules
- Every push is also saved in the inbox.
- Tap a push to open the right screen (order, ticket, KYC).
- The rider alert must play sound even when the phone is silent, if the OS lets it. Use a high-priority Android channel.
- The merchant web page plays a sound loop until someone presses "Accept" or "Reject".
- Do not send more than one push for the same status change.

## Backend work
See [[Backend changes]] items B3, B4 and B5.
