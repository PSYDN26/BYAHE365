# Byahe365 Tickets — Build Plan

The gateway app (byahe365.com) owns all UI. The Tickets Supabase project is a pure backend: database tables + edge functions. No React app lives there. Organizers manage events from inside the gateway under the `event_organizer` persona. Customers browse and buy tickets from inside the gateway under the `customer` persona.

---

## SECTION 1 — Gateway App Changes (byahe365.com)

### What's already built

| File | What it does |
|---|---|
| `AppShell.tsx` | Persona-aware nav. Switching to `event_organizer` swaps the bottom nav to Dashboard / Events / Scanner / Bookings / Profile. A mode badge appears in the header. |
| `ProfilePage.tsx` | Persona switcher chips. Tapping a chip calls `switchPersona(role)` which sets the active persona AND navigates to that persona's home route. Extensible via `PERSONA_HOME` map. |
| `App.tsx` | `OrganizerRoute` guard + `ORGANIZER_ROUTES` map. Routes `/organizer`, `/organizer/events`, `/organizer/scanner`, `/organizer/bookings` are registered and role-protected. |
| `src/organizer/OrganizerDashboard.tsx` | Stats cards + recent events list + quick-action buttons. |
| `src/organizer/OrganizerEventsPage.tsx` | Events list with filter pills, publish/unpublish toggle, action buttons. |
| `src/organizer/OrganizerScannerPage.tsx` | Camera QR scan (BarcodeDetector API) + manual entry fallback + result overlay. |
| `src/organizer/OrganizerBookingsPage.tsx` | All bookings with search + status filter. |

**Target nav per persona** (from architecture spec — current customer nav uses legacy items; align when ready):

| Persona | Nav items |
|---|---|
| `customer` | Home · Services · Bookings · Notifications · Profile |
| `event_organizer` | Dashboard · Events · Bookings · Reports · Profile |
| `merchant` | Dashboard · Orders · Menu · Reports · Profile |
| `delivery_rider` / `tnvs_driver` | Dashboard · Trips · Earnings · Profile |
| `tour_operator` | Dashboard · Tours · Bookings · Reports · Profile |

To update the customer nav, change `CUSTOMER_NAV` in `AppShell.tsx`. To add a new persona nav, add an entry to `PERSONA_NAV` in `AppShell.tsx` and register its home route in `ProfilePage.tsx → PERSONA_HOME`.

---

### 1.1 Add env variable (after Tickets Supabase project is deployed)

```
VITE_TICKETS_API=https://<tickets-project-ref>.supabase.co/functions/v1
```

All organizer and customer ticket screens read from this var. Until it's set, screens show a yellow warning banner and do not crash.

---

### 1.2 Create `src/lib/ticketsApi.ts`

Central API client. Reuses `getToken()` from `src/lib/auth.ts` — the same JWT works on all module APIs.

```typescript
import { getToken, clearToken } from "./auth";

const BASE = import.meta.env.VITE_TICKETS_API as string;

async function req<T>(path: string, init: RequestInit = {}): Promise<T> {
  const token = getToken();
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    ...(init.headers as Record<string, string>),
  };
  if (token) headers["Authorization"] = `Bearer ${token}`;
  const res = await fetch(`${BASE}/${path}`, { ...init, headers });
  if (res.status === 401) { clearToken(); window.location.href = "/login"; throw new Error("Unauthorized"); }
  const data = await res.json();
  if (!res.ok) throw new Error(data.error || `${res.status}`);
  return data as T;
}

export interface TicketEvent {
  id: string; slug: string; title: string; description: string;
  date: string; end_date: string | null; venue: string;
  municipality: string; category: string; cover_url: string | null;
  status: "draft" | "published" | "cancelled"; ticket_types?: TicketType[];
}
export interface TicketType {
  id: string; event_id: string; name: string; description: string;
  price: number; capacity: number; sold_count: number;
}
export interface Booking {
  id: string; customer_byahe_id: string; event_id: string; ticket_type_id: string;
  quantity: number; total: number; status: "confirmed" | "cancelled" | "used";
  qr_code: string; created_at: string; event?: TicketEvent; ticket_type?: TicketType;
}

// Customer API
export const getEvents = (p?: { q?: string; municipality?: string; category?: string; page?: number }) => {
  const qs = new URLSearchParams();
  if (p?.q) qs.set("q", p.q);
  if (p?.municipality) qs.set("municipality", p.municipality);
  if (p?.category) qs.set("category", p.category);
  if (p?.page) qs.set("page", String(p.page));
  return req<{ events: TicketEvent[]; total: number }>(`events-list${qs.toString() ? "?" + qs : ""}`);
};
export const getEvent = (slug: string) =>
  req<{ event: TicketEvent }>(`event-detail?slug=${encodeURIComponent(slug)}`);
export const bookTicket = (p: { event_id: string; ticket_type_id: string; quantity: number }) =>
  req<{ booking: Booking }>("ticket-book", { method: "POST", body: JSON.stringify(p) });
export const getMyTickets = () => req<{ bookings: Booking[] }>("ticket-list");
export const getTicketDetail = (id: string) =>
  req<{ booking: Booking }>(`ticket-detail?id=${encodeURIComponent(id)}`);

// Organizer API
export const getOrganizerEvents = () =>
  req<{ events: TicketEvent[]; total_revenue: number }>("organizer-events");
export const saveEvent = (p: Partial<TicketEvent> & { id?: string }) =>
  req<{ event: TicketEvent }>("organizer-event-save", { method: "POST", body: JSON.stringify(p) });
export const setEventStatus = (event_id: string, action: "publish" | "unpublish" | "cancel") =>
  req<{ event: TicketEvent }>("organizer-event-pub", { method: "POST", body: JSON.stringify({ event_id, action }) });
export const saveTicketType = (p: Partial<TicketType> & { event_id: string }) =>
  req<{ ticket_type: TicketType }>("ticket-type-save", { method: "POST", body: JSON.stringify(p) });
export const validateTicket = (qr_code: string) =>
  req<{ valid: boolean; reason?: string; customer_byahe_id?: string; quantity?: number; event_title?: string; ticket_type_name?: string }>(
    "ticket-validate", { method: "POST", body: JSON.stringify({ qr_code }) }
  );
```

---

### 1.3 Wire the existing organizer screens to `ticketsApi.ts`

The 4 organizer files currently contain inline fetch calls. Replace with ticketsApi calls once the file exists:

| File | Replace with |
|---|---|
| `OrganizerDashboard.tsx` | `getOrganizerEvents()` |
| `OrganizerEventsPage.tsx` | `getOrganizerEvents()`, `setEventStatus()` |
| `OrganizerScannerPage.tsx` | `validateTicket()` |
| `OrganizerBookingsPage.tsx` | `getOrganizerEvents()` + per-event bookings endpoint |

---

### 1.4 Add remaining organizer screens

| File | Route | Purpose |
|---|---|---|
| `OrganizerEventEditorPage.tsx` | `/organizer/events/new`, `/organizer/events/:id/edit` | Create/edit form: title, description, date, venue, municipality, category, cover URL. Save as draft or publish. Calls `saveEvent()` then optionally `setEventStatus()`. |
| `OrganizerTicketTypesPage.tsx` | `/organizer/events/:id/tickets` | List + inline-add ticket tiers. Each row: name, price, capacity, sold, available. Delete only if sold_count = 0. Calls `saveTicketType()`. |
| `OrganizerEventBookingsPage.tsx` | `/organizer/events/:id/bookings` | Bookings for a single event. Same table UI as OrganizerBookingsPage but scoped to one event. |

Register these in `App.tsx → ORGANIZER_ROUTES`. Add prefix matching to `router.tsx` for the `:id` segments.

---

### 1.5 Add customer-facing ticket screens

These live under the `customer` persona in `src/pages/`:

| File | Route | Purpose |
|---|---|---|
| `TicketsPage.tsx` | `/tickets` | Published event grid: search, category + municipality filters. Entry point from Services page. |
| `EventDetailPage.tsx` | `/tickets/event/*` | Cover, event info, ticket type cards with quantity selector + Buy CTA. |
| `CheckoutPage.tsx` | `/tickets/checkout` | Order summary + Confirm button → calls `bookTicket()`. |
| `BookingConfirmPage.tsx` | `/tickets/booking/*/confirm` | Success screen, QR preview, "View Ticket" link. |
| `MyTicketsPage.tsx` | `/tickets/my` | Customer's bookings grouped upcoming / past. Entry point from Bookings nav tab. |
| `QRViewerPage.tsx` | `/tickets/booking/*/qr` | Full-screen QR for a single booking. |

Register in `App.tsx → PROTECTED_ROUTES`. Add prefix matching to `router.tsx` for dynamic segments.

---

### 1.6 Wire ServicesPage → /tickets

The Tickets card in `ServicesPage.tsx` has no onClick. Set it to `navigate("/tickets")` and mark the Tickets service as live.

---

---

## SECTION 2A — Tickets Supabase Backend

> **STATUS: COMPLETE** — Database and all 11 edge functions are deployed.

### What's done

**Database (1 migration, 4 tables)**

| Table | Purpose |
|---|---|
| `users` | Gateway user mirror, keyed by `external_id` (BYAHE-XXXXXX) |
| `events` | Full event lifecycle (draft/published/cancelled) with indexes on status, organizer, date, municipality |
| `ticket_types` | Per-event tiers with capacity + sold_count tracking |
| `bookings` | Customer purchases with QR codes and status (confirmed/cancelled/used) |

All tables have RLS enabled with a single `service_role`-only policy — no direct browser access.

**Edge Functions (11 deployed)**

| Function | Method | Purpose |
|---|---|---|
| `user-sync` | POST | Upsert gateway user into local mirror |
| `events-list` | GET | Published events with search/filter/pagination |
| `event-detail` | GET ?slug= | Single event + ticket types (draft visible to owner) |
| `ticket-book` | POST | Book tickets with capacity lock |
| `ticket-list` | GET | Caller's booking history with nested event/type |
| `ticket-detail` | GET ?id= | Single booking, ownership-verified |
| `organizer-events` | GET | Organizer's events with sold_count + total_revenue |
| `organizer-event-save` | POST | Create or update an event (auto-generates slug) |
| `organizer-event-pub` | POST | publish / unpublish / cancel an event |
| `ticket-type-save` | POST | Create or update a ticket tier |
| `ticket-validate` | POST | Scan QR, mark booking used, return ticket info |

All functions verify the Bearer JWT (HMAC-SHA256) before any DB access. Organizer endpoints additionally gate on the `event_organizer` role in the JWT payload.

---

### One remaining step — wire BYAHE_JWT_SECRET

The Tickets project needs to verify the same JWT that the Core API signs. Here is how the signing key works:

**In `auth-login` (Core API edge function, line 98):**
```typescript
const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
```

`BYAHE_JWT_SECRET` is **not currently set** in the Core API secrets. The fallback is `SUPABASE_SERVICE_ROLE_KEY`. So JWTs are currently signed with the Core API's service role key.

**Two options:**

**Option A — Recommended (set a dedicated secret)**

1. Go to the Core API Supabase project → Dashboard → Edge Functions → Secrets
2. Add a new secret: `BYAHE_JWT_SECRET` = any strong random string (e.g. generate with `openssl rand -base64 48`)
3. Go to the Tickets Supabase project → Edge Functions → Secrets
4. Add the same secret: `BYAHE_JWT_SECRET` = same value

New logins will use this dedicated key. Old tokens (signed with the service role key) will stop working — users need to log in again. Acceptable at MVP stage.

**Option B — Quick MVP (reuse the service role key)**

1. Go to Core API Supabase project → Dashboard → Settings → API → copy the **service_role** (secret) key
2. Go to the Tickets Supabase project → Edge Functions → Secrets
3. Add: `BYAHE_JWT_SECRET` = the service role key value you copied

This works immediately with zero disruption to existing sessions. The downside is that the JWT signing key is the same as the DB master key — acceptable for MVP, replace with Option A before going to production.

**After either option:** The Tickets edge functions will be able to verify gateway JWTs and the full end-to-end flow works.

---

---

## SECTION 2B — Tickets Backend Build Plan

> **STATUS: COMPLETE** — All phases done. Only the BYAHE_JWT_SECRET wiring remains (see Section 2A above).

~~### Phase 1 — Database~~ ✅ Done

~~### Phase 2 — Edge Functions (customer-facing)~~ ✅ Done

~~### Phase 3 — Edge Functions (organizer)~~ ✅ Done

### Phase 4 — End-to-End Verification

Once `BYAHE_JWT_SECRET` is wired (Section 2A) and `VITE_TICKETS_API` is added to the gateway `.env`, test this full path:

```
1.  Login at byahe365.com
2.  Switch to Event Organizer persona (Profile page)
3.  Navigate to /organizer/events → Create New Event
4.  Add ticket types → Publish the event
5.  Switch back to Customer persona
6.  Navigate to /tickets → find the event
7.  Buy a ticket
8.  Go to My Tickets (or /tickets/my)
9.  Open QR viewer for the booking
10. Switch to Event Organizer persona → /organizer/scanner
11. Scan the QR code
12. Confirm result: valid + customer BYAHE-ID + ticket type + quantity
```

---

---

## SECTION 3 — How Gateway and Tickets Backend Connect

### 3.1 The one shared secret

`BYAHE_JWT_SECRET` must be identical in both projects. The Core API (gateway Supabase project) uses it to **sign** JWTs at login. The Tickets backend uses it to **verify** JWTs on every request. It never issues its own tokens.

- **Gateway project:** Supabase Dashboard → Edge Function Secrets → `BYAHE_JWT_SECRET`
- **Tickets project:** Supabase Dashboard → Edge Function Secrets → `BYAHE_JWT_SECRET` (same value)

### 3.2 How the gateway calls the Tickets API

The gateway app holds the user's JWT in `localStorage` as `byahe_token`. Every call to the Tickets API includes it as a Bearer token in the Authorization header:

```typescript
headers: { "Authorization": `Bearer ${getToken()}` }
```

**The JWT never appears in a URL.** It is never passed as a query param. It is never stored anywhere except `localStorage` on the user's device. This is exactly how Grab Merchant, GCash Business, and every production super-app handles API auth.

### 3.3 CORS — required on every Tickets edge function

The gateway runs on `https://byahe365.com`. The Tickets API runs on `https://<ref>.supabase.co`. Every cross-origin request is blocked by the browser unless the API returns these headers:

```
Access-Control-Allow-Origin: *
Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS
Access-Control-Allow-Headers: Content-Type, Authorization, X-Client-Info, Apikey
```

Every function must also handle the OPTIONS preflight:
```typescript
if (req.method === "OPTIONS") {
  return new Response(null, { status: 200, headers: corsHeaders });
}
```

### 3.4 Gateway env config

```
VITE_TICKETS_API=https://<tickets-project-ref>.supabase.co/functions/v1
```

The gateway does not use the Tickets project's anon key. It only uses the user's Bearer JWT. The Tickets edge functions use the service_role key internally — it never reaches the browser.

### 3.5 No token in URL — ever

There is no `?token=` in any URL. There is no redirect to an external portal. The user logs in once at byahe365.com and that JWT is reused for all module API calls via the Authorization header. This is the production-correct pattern.

### 3.6 Adding future module backends (the pattern)

Every new module (Food, Rides, Rentals, Tours) follows the same pattern:

```
1. Create a new Supabase project (new Bolt project — backend only, no UI)
2. Build its database schema + edge functions
3. Set BYAHE_JWT_SECRET to the same value as Core API
4. Add VITE_<MODULE>_API=<url>/functions/v1 to gateway .env
5. Build customer screens in src/pages/<module>/ in the gateway
6. Build partner screens in src/<role>/ in the gateway
7. Register persona nav in AppShell.tsx → PERSONA_NAV
8. Register routes in App.tsx
```

The persona switcher, nav system, and route guards are already wired. Only the API client, screens, and PERSONA_NAV/PERSONA_HOME entries need to be added per module.

### 3.7 Checklist before going live

```
Tickets Supabase backend
[x] Database migrations applied (4 tables, RLS enabled)
[x] All 11 edge functions deployed
[x] CORS headers on every function, OPTIONS preflight handled
[ ] BYAHE_JWT_SECRET set in Tickets project edge function secrets
    → value = Core API SUPABASE_SERVICE_ROLE_KEY (Option B, quick)
    → OR set a new random secret in BOTH projects (Option A, recommended)

Gateway app
[ ] VITE_TICKETS_API=https://<ref>.supabase.co/functions/v1 in .env
[ ] src/lib/ticketsApi.ts created
[ ] router.tsx prefix matching added for dynamic routes
[ ] Organizer screens wired to ticketsApi.ts (4 existing + 3 new)
[ ] Customer ticket screens built in src/pages/ (6 screens)
[ ] ServicesPage Tickets card → navigate("/tickets")

End-to-end test
[ ] Login → switch to Organizer → create event → publish
[ ] Switch to Customer → /tickets → event visible → buy ticket
[ ] My Tickets → QR viewer shows QR
[ ] Switch to Organizer → Scanner → scan QR → valid result
[ ] Second scan of same QR → already_used result
```
