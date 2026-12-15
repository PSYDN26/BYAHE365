---
tags: [web, merchant]
role: merchant
---
# Merchant portal

Role: `merchant`. App: web.

## Side menu and screens
| Screen | What it does | Old React file |
|---|---|---|
| Orders (home) | New, preparing, ready columns. Accept / Reject / Ready buttons. | `merchant/MerchantOrdersPage.tsx`, `MerchantOrderDetailPage.tsx` |
| Menu | Categories and items. Price. Photo. Available switch. | `merchant/MerchantMenuPage.tsx` |
| Restaurant | Name, photos, address pin, open / closed. | `merchant/MerchantRestaurantPage.tsx` |
| Dashboard | Today's orders and sales (cash). | `merchant/MerchantDashboard.tsx` |
| Business hours | Should. | — |

## New-order alert (Must)
1. A new order arrives.
2. The page plays a sound loop and shows a big card.
3. The browser shows a notification if the tab is in the background.
4. The sound stops when the merchant presses Accept or Reject.
5. If no one acts in 3 minutes, send an alert to admin.

Note: The browser must allow sound. On first login, ask the merchant to press "Turn on sound".
