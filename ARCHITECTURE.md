# Byahe365 Ecosystem Architecture

## Overview

Byahe365 is a multi-sided platform (super app) serving customers, merchants, drivers, event organizers, tour operators, and government partners in Oriental Mindoro, Philippines. The architecture separates **identity infrastructure** from **domain apps**.

---

## Project Structure

| Project | Domain | Purpose |
|---------|--------|---------|
| **Core API** | core-api.byahe365.com | Identity, roles, permissions, organizations, JWT |
| **Home Shell** | app.byahe365.com | Consumer super app — service directory, profile, partner onboarding |
| **Food** | food.byahe365.com | Food ordering (separate Bolt project) |
| **Tickets** | tickets.byahe365.com | Event ticketing (separate Bolt project) |
| **Admin** | admin.byahe365.com | Internal operations panel |
| **LGU** | lgu.byahe365.com | Government partner analytics |

---

## Phase 1 — Core API (Identity Infrastructure)

### Database Schema

```
users
├── id (uuid, PK)
├── byahe_id (text, unique, BYAHE-XXXXXX)
├── email (text, unique)
├── password_hash (text)
├── phone (text)
├── status (text: active | suspended)
├── created_at (timestamptz)
└── updated_at (timestamptz)

profiles
├── id (uuid, PK)
├── user_id (uuid, FK -> users.id)
├── display_name (text)
├── avatar_url (text)
├── kyc_status (text: none | pending | verified | rejected)
├── kyc_submitted_at (timestamptz)
└── updated_at (timestamptz)

roles
├── id (uuid, PK)
├── role_name (text, unique)
└── description (text)

user_roles
├── user_id (uuid, FK -> users.id)
├── role_name (text, FK -> roles.role_name)
├── assigned_at (timestamptz)
└── assigned_by (uuid, nullable)
  PK: (user_id, role_name)

organizations
├── id (uuid, PK)
├── name (text)
├── type (text: lgu | business | internal)
├── region (text)
├── created_at (timestamptz)
└── updated_at (timestamptz)

organization_members
├── user_id (uuid, FK -> users.id)
├── org_id (uuid, FK -> organizations.id)
├── role_within_org (text)
├── joined_at (timestamptz)
  PK: (user_id, org_id)
```

### Edge Functions

| Function | Method | Auth | Purpose |
|----------|--------|------|---------|
| `auth-register` | POST | Public | Create user, assign customer role, return JWT |
| `auth-login` | POST | Public | Verify password, return JWT |
| `auth-refresh` | POST | Bearer | Re-issue JWT before expiry |
| `auth-me` | GET | Bearer | Return profile + roles (used by sub-apps) |
| `user-sync` | POST | Bearer | Idempotent identity handshake for sub-apps |
| `assign-role` | POST | Admin only | Add role to user |

### JWT Payload

```json
{
  "sub": "uuid",
  "byahe_id": "BYAHE-000001",
  "email": "user@example.com",
  "name": "Christian M.",
  "roles": ["customer"],
  "iss": "byahe365-core",
  "iat": 1700000000,
  "exp": 1700604800
}
```

### Token Storage

- Stored in localStorage on the home shell domain
- Sub-apps call `core-api/auth/me` with `Authorization: Bearer <token>`
- No tokens in URLs — ever

---

## Phase 2 — Home Shell (app.byahe365.com)

### Routes

| Path | Screen | Description |
|------|--------|-------------|
| `/` | Home | Hero, services grid, promos, nearby food |
| `/login` | Login | Email + password form |
| `/register` | Register | Create account form |
| `/profile` | Profile | User info, roles, partner application |
| `/services` | Services | Full service directory |

### Auth Flow

1. App loads → checks localStorage for `byahe_token`
2. If found → calls `auth-me` to validate
3. If invalid/missing → shows Login screen
4. After login → stores token, loads home with live data

### Live Data

- User name from JWT decode
- Roles from `/auth/me` response
- Wallet card: REMOVED (Phase 3)
- Notifications: REMOVED (Phase 5)

---

## Phase 3 — Wallet (Future)

Added to core-api ONLY after sub-apps generate real usage.

- `wallet_accounts` table
- `wallet_ledger` table
- Edge Functions: balance, credit, debit, transactions
- Sub-apps use Cash/GCash/Maya/PayMongo until wallet launches

---

## Phase 4 — Admin Panel (Future)

Separate Bolt project. Calls core-api for all data.

- KYC approval queue
- User/role management
- Organization management
- Audit logging

---

## Phase 5 — LGU Dashboard + Notifications + Support (Future)

- LGU: scoped analytics by municipality
- Notifications: table in core, PWA push
- Support: ticket system

---

## Sub-App Contract

Every sub-app (food, tickets, rides, etc.) MUST:

1. Store `BYAHE_JWT_SECRET` in Edge Function secrets
2. On first user visit: call `POST core-api/user-sync` with Bearer token
3. Create local `users` record with `external_user_id = BYAHE-XXXXXX`
4. Verify JWT on every authenticated request
5. Use Cash/GCash/Maya for payments (wallet optional in Phase 3+)
6. Expose `GET /orders?user=BYAHE-XXXXXX` for future aggregation

---

## Platform Roles

### External Roles
- customer
- merchant
- delivery_rider
- tnvs_driver
- errand_runner
- car_rental_provider
- event_organizer
- tour_operator
- activity_provider
- lgu_partner

### Internal Roles
- customer_service
- admin_executive
- admin_manager
- super_admin

### Multi-Role Support

A single user can hold multiple roles:

```
BYAHE-000001 → customer, merchant, event_organizer
```

---

## Permissions (Phase 4)

Role-based permission checks (not hardcoded role strings):

```
permissions: view_orders, refund_order, approve_merchant, manage_users, ...
role_permissions: admin_manager → [manage_users, view_reports, approve_merchants]
```

---

## Organization Hierarchy

```
SUPER ADMIN
├── Admin Manager
│   ├── Admin Executive
│   └── Customer Service
├── LGU Partners (as organizations)
│   ├── Provincial Tourism Office
│   ├── City Tourism Office
│   └── Municipal Tourism Office
├── Merchants / Food Partners
├── Event Organizers / Tour Operators
├── Activity Providers / Car Rental Providers
├── TNVS Drivers / Delivery Riders / Errand Runners
└── Customers
```
