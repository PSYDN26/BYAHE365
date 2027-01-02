---
tags: [architecture, auth]
updated: 2026-12-25
---
# Accounts and roles

Decisions: [[01 Decisions]] D38 (one number, several roles; replaced D4), D15 (two apps), D18 (own login), D30 (merchant modes).

## Login
- **Supabase Auth**: phone number + password. Phone verified by OTP through Semaphore ([[SMS OTP (Semaphore)]]). Foreign users: email + email OTP.
- No Google/Facebook login (D18), so no Sign in with Apple is needed.
- Admin and CSR: 2-step login (TOTP) required.
- Session rules: [[Security plan]] §1.

## Roles
| Role | App | How the account is made |
|---|---|---|
| `customer` | Byahe365 | Sign up in the app |
| `delivery_rider` | Partner | Same number as the customer account is fine: sign in to the Partner app and apply → KYC → admin approves |
| `merchant` | Partners web | Same number is fine: apply on the web → business KYC (ITA) → admin approves |
| `csr` | Partners web | Made by super admin |
| `admin_manager`, `admin_executive` | Partners web | Made by super admin; permissions table decides menus |
| `super_admin` | Partners web | Made by hand at setup |
| `event_organizer` | Later (D11) | — |

## Merchant modes (one account, D30)
After login a live store opens in POS (D43); Change mode offers the others: **POS** (tablet/computer), **FOH** (phone), **One-phone**. Modes change the screens, not the permissions. One device holds each mode (built 2026-12-25, B365-032). Change mode and Log out are always in the menu.

## In the apps
1. After login, the app asks for its own role (`core.account_roles`): customer in the Customer app, rider in the Rider app, merchant or staff on the web.
2. No such role yet → offer to add it (customer: at once; rider/merchant: apply, then wait for approval). Staff numbers cannot add other roles.
3. Role and owner are checked again on the server for every action.

## Old users with many roles
See [[Backend changes]] M4.
