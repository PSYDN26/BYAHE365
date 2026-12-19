---
tags: [phase]
phase: A2
status: done (prototype)
updated: 2026-12-18
---
# Phase A2 — Merchant upgrade

Sherwin asked for these items on 2026-12-18.
Sherwin said "implement" on 2026-12-18. The prototype has all items (branch prototype-teal).

## Items
| # | Item | Summary |
|---|---|---|
| B1 | Merchant categories | Each restaurant or shop has a category. Customers filter by category. |
| B2 | Large order deposit | Merchant sets a large-order amount. Above it, a cash order needs an online deposit first. |
| B3 | Deposit QR | Merchant uploads the QR of its official payment account. The deposit message shows it. |
| B4 | Chat with hand-off | One order chat. Merchant and customer first. After hand-off: rider and customer. |
| B5 | Merchant sub-roles | POS and FOH. Only FOH makes and receives calls. FOH confirms things. |
| B6 | POS mode (split screen) | Left: order list, always on. Right: the open order and other pages. No pop-up. |

## B2 — Large order deposit
1. The merchant sets the large-order amount (₱).
2. The merchant sets the deposit: a percentage or a fixed amount.
3. A customer places a cash order above the large-order amount.
4. The order chat sends an automatic message:
   "Your order is a large volume order (cash on delivery). To continue, deposit XX% (₱XX) to the merchant's official payment account." The QR shows below.
5. The order waits until the deposit is confirmed.

## B4 — Chat hand-off
| Order step | Chat is between |
|---|---|
| Placed → ready for pickup | Merchant (FOH) and customer |
| Rider picked up (hand-off) | Rider and customer |
| Delivered or cancelled | Closed. Read and report only. |

## B6 — POS mode
- Left side: all orders. A new order that no one has acknowledged blinks and has a color (not white).
- Right side: the order that staff work on now, or any other page (menu, settings).
- The left side never changes when the right side changes.
- New orders do not open a pop-up in POS mode.

## Answered (2026-12-18)
- Categories: [[01 Decisions]] D20.
- Large order and deposit: D21, D22, D23.

- A new order blinks until Accept, not when opened: D29.
- Cancel after deposit, one account with modes, chat visibility, FOH phone, POS tablet/computer, phone-only merchants: D24 to D28.

## Claude picks (Sherwin can change)
| Question | Pick |
|---|---|
| Admin approves a new deposit QR? | No. |
| Account name under the QR? | Yes, shown. |
| Rider–merchant chat? | Not built. |
| Can POS send chat text or call? | No. POS reads the chat. POS can confirm deposits and cancel. |
| Deposit basis | Items total. The delivery fee goes to the rider. |
| Owner / manager role above POS and FOH | Not built. The one account does all settings. |

## What the prototype shows
- Merchant: after login, pick **POS mode**, **FOH mode** or **Phone only**. "Switch mode" and "Log out" are in every mode (see below).
- POS: collapsed sidebar (icons) on the far left, work area (dashboard, order detail, menu, store, profile) in the middle, live orders on the right (New, Preparing, Ready · rider, Done). The live orders side never changes. New orders blink orange until someone taps Accept (opening does not stop it).
- Log out and Switch mode: POS sidebar bottom, FOH header menu (⋮), Profile page (all modes) and the mode picker.
- FOH (phone frame): Needs you (proofs to check, "call me first"), Waiting for deposit (with cancel), Chats, Handed off (read only).
- Phone only: no pop-up. A blinking strip on top: "N new orders · tap to view".
- Store page: categories (max 3), large-order deposit (amount, % or ₱, example), account type and name, Upload QR.
- Customer: category chips from the admin list; deposit notice at checkout; deposit card on tracking (See QR, Add proof, time left); "File a ticket" after a cancel with a paid deposit.
- Admin: Customer App → Store categories (add, rename, delete). Delivery Ops → Reports & tickets (refund tickets, "Refund resolved").
- Demo time: 1 minute = 6 seconds. Reminder every 5 demo minutes; auto-cancel at 30.
