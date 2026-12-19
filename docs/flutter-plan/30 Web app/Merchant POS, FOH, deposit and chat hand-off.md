---
tags: [web, merchant]
status: BUILT in prototype (2026-12-18, preview 1797608577-ef61)
asked: 2026-12-18 (Sherwin)
---
# Merchant POS, FOH, deposit and chat hand-off

Links: [[Merchant portal]], [[01 Decisions]], [[Accounts and roles]], [[Alerts and notifications]]

Status: **built in the prototype** on 2026-12-18 after Sherwin said "implement".

## 1. Merchant categories (store type)
- Each restaurant or shop has a category (example: Filipino, Fast food, Cafe, BBQ, Bakery, Pasalubong delicacies).
- The customer filters stores by category (the chip row on the Food and Pasalubong pages).
- The merchant picks the category on the Restaurant page. The admin keeps the list.

## 2. Large order deposit (merchant setting)
| Setting | Example |
|---|---|
| Large order starts at (order **total**, D27) | ₱2,000 |
| Deposit type | Percent of order total OR fixed amount |
| Deposit value | 30% or ₱500 |
| Merchant Official Payment Deposit Account QR | Uploaded picture (WebP, see D25) |

Flow:
1. Customer places a cash-on-delivery order at or above the limit.
2. The order chat gets an automatic message: "Your order is a large volume order in the Cash-on-Delivery category. To proceed, deposit XX% (₱XX) through the Merchant Official Payment Deposit Account." The QR shows in the message.
3. The customer pays the merchant directly (outside Byahe365). Byahe365 does not hold money.
4. FOH confirms the deposit. Then the order goes on. The rest is paid in cash on delivery.

## 3. Order chat with hand-off
- One chat thread for each order.
- Part 1: **merchant (FOH) and customer**, from order placed until the rider picks up.
- Hand-off line in the thread: "Your order is with Rider X now."
- Part 2: **rider and customer**, until delivered or cancelled. Then read-only (D23 time gate).
- Report button works in both parts (D23).

## 4. Merchant sub-roles
| Sub-role | Can do |
|---|---|
| POS | Watch the order list, accept, mark not available, prepare, ready. |
| FOH (front of house) | Confirm things that need confirming (deposit, "call me" items, customer questions). **Only FOH makes and gets calls** and chats with the customer. |
| Owner (merchant) | Everything above, plus menu, hours, deposit settings, QR, staff. |

## 5. POS mode (split screen)
- No pop-up for new orders. It stopped work on other orders.
- **Left side (always visible):** order list. New orders that nobody opened yet blink and have a colored background (not white). Sound still plays.
- **Right side:** the order being handled now, or any other page (menu, restaurant, chat). Only the right side changes.
- For tablets and computers. Phones keep the single page.

## Answers from Sherwin (2026-12-18 23:09)
| # | Question | Answer |
|---|---|---|
| 1 | Category list | Admin manages the list (add, edit, remove any time). A store picks **up to 3** categories. |
| 2 | Large order basis | **Order total (₱) only.** The deposit is **deducted** from the cash paid on delivery. |
| 3 | Deposit proof | Chat has a button **"Add proof of deposit"** (upload, WebP). The order detail shows the proof. **FOH or POS** can verify it (POS can open it on the right side). |
| 3b | Reminders and time limit | Chat reminds the customer **every 5 minutes** until proof is uploaded. At **30 minutes** with no proof, the order **cancels itself**. FOH or POS can also cancel early when there is no proof (example: last call is over, store is closing). |

## Answers from Sherwin (2026-12-18 23:21)
| # | Question | Answer |
|---|---|---|
| 4 | Store cancels after deposit | Merchant CAN cancel after the deposit is confirmed. Customer files a ticket; Byahe365 CSR resolves it (admin → Support Tickets). |
| 5 | Accounts | ONE account. After login pick a mode. One device in POS mode, one device in FOH mode. |
| 6 | Chat after hand-off | Merchant reads its part only (read-only). Rider sees only the part after hand-off. Only the customer sees the whole history. |
| 7 | Devices | FOH = phone only (messages, calls, deposit confirmation). POS = tablet and computer. |
| 7b | Merchants with only a phone | Need a way to see and monitor new orders without interruption → "One-phone mode" with a top bar, no pop-up. |
| 10 | When does a new order stop blinking | Only when someone taps **Accept**. |

## Claude's picks (not asked back; Sherwin can change)
- Deposit QR: admin checks it before customers see it (Admin → Deposit QR); a new QR or a new account name goes back to "waiting". Account name shows under the QR.
- No rider ↔ merchant chat.
- POS can read chats and confirm deposits, but cannot type or call ("Calls: FOH phone"). For a "call me" item, POS marks "FOH called".
- Hand-off moment = rider picks up the order (status On the Way).
- Deposit base = order total including delivery fee (Sherwin: "only total price").
- Demo button "Demo +5 min" in the customer chat to test reminders and auto-cancel.
