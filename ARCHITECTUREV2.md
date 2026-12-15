# Byahe365 Architecture V2
### Status: June 24, 2026 — Post Core API + Admin Panel Completion

---

## What This Document Is

V1 of ARCHITECTURE.md was a planning document. This is the ground-truth record of what was actually built, what was intentionally deferred, and a concrete roadmap for what comes next — including which work belongs in this codebase and which requires new separate Bolt projects.

---

## Part 1 — What Was Actually Built (This Project)

### Database Schema — 9 Tables, 7 Migrations

| Table | Migration | What it holds |
|---|---|---|
| `users` | 20260623045542 | Identity: byahe_id, email, password_hash, phone, status |
| `profiles` | 20260623045542 + 2 alters | display_name, avatar_url, kyc_status, kyc_data (jsonb), review fields |
| `roles` | 20260623045542 | 14 platform roles, seeded |
| `user_roles` | 20260623045542 | Many-to-many user ↔ role, with assigned_by |
| `organizations` | 20260623045542 | name, type (lgu/business/internal), region |
| `organization_members` | 20260623045542 | Many-to-many user ↔ org, with role_within_org |
| `partner_applications` | 20260623092846 | Role upgrade requests: status, form_data (jsonb), reviewer fields |
| `audit_log` | 20260624060156 | Immutable event log: actor, action, target, details (jsonb) |
| `permissions` | 20260624081436 | 11 named permissions |
| `role_permissions` | 20260624081436 | Role → permission mappings, admin-editable |

**All tables have RLS enabled.** Service-role access only for audit_log. User-scoped policies everywhere else.

---

### Edge Functions — 19 Deployed

#### Public / User-Facing

| Function | Method(s) | Purpose |
|---|---|---|
| `auth-register` | POST | Create user, auto-assign `customer` role, return JWT |
| `auth-login` | POST | Verify password, return signed JWT |
| `auth-refresh` | POST | Re-issue JWT before expiry |
| `auth-me` | GET | Return full profile + roles (used by all sub-apps) |
| `user-sync` | POST | Idempotent identity handshake for sub-apps |
| `kyc-upload` | POST | Upload ID photo to `kyc-documents` storage bucket |
| `kyc-submit` | POST | Submit KYC form data, set status to `pending` |
| `partner-apply` | GET / POST | View own applications; submit partner role request |

#### Admin (all require valid JWT + permission check)

| Function | Method(s) | Permission required |
|---|---|---|
| `admin-stats` | GET | `view_reports` |
| `admin-users` | GET | `view_users` |
| `admin-kyc-review` | GET | `view_kyc` |
| `admin-kyc-review` | POST | `approve_kyc` |
| `admin-applications` | GET | `view_applications` |
| `admin-review-application` | POST | `approve_applications` |
| `admin-organizations` | GET | `view_organizations` |
| `admin-organizations` | POST | `manage_organizations` |
| `admin-organization-detail` | GET | `view_organizations` |
| `admin-organization-detail` | PATCH / DELETE | `manage_organizations` |
| `admin-org-members` | POST / DELETE | `manage_organizations` |
| `admin-audit-log` | GET | `view_audit_log` |
| `admin-permissions` | GET | `view_reports` |
| `admin-permissions` | POST / DELETE | `manage_permissions` |
| `assign-role` | POST | `manage_users` |

**All 11 admin functions use DB-driven permission checks.** No hardcoded role arrays remain.

---

### Frontend Pages — 12 Screens in This App

#### Consumer Shell (`/`)

| Route | Page | Status |
|---|---|---|
| `/` | SplashPage | Done |
| `/login` | LoginPage | Done |
| `/register` | RegisterPage | Done |
| `/home` | HomePage | Done — service grid, promos |
| `/services` | ServicesPage | Done — full service directory |
| `/profile` | ProfilePage | Done — KYC submit, partner apply |
| `/feed` | FeedPage | Done |
| `/qr` | QRPage | Done |
| `/coupons` | CouponsPage | Done |

#### Admin Panel (`/admin/*`)

| Route | Page | Status |
|---|---|---|
| `/admin` | AdminDashboard | Done — live stats |
| `/admin/applications` | AdminApplicationsPage | Done — approve/reject queue |
| `/admin/users` | AdminUsersPage | Done — user list, role assign, KYC view |
| `/admin/orgs` | AdminOrgsPage | Done — CRUD + member management |
| `/admin/audit` | AdminAuditPage | Done — filterable event log |
| `/admin/permissions` | AdminPermissionsPage | Done — role/permission matrix |

---

### JWT Contract

```json
{
  "sub": "uuid",
  "byahe_id": "BYAHE-000001",
  "email": "user@example.com",
  "name": "Display Name",
  "roles": ["customer", "merchant"],
  "iss": "byahe365-core",
  "iat": 1700000000,
  "exp": 1700604800
}
```

Signed with `BYAHE_JWT_SECRET` (stored in Supabase Edge Function secrets). All sub-apps verify this same secret.

---

### Roles Seeded

**External (partner/user roles)**
`customer`, `merchant`, `delivery_rider`, `tnvs_driver`, `errand_runner`, `car_rental_provider`, `event_organizer`, `tour_operator`, `activity_provider`, `lgu_partner`

**Internal (admin roles)**
`customer_service`, `admin_executive`, `admin_manager`, `super_admin`

---

## Part 2 — What Was Intentionally Deferred (Still In This Project)

These items belong in this codebase but haven't been built yet. They can be added as new migrations + edge functions + frontend pages without touching anything existing.

### Phase 3 — Wallet

**Why deferred:** Sub-apps (Food, Tickets, etc.) must reach real transaction volume before a wallet makes sense. Premature wallet = premature complexity.

**When to build:** After at least one sub-app is in production with real orders.

**What's needed:**

```
New tables:
  wallet_accounts  → user_id, balance (numeric), currency, created_at
  wallet_ledger    → id, account_id, type (credit/debit), amount, ref_id, ref_type, created_at

New edge functions:
  wallet-balance   GET   Returns current balance
  wallet-credit    POST  Admin/system adds funds (requires manage_wallet permission)
  wallet-debit     POST  Sub-apps deduct for purchases (requires service_role)
  wallet-history   GET   Paginated ledger entries

New admin page:
  /admin/wallet    View wallet accounts, manual credit/debit, ledger audit

New permissions to seed:
  view_wallets, manage_wallets
```

---

### Phase 5a — Notifications

**Why deferred:** Nothing is generating events that would trigger notifications yet.

**What's needed:**

```
New table:
  notifications → id, user_id, title, body, type, read_at, created_at, ref_id, ref_type

New edge functions:
  notifications-list    GET   User's notifications, unread count
  notifications-read    POST  Mark one or all as read
  notify-user           POST  Internal — creates a notification (called by other functions)

Consumer UI:
  Notification bell in AppShell header
  /notifications page (full list)

Trigger points (call notify-user from):
  admin-kyc-review → on approve/reject
  admin-review-application → on approve/reject
  (future) order placed, order delivered
```

---

### Phase 5b — Support Tickets

**Why deferred:** No users in production yet.

**What's needed:**

```
New tables:
  support_tickets → id, user_id, subject, status, priority, created_at
  support_messages → id, ticket_id, sender_id, body, created_at

New edge functions:
  support-submit    POST  User opens a ticket
  support-list      GET   User sees their tickets
  support-reply     POST  User or agent replies
  admin-support     GET   Agent queue with filters

New admin page:
  /admin/support   Ticket list + conversation view

New permission:
  manage_support
```

---

## Part 3 — What Lives Here vs. New Projects

### This project IS the Core API + Consumer Shell + Admin Panel.

It is the **identity backbone** for the entire Byahe365 ecosystem. Every other app plugs into it.

**What should always stay in this project:**
- User registration / login / JWT
- KYC flow
- Role management + permissions
- Organization management
- Partner application flow
- Wallet (when built)
- Notifications (when built)
- Admin panel for all of the above

**What should NEVER be added here:**
- Domain-specific business logic (food orders, ticket bookings, ride dispatch)
- Domain-specific databases (menus, seats, routes)
- Domain-specific UI beyond the consumer shell service directory

---

## Part 4 — External Projects to Build

Each is a separate Bolt project connected to this Core API via the JWT contract.

### Sub-App Contract (every project below must follow this)

1. Store `BYAHE_JWT_SECRET` in Edge Function secrets (same secret as this project)
2. On first user visit: call `POST core-api/user-sync` with Bearer token
3. Store a local `users` table keyed by `external_user_id = BYAHE-XXXXXX`
4. Verify JWT on every authenticated Edge Function request
5. Use Cash/GCash/Maya/PayMongo for payments (wallet optional post-Phase 3)
6. Expose `GET /orders?user=BYAHE-XXXXXX` for future wallet/ledger aggregation

---

### Project 1 — Byahe365 Food (`food.byahe365.com`)

**Who uses it:** Customers order food. Merchants manage menus. Riders deliver.

**Roles involved:** `customer`, `merchant`, `delivery_rider`

**Tables to build (in Food's own Supabase):**
```
restaurants       → merchant_byahe_id, name, address, municipality, category, is_open
menu_categories   → restaurant_id, name, display_order
menu_items        → category_id, name, description, price, is_available, photo_url
orders            → id, customer_byahe_id, restaurant_id, status, total, address, created_at
order_items       → order_id, item_id, quantity, unit_price
order_tracking    → order_id, rider_byahe_id, status_history (jsonb)
```

**Edge functions to build:**
```
food-restaurants  GET   Browse/search restaurants
food-menu         GET   Restaurant menu
food-order        POST  Place order
food-order-status GET   Track order
food-order-list   GET   Order history (exposes /orders?user=BYAHE-XXXXXX)
merchant-orders   GET   Merchant sees incoming orders
merchant-update   POST  Accept / mark ready / reject
rider-pickup      POST  Rider accepts delivery
rider-deliver     POST  Rider marks delivered
```

**Screens:** Home feed, restaurant page, cart, checkout, order tracking, merchant dashboard, rider queue.

**Complexity:** High. This is the most complex sub-app. Build last or in parallel with a dedicated team.

---

### Project 2 — Byahe365 Tickets (`tickets.byahe365.com`)

**Who uses it:** Customers book event tickets. Event organizers manage events.

**Roles involved:** `customer`, `event_organizer`

**Tables:**
```
events       → organizer_byahe_id, title, description, date, venue, municipality, category
ticket_types → event_id, name, price, capacity, sold_count
bookings     → id, customer_byahe_id, event_id, ticket_type_id, quantity, total, status, qr_code
```

**Edge functions:**
```
events-list      GET   Browse/search events
event-detail     GET   Event + ticket types
ticket-book      POST  Purchase tickets, generate QR codes
ticket-list      GET   Customer's bookings (exposes /orders?user=BYAHE-XXXXXX)
organizer-events GET   Organizer's event list
organizer-create POST  Create event
organizer-update PATCH Edit event
ticket-validate  POST  Scan QR at door (requires organizer role)
```

**Screens:** Event discovery, event detail, checkout, my tickets (with QR), organizer dashboard.

**Complexity:** Medium. No real-time dispatch. Good starting project.

---

### Project 3 — Byahe365 Tours & Activities (`tours.byahe365.com`)

**Who uses it:** Customers book tours and activities. Tour operators and activity providers list offerings.

**Roles involved:** `customer`, `tour_operator`, `activity_provider`

**Tables:**
```
tour_packages    → provider_byahe_id, title, description, price, duration, max_pax, municipality
tour_schedules   → package_id, date, available_slots
tour_bookings    → id, customer_byahe_id, schedule_id, pax_count, total, status
activities       → provider_byahe_id, title, category, price_per_person, municipality
activity_bookings → id, customer_byahe_id, activity_id, date, pax_count, total, status
```

**Complexity:** Medium. Similar booking pattern to Tickets.

---

### Project 4 — Byahe365 Rides (`rides.byahe365.com`)

**Who uses it:** Customers book TNVS rides or errands.

**Roles involved:** `customer`, `tnvs_driver`, `errand_runner`

**This is a real-time dispatch problem.** Requires:
- WebSockets or Supabase Realtime for live driver location
- Driver availability state machine
- Geolocation matching

**Complexity:** Very High. Do not start until Food is stable. Requires dedicated real-time architecture session.

---

### Project 5 — Byahe365 Car Rental (`rental.byahe365.com`)

**Who uses it:** Customers rent vehicles. Car rental providers list fleet.

**Roles involved:** `customer`, `car_rental_provider`

**Tables:**
```
vehicles         → provider_byahe_id, make, model, year, plate, type, price_per_day, photos
vehicle_bookings → id, customer_byahe_id, vehicle_id, start_date, end_date, total, status
```

**Complexity:** Low-Medium. Date-range availability is the main challenge.

---

### Project 6 — LGU Dashboard (`lgu.byahe365.com`)

**Who uses it:** `lgu_partner` users — municipal tourism offices, provincial offices.

**This is a read-only analytics dashboard**, not a transaction app. It consumes aggregated data from the Core API and all sub-apps.

**What it shows:**
- Registered users by municipality
- Verified KYC counts
- Active merchants by category
- Events and bookings in their jurisdiction
- Partner application pipeline

**Tables (in Core API, not a new project):**
```
This project does NOT get its own Supabase. It reads from the Core API
via a new set of edge functions scoped by municipality/org.
```

**New edge functions to add to THIS project:**
```
lgu-stats     GET   Aggregated stats scoped to org's municipality
lgu-users     GET   Users with lgu_partner org membership in their area
lgu-merchants GET   Merchants in their municipality
```

**Complexity:** Low. Read-only. Build after Food is live and generating real data.

---

## Part 5 — Build Order Recommendation

```
Already done:
  [x] Core API + Home Shell + Admin Panel (this project)

Next — Phase 3 (in this project):
  [ ] Wallet tables + edge functions + admin UI
  [ ] Notifications table + edge functions + bell UI

External projects — recommended order:
  1. Tickets       — medium complexity, clean bounded domain, good pilot
  2. Tours         — similar pattern to Tickets, quick to follow
  3. Car Rental    — simplest domain, date-range booking only
  4. LGU Dashboard — read-only, build when data exists to show
  5. Food          — highest complexity, start after simpler apps prove the JWT contract
  6. Rides         — real-time dispatch, tackle last with dedicated architecture

Total new Bolt projects needed: 6
```

---

## Part 6 — Shared Constraints Across All Projects

1. **JWT verification** — every Edge Function that touches user data must verify `BYAHE_JWT_SECRET`
2. **user-sync on first visit** — no exceptions; all projects must maintain a local users table keyed to `BYAHE-XXXXXX`
3. **No purple in UI** — brand colors are `#0F5C4D` (green), `#F7941D` (orange), `#0f172a` (dark)
4. **Font** — `Plus Jakarta Sans` across all projects for visual consistency
5. **No passwords stored** — authentication only ever goes through Core API; sub-apps receive and verify JWTs, they never handle credentials
6. **RLS on every table** — no exceptions; service_role for system writes, user-scoped policies for direct reads
7. **Audit everything admin** — any action taken by an internal role must log to `audit_log` via the Core API
