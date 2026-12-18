---
tags: [phase]
phase: A2
status: queued
updated: 2026-12-18
---
# Phase A2 — Merchant upgrade (queued)

Sherwin asked for these items on 2026-12-18.
Build them together, only when Sherwin says "implement".
Answer the open questions first.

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

## Open questions
See the questions sent to Sherwin on 2026-12-18. Put the answers in [[01 Decisions]].
