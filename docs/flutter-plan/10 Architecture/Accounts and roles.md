---
tags: [architecture, auth]
updated: 2026-12-19
---
# Accounts and roles

Decisions: [[01 Decisions]] D4 (one role per account), D15 (two apps), D18 (own login), D30 (merchant modes).

## Login
- **Supabase Auth**: phone number + password. Phone verified by OTP through Semaphore ([[SMS OTP (Semaphore)]]). Foreign users: email + email OTP.
- No Google/Facebook login (D18), so no Sign in with Apple is needed.
- Admin and CSR: 2-step login (TOTP) required.
- Session rules: [[Security plan]] §1.

## Roles
| Role | App | How the account is made |
|---|---|---|
| `customer` | Byahe365 | Sign up in the app |
| `delivery_rider` | Partner | Apply with a **new** account in the Partner app → KYC → admin approves |
| `merchant` | Partners web | Apply on the web → business KYC (ITA) → admin approves |
| `csr` | Partners web | Made by super admin |
| `admin_manager`, `admin_executive` | Partners web | Made by super admin; permissions table decides menus |
| `super_admin` | Partners web | Made by hand at setup |
| `event_organizer` | Later (D11) | — |

## Merchant modes (one account, D30)
After login the merchant picks a mode on each device: **POS** (tablet/computer), **FOH** (phone), **One-phone**. Modes change the screens, not the permissions. Only FOH (and One-phone) can call and confirm deposits. Change mode and Log out are always in the menu and in Profile.

## In the apps
1. After login, read the role from the session.
2. Wrong app for the role → "This account is for the Partner app" (or web) and log out.
3. Role and owner are checked again on the server for every action.

## Old users with many roles
See [[Backend changes]] M4.
