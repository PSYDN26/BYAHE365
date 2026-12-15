# Byahe365 — Super-App Architecture & General Build Plan

---

## The Core Principle

**The gateway app (byahe365.com) owns all UI. The user never leaves.**

One PWA. One login. One profile. One wallet. One notification center. One router.

Module backends are separate Supabase projects (database + edge functions). They have no frontend. They are APIs. The gateway calls them.

This is exactly how Grab Merchant and GCash Business work. Persona switching changes the nav and routes. No new app. No redirect. No second login.

---

## Architecture Overview

```
byahe365.com  (Single PWA — owns all UI)
      │
      │  Authorization: Bearer <JWT>
      │
      ├── Core API          (this Supabase project — auth, profiles, KYC, orgs)
      ├── Tickets API       (separate Supabase project — events, bookings)
      ├── Food API          (separate Supabase project — restaurants, orders)
      ├── Rides API         (separate Supabase project — trips, drivers)
      ├── Rentals API       (separate Supabase project — vehicles, fleet)
      └── Tours API         (separate Supabase project — packages, itineraries)
```

The JWT is issued by the Core API at login. It contains:
- `byahe_id` — the user's unique BYAHE-XXXXXX identifier
- `roles` — array of approved roles (e.g. `["customer", "event_organizer"]`)
- `email`, `name`, `exp`

Every module API verifies this JWT using the shared `BYAHE_JWT_SECRET` (HMAC-SHA256). No module issues its own tokens.

---

## Persona System

### How it works

1. User has one account. One login. One JWT.
2. Their `roles` array determines which personas they can activate.
3. `activePersona` is stored in `localStorage` as `byahe_persona`.
4. When a user switches persona, `AppShell.tsx` swaps the nav. `App.tsx` enforces route guards. The user is navigated to the persona's home route.
5. No page reload. No new session. No redirect.

### Persona nav definitions

**Customer** (default for all users)
```
Bottom Nav: Home · Services · Bookings · Notifications · Profile
Home route: /home
```

**Event Organizer** (requires role: `event_organizer`)
```
Bottom Nav: Dashboard · Events · Bookings · Reports · Profile
Home route: /organizer
```

**Merchant** (requires role: `merchant`)
```
Bottom Nav: Dashboard · Orders · Menu · Reports · Profile
Home route: /merchant
```

**Delivery Rider** (requires role: `delivery_rider`)
```
Bottom Nav: Dashboard · Trips · Earnings · Profile
Home route: /rider
```

**TNVS Driver** (requires role: `tnvs_driver`)
```
Bottom Nav: Dashboard · Trips · Earnings · Profile
Home route: /driver
```

**Tour Operator** (requires role: `tour_operator`)
```
Bottom Nav: Dashboard · Tours · Bookings · Reports · Profile
Home route: /tours/manage
```

**Car Rental Provider** (requires role: `car_rental_provider`)
```
Bottom Nav: Dashboard · Fleet · Bookings · Reports · Profile
Home route: /rentals/manage
```

### How to add a persona in code

1. Add nav to `AppShell.tsx → PERSONA_NAV`:
   ```typescript
   merchant: [
     { icon: "fa-gauge-high",   label: "Dashboard", path: "/merchant" },
     { icon: "fa-bag-shopping", label: "Orders",    path: "/merchant/orders" },
     { icon: "fa-utensils",     label: "Menu",      path: "/merchant/menu" },
     { icon: "fa-chart-bar",    label: "Reports",   path: "/merchant/reports" },
     { icon: "fa-user",         label: "Profile",   path: "/profile" },
   ]
   ```

2. Add home route to `ProfilePage.tsx → PERSONA_HOME`:
   ```typescript
   merchant: "/merchant",
   ```

3. Add mode badge to `AppShell.tsx → PERSONA_BADGE`:
   ```typescript
   merchant: { label: "Merchant", color: "#2563eb" },
   ```

4. Create screens in `src/<role>/` (e.g. `src/merchant/`).

5. Add route guard and routes in `App.tsx`:
   ```typescript
   const MERCHANT_ROLES = ["merchant"];
   const MERCHANT_ROUTES = {
     "/merchant":         <MerchantDashboard />,
     "/merchant/orders":  <MerchantOrdersPage />,
     "/merchant/menu":    <MerchantMenuPage />,
     "/merchant/reports": <MerchantReportsPage />,
   };
   ```

That is the full surface area per persona. No other plumbing needed.

---

## Module Registry

### What each module contains

Every module is two things:
1. **Supabase backend project** — database tables + edge functions. No React. No UI. API only.
2. **Screen groups inside the gateway** — customer screens in `src/pages/<module>/` and partner screens in `src/<role>/`.

| Module | Backend env var | Customer screens | Partner screens | Partner role |
|---|---|---|---|---|
| Core (auth, KYC, orgs) | already wired | Login, Register, Profile, QR | Admin (`src/admin/`) | `super_admin`, `admin_*` |
| Tickets | `VITE_TICKETS_API` | `src/pages/tickets/` | `src/organizer/` | `event_organizer` |
| Food | `VITE_FOOD_API` | `src/pages/food/` | `src/merchant/` | `merchant` |
| Rides | `VITE_RIDES_API` | `src/pages/rides/` | `src/driver/` | `tnvs_driver` |
| Delivery | `VITE_DELIVERY_API` | `src/pages/delivery/` | `src/rider/` | `delivery_rider` |
| Rentals | `VITE_RENTALS_API` | `src/pages/rentals/` | `src/rental/` | `car_rental_provider` |
| Tours | `VITE_TOURS_API` | `src/pages/tours/` | `src/touroperator/` | `tour_operator` |

### Module build status

| Module | Backend | Customer UI | Partner UI | Live |
|---|---|---|---|---|
| Core | ✅ Built | ✅ Auth, Profile, KYC, Admin | ✅ Admin panel | ✅ |
| Tickets | ⬜ Not yet | ⬜ Not yet | 🔶 Stubs built | ⬜ |
| Food | ⬜ Not yet | ⬜ Not yet | ⬜ Not yet | ⬜ |
| Rides | ⬜ Not yet | ⬜ Not yet | ⬜ Not yet | ⬜ |
| Delivery | ⬜ Not yet | ⬜ Not yet | ⬜ Not yet | ⬜ |
| Rentals | ⬜ Not yet | ⬜ Not yet | ⬜ Not yet | ⬜ |
| Tours | ⬜ Not yet | ⬜ Not yet | ⬜ Not yet | ⬜ |

---

## Security Model

### JWT — issued once, used everywhere

```
User logs in → Core API issues JWT (HMAC-SHA256, signed with BYAHE_JWT_SECRET)
JWT stored in localStorage as "byahe_token"
Every module API call: Authorization: Bearer <JWT>
Module API verifies JWT signature using same BYAHE_JWT_SECRET
```

**The JWT never appears in a URL.** No `?token=` params. No redirect with token. Browser history stays clean. Server logs stay clean.

### BYAHE_JWT_SECRET

- Lives in Core API Supabase project as an edge function secret
- Must be copied to every module Supabase project as an edge function secret
- Never in `.env` client files (VITE_ prefix) — it would be exposed to the browser
- Rotation: if compromised, update in all module projects simultaneously

### RLS — all tables use service_role

Module databases have no Supabase Auth users. The browser never connects to module Supabase databases directly. Edge functions act as a trusted proxy. All RLS policies use `service_role USING (true)` — the edge function enforces authorization logic before writing.

### CORS

Every module edge function returns:
```
Access-Control-Allow-Origin: *
Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS
Access-Control-Allow-Headers: Content-Type, Authorization, X-Client-Info, Apikey
```

Without these headers, every cross-origin request from byahe365.com to the module API is blocked by the browser.

---

## Router Architecture

The gateway uses a custom path router (`src/lib/router.tsx`) that currently does exact string matching. Dynamic route segments (`:id`, `:slug`) require prefix matching support.

### Adding prefix matching to router.tsx

```typescript
// In the path resolution logic, before the exact-match check:
for (const route of routes) {
  if (route.path.endsWith("/*")) {
    const prefix = route.path.slice(0, -2);
    if (path.startsWith(prefix + "/") || path === prefix) {
      return route.element;
    }
  }
}
```

Register dynamic routes with `/*` suffix:
```typescript
"/tickets/event/*":      <EventDetailPage />,
"/tickets/booking/*":    <BookingDetailPage />,
"/organizer/events/*":   <OrganizerEventDetailPage />,
```

Each page reads `window.location.pathname` to extract the segment it needs:
```typescript
const slug = window.location.pathname.split("/tickets/event/")[1]?.split("/")[0];
```

### Route groups

```
Public routes:          /  /login  /register
Protected (customer):   /home  /services  /profile  /qr  /feed  /coupons
                        /tickets/*  /food/*  /rides/*  ...
Organizer routes:       /organizer  /organizer/*
Merchant routes:        /merchant  /merchant/*
Driver routes:          /driver  /driver/*
Admin routes:           /admin  /admin/*
```

---

## Bundle Size — Lazy Loading

With 100+ screens across all modules, the bundle must be lazy-loaded. Use `React.lazy` + `Suspense`:

```typescript
// App.tsx
const OrganizerDashboard = React.lazy(() => import("./organizer/OrganizerDashboard"));
const TicketsPage = React.lazy(() => import("./pages/tickets/TicketsPage"));
// ...

// Wrap AppRoutes:
<Suspense fallback={<LoadingScreen />}>
  <AppRoutes />
</Suspense>
```

This keeps the initial bundle small regardless of how many modules are added. Each module's screens are only loaded when the user navigates to them.

---

## API Client Pattern

Every module has its own API client file in `src/lib/`:

```
src/lib/api.ts           ← Core API (auth, profile, KYC, orgs)
src/lib/ticketsApi.ts    ← Tickets module
src/lib/foodApi.ts       ← Food module
src/lib/ridesApi.ts      ← Rides module
...
```

Each file follows the same pattern:
```typescript
const BASE = import.meta.env.VITE_<MODULE>_API as string;

async function req<T>(path: string, init: RequestInit = {}): Promise<T> {
  const token = localStorage.getItem("byahe_token");
  const res = await fetch(`${BASE}/${path}`, {
    ...init,
    headers: {
      "Content-Type": "application/json",
      ...(token ? { "Authorization": `Bearer ${token}` } : {}),
      ...(init.headers ?? {}),
    },
  });
  if (res.status === 401) { localStorage.removeItem("byahe_token"); window.location.href = "/login"; }
  const data = await res.json();
  if (!res.ok) throw new Error(data.error || String(res.status));
  return data as T;
}
```

If `VITE_<MODULE>_API` is not set (module not yet deployed), screens show a graceful warning banner and do not crash.

---

## Shared Components

Cross-module UI elements should live in `src/components/`:

```
src/components/AppShell.tsx     ← already built, persona-aware
src/components/StatusBadge.tsx  ← reusable status chip (draft/confirmed/used/etc.)
src/components/EmptyState.tsx   ← reusable empty state with icon + CTA
src/components/SkeletonCard.tsx ← reusable loading skeleton
src/components/QRDisplay.tsx    ← renders QR code (used in My Tickets, Booking Confirm)
```

Extract these as needed when a pattern appears in 2+ modules.

---

## Build Order

Build in this sequence. Each phase is independently shippable.

### Phase 1 — Core (done)
- Auth, KYC, partner applications, admin panel
- Persona switcher, AppShell, route guards
- ✅ Complete

### Phase 2 — Tickets (next)
- Tickets Supabase backend (database + 11 edge functions)
- Gateway: customer ticket screens (browse → buy → QR)
- Gateway: organizer screens wired to real API
- See `plan_tickets.md` for detailed steps

### Phase 3 — Customer nav alignment
- Update customer bottom nav from legacy items to:
  `Home · Services · Bookings · Notifications · Profile`
- Wire Bookings tab → `/tickets/my` (and later `/food/orders`, etc.)
- Add Notifications center

### Phase 4 — Food
- Food Supabase backend
- Customer: restaurant browse → cart → order → tracking
- Merchant: menu management, order inbox, status updates

### Phase 5 — Rides
- Rides Supabase backend + real-time (Supabase Realtime)
- Customer: request ride → live map → payment
- Driver: accept trip → navigation → earnings

### Phase 6 — Rentals, Tours, Delivery
- Follow the same pattern as Tickets and Food

### Phase 7 — Shared features
- Unified wallet / payment gateway
- Notification center (Supabase Realtime + push notifications)
- Rating and review system (shared across all modules)

---

## File Structure Reference

```
src/
├── admin/              ← Admin panel screens (super_admin, admin_manager)
├── components/
│   └── AppShell.tsx    ← Persona-aware nav shell
├── lib/
│   ├── api.ts          ← Core API client
│   ├── auth.ts         ← JWT helpers
│   ├── AuthContext.tsx ← Global auth state + persona state
│   ├── router.tsx      ← Custom router
│   └── ticketsApi.ts   ← Tickets API client (to be created)
├── organizer/          ← Event organizer screens
├── merchant/           ← Merchant screens (future)
├── driver/             ← TNVS driver screens (future)
├── rider/              ← Delivery rider screens (future)
├── touroperator/       ← Tour operator screens (future)
├── pages/
│   ├── HomePage.tsx
│   ├── ProfilePage.tsx
│   ├── ServicesPage.tsx
│   ├── tickets/        ← Customer ticket screens (to be created)
│   ├── food/           ← Customer food screens (future)
│   ├── rides/          ← Customer ride screens (future)
│   └── ...
└── App.tsx             ← Route registry + persona route guards
```

---

## Environment Variables Reference

```
# Core (already set)
VITE_SUPABASE_URL
VITE_SUPABASE_ANON_KEY

# Module APIs (add as each module backend is deployed)
VITE_TICKETS_API=https://<ref>.supabase.co/functions/v1
VITE_FOOD_API=https://<ref>.supabase.co/functions/v1
VITE_RIDES_API=https://<ref>.supabase.co/functions/v1
VITE_RENTALS_API=https://<ref>.supabase.co/functions/v1
VITE_TOURS_API=https://<ref>.supabase.co/functions/v1
VITE_DELIVERY_API=https://<ref>.supabase.co/functions/v1
```

Module API env vars are optional at build time. Screens degrade gracefully when the var is absent.
