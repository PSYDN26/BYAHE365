# Byahe365 Food — Build Plan

The gateway app (byahe365.com) owns all UI. The Food Supabase project is a pure backend: database tables + edge functions. Merchants manage their restaurant and menu from inside the gateway under the `merchant` persona. Customers browse restaurants, fill a cart, and track their order from inside the gateway under the `customer` persona.

---

## SECTION 1 — Gateway App Changes (byahe365.com)

### What's already wired (reuse from Tickets)

| File | What applies |
|---|---|
| `AppShell.tsx` | `PERSONA_NAV` map, `PERSONA_BADGE` (merchant badge already defined), persona switching logic |
| `ProfilePage.tsx` | Persona switcher UI. Only needs `PERSONA_HOME` entry for `merchant`. |
| `App.tsx` | `OrganizerRoute` guard pattern. A `MerchantRoute` guard follows the exact same shape. |
| `src/lib/auth.ts` | `getToken()` / `clearToken()` — reused unchanged by `foodApi.ts` |
| `router.tsx` | Prefix matching (`/*`) already built — dynamic segments just work |
| `ServicesPage.tsx` | Food Delivery card already has `status: "live"` — just add `route: "/food"` |

---

### 1.1 Add env variable (after Food Supabase project is deployed)

```
VITE_FOOD_API=https://<food-project-ref>.supabase.co/functions/v1
```

All merchant and customer food screens read from this var. Until it's set, screens show a yellow warning banner and do not crash.

---

### 1.2 Create `src/lib/foodApi.ts`

Same pattern as `ticketsApi.ts`. Paste the `req()` helper, swap the base URL constant.

```typescript
import { getToken, clearToken } from "./auth";

const BASE = import.meta.env.VITE_FOOD_API as string;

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

export interface Restaurant {
  id: string;
  slug: string;
  name: string;
  description: string;
  category: string;            // fastfood | cafe | casual | bbq | seafood | pizza | other
  cuisine_tags: string[];
  cover_url: string | null;
  logo_url: string | null;
  municipality: string;
  address: string;
  operating_hours: Record<string, { open: string; close: string } | null>;  // mon–sun, null = closed
  status: "active" | "inactive" | "suspended";
  is_open?: boolean;           // computed by edge function based on current time
  menu?: MenuCategory[];
}

export interface MenuCategory {
  id: string;
  restaurant_id: string;
  name: string;
  sort_order: number;
  items?: MenuItem[];
}

export interface MenuItem {
  id: string;
  restaurant_id: string;
  category_id: string;
  name: string;
  description: string;
  price: number;
  image_url: string | null;
  is_available: boolean;
  sort_order: number;
}

export interface CartItem {
  menu_item_id: string;
  item_name: string;
  unit_price: number;
  quantity: number;
}

export interface Order {
  id: string;
  customer_byahe_id: string;
  restaurant_id: string;
  status: "pending" | "accepted" | "preparing" | "ready" | "picked_up" | "delivered" | "cancelled";
  items: CartItem[];
  subtotal: number;
  delivery_fee: number;
  total: number;
  delivery_address: { street: string; municipality: string; notes?: string };
  special_instructions: string | null;
  created_at: string;
  accepted_at: string | null;
  ready_at: string | null;
  delivered_at: string | null;
  restaurant?: Pick<Restaurant, "id" | "name" | "cover_url" | "municipality">;
}

// ── Customer API ──────────────────────────────────────────────────────────────

export const getRestaurants = (p?: { q?: string; category?: string; municipality?: string; page?: number }) => {
  const qs = new URLSearchParams();
  if (p?.q) qs.set("q", p.q);
  if (p?.category) qs.set("category", p.category);
  if (p?.municipality) qs.set("municipality", p.municipality);
  if (p?.page) qs.set("page", String(p.page));
  return req<{ restaurants: Restaurant[]; total: number }>(`restaurant-list${qs.toString() ? "?" + qs : ""}`);
};

export const getRestaurant = (slug: string) =>
  req<{ restaurant: Restaurant }>(`restaurant-detail?slug=${encodeURIComponent(slug)}`);

export const createOrder = (p: {
  restaurant_id: string;
  items: CartItem[];
  delivery_address: Order["delivery_address"];
  special_instructions?: string;
}) => req<{ order: Order }>("order-create", { method: "POST", body: JSON.stringify(p) });

export const getMyOrders = () =>
  req<{ orders: Order[] }>("order-list");

export const getOrderDetail = (id: string) =>
  req<{ order: Order }>(`order-detail?id=${encodeURIComponent(id)}`);

export const cancelOrder = (order_id: string) =>
  req<{ order: Order }>("order-cancel", { method: "POST", body: JSON.stringify({ order_id }) });

// ── Merchant API ──────────────────────────────────────────────────────────────

export const getMerchantRestaurant = () =>
  req<{ restaurant: Restaurant | null }>("merchant-restaurant");

export const saveMerchantRestaurant = (p: Partial<Restaurant>) =>
  req<{ restaurant: Restaurant }>("merchant-setup", { method: "POST", body: JSON.stringify(p) });

export const getMerchantOrders = () =>
  req<{ orders: Order[] }>("merchant-orders");

export const setOrderStatus = (order_id: string, status: Order["status"]) =>
  req<{ order: Order }>("merchant-order-status", { method: "POST", body: JSON.stringify({ order_id, status }) });

export const saveMenuCategory = (p: Partial<MenuCategory> & { restaurant_id: string }) =>
  req<{ category: MenuCategory }>("menu-category-save", { method: "POST", body: JSON.stringify(p) });

export const saveMenuItem = (p: Partial<MenuItem> & { restaurant_id: string; category_id: string }) =>
  req<{ item: MenuItem }>("menu-item-save", { method: "POST", body: JSON.stringify(p) });

export const toggleMenuItem = (menu_item_id: string, is_available: boolean) =>
  req<{ item: MenuItem }>("menu-item-toggle", { method: "POST", body: JSON.stringify({ menu_item_id, is_available }) });
```

---

### 1.3 Wire ServicesPage → /food

In `ServicesPage.tsx`, change the Food Delivery entry:
```typescript
{ icon: "fa-utensils", label: "Food Delivery", ..., status: "live", route: "/food" },
```

---

### 1.4 Add Merchant persona to AppShell + ProfilePage

**AppShell.tsx** — add to `PERSONA_NAV`:
```typescript
const MERCHANT_NAV: NavItem[] = [
  { icon: "fa-gauge-high",   label: "Dashboard", path: "/merchant" },
  { icon: "fa-bag-shopping", label: "Orders",    path: "/merchant/orders", center: true },
  { icon: "fa-utensils",     label: "Menu",      path: "/merchant/menu" },
  { icon: "fa-store",        label: "Restaurant",path: "/merchant/restaurant" },
  { icon: "fa-user",         label: "Profile",   path: "/profile" },
];
// In PERSONA_NAV:
merchant: MERCHANT_NAV,
```

**ProfilePage.tsx** — add to `PERSONA_HOME`:
```typescript
merchant: "/merchant",
```

---

### 1.5 Add Merchant route guard and routes in App.tsx

```typescript
const MERCHANT_ROLES = ["merchant"];

// Guard component (same pattern as OrganizerRoute)
function MerchantRoute({ children }: { children: ReactNode }) {
  const { user, isLoading } = useAuth();
  if (isLoading) return <LoadingScreen />;
  const roles: string[] = (user as any)?.roles ?? [];
  if (!user || !MERCHANT_ROLES.some((r) => roles.includes(r))) return <Navigate to="/home" />;
  return <>{children}</>;
}

const MERCHANT_ROUTES: Record<string, React.ReactNode> = {
  "/merchant":                 <MerchantDashboard />,
  "/merchant/orders":          <MerchantOrdersPage />,
  "/merchant/orders/*":        <MerchantOrderDetailPage />,
  "/merchant/menu":            <MerchantMenuPage />,
  "/merchant/restaurant":      <MerchantRestaurantPage />,
};
```

---

### 1.6 Customer-facing food screens (`src/pages/food/`)

| File | Route | Purpose |
|---|---|---|
| `FoodPage.tsx` | `/food` | Restaurant grid with search bar, category chips (All · Fastfood · Cafe · Casual · BBQ · Seafood), municipality filter, open-now toggle. Entry from Services. |
| `RestaurantPage.tsx` | `/food/restaurant/*` | Restaurant header (cover, logo, name, category, is_open badge). Menu categories as horizontal tabs. Items listed per category with +/− quantity selectors. Sticky cart bar at bottom when cart is non-empty. |
| `CartPage.tsx` | `/food/cart` | Cart review: restaurant name, items with editable quantities, delivery address form (street, municipality, notes), special instructions textarea, itemized total (subtotal + delivery fee). "Place Order" CTA calls `createOrder()`. |
| `OrderConfirmPage.tsx` | `/food/order/*/confirm` | Success screen: order ID, restaurant name, estimated time copy ("We'll notify you when your order is accepted"), "Track Order" button. |
| `OrderTrackingPage.tsx` | `/food/order/*` | Order status timeline (Pending → Accepted → Preparing → Ready → On the Way → Delivered). Each step shows timestamp when reached. Polls `getOrderDetail()` every 15s. "Cancel" button visible only while status = pending. |
| `MyOrdersPage.tsx` | `/food/orders` | Customer's order history. Active orders (pending→on-the-way) at top with live status badge. Past orders below, tappable to re-view. |

---

### 1.7 Cart state

The cart lives in `localStorage` (key: `byahe_cart`), managed via a custom hook `useCart()` in `src/lib/cart.ts`. No backend cart. The full cart is sent as a snapshot to `order-create`.

```typescript
// src/lib/cart.ts
export interface CartState {
  restaurant_id: string;
  restaurant_slug: string;
  restaurant_name: string;
  items: CartItem[];
}

export function getCart(): CartState | null { ... }
export function setCart(c: CartState): void { ... }
export function clearCart(): void { ... }
export function addItem(restaurantCtx: Pick<Restaurant, "id"|"slug"|"name">, item: MenuItem, qty: number): void { ... }
// addItem clears the cart first if restaurant_id changes (can't mix restaurants)
```

---

### 1.8 Merchant screens (`src/merchant/`)

| File | Route | Purpose |
|---|---|---|
| `MerchantDashboard.tsx` | `/merchant` | Today's order count, today's revenue, active order count (with live badge). Quick links to Orders, Menu, Restaurant. |
| `MerchantOrdersPage.tsx` | `/merchant/orders` | Live order inbox. Three column groups: **New** (pending), **In Progress** (accepted + preparing + ready), **Done** (delivered + cancelled, last 20). Each card: customer BYAHE-ID, item count, total, time since placed. Tap → detail. Polls every 10s. |
| `MerchantOrderDetailPage.tsx` | `/merchant/orders/*` | Full order: item list with quantities + prices, delivery address, special instructions, current status, status advance button. Valid transitions: pending→accepted, accepted→preparing, preparing→ready, ready→delivered. Can also cancel from pending or accepted. |
| `MerchantMenuPage.tsx` | `/merchant/menu` | Category tabs at top. Items listed per category: name, price, available toggle (instant `toggleMenuItem()` call), edit icon. FAB to add item (opens inline modal). Add/rename category button. |
| `MerchantRestaurantPage.tsx` | `/merchant/restaurant` | Edit form: name, description, category (select), cuisine tags, cover image URL, logo URL, address, municipality, operating hours (per-day open/close time, or "Closed" toggle). Calls `saveMerchantRestaurant()`. |

---

---

## SECTION 2A — Food Supabase Backend (New Project)

> This is a **new Bolt project** — backend only. No React app. API only.
> Follow the same creation pattern as the Tickets backend.

---

### Database — 6 tables

**`users`** — gateway mirror, keyed by `external_id`
```sql
CREATE TABLE users (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  external_id text UNIQUE NOT NULL,   -- BYAHE-XXXXXX
  display_name text,
  email       text,
  created_at  timestamptz DEFAULT now()
);
```

**`restaurants`**
```sql
CREATE TABLE restaurants (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_byahe_id   text NOT NULL,
  slug             text UNIQUE NOT NULL,
  name             text NOT NULL,
  description      text,
  category         text NOT NULL DEFAULT 'other',
  cuisine_tags     text[] DEFAULT '{}',
  cover_url        text,
  logo_url         text,
  municipality     text NOT NULL,
  address          text NOT NULL,
  operating_hours  jsonb NOT NULL DEFAULT '{}',
  status           text NOT NULL DEFAULT 'inactive' CHECK (status IN ('active','inactive','suspended')),
  created_at       timestamptz DEFAULT now()
);
CREATE INDEX ON restaurants (owner_byahe_id);
CREATE INDEX ON restaurants (status);
CREATE INDEX ON restaurants (municipality);
```

**`menu_categories`**
```sql
CREATE TABLE menu_categories (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  name          text NOT NULL,
  sort_order    int NOT NULL DEFAULT 0
);
CREATE INDEX ON menu_categories (restaurant_id);
```

**`menu_items`**
```sql
CREATE TABLE menu_items (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  category_id   uuid REFERENCES menu_categories(id) ON DELETE SET NULL,
  name          text NOT NULL,
  description   text,
  price         numeric(10,2) NOT NULL,
  image_url     text,
  is_available  boolean NOT NULL DEFAULT true,
  sort_order    int NOT NULL DEFAULT 0
);
CREATE INDEX ON menu_items (restaurant_id);
CREATE INDEX ON menu_items (category_id);
```

**`orders`**
```sql
CREATE TABLE orders (
  id                   uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_byahe_id    text NOT NULL,
  restaurant_id        uuid NOT NULL REFERENCES restaurants(id),
  status               text NOT NULL DEFAULT 'pending'
                         CHECK (status IN ('pending','accepted','preparing','ready','picked_up','delivered','cancelled')),
  items                jsonb NOT NULL,   -- snapshot: [{menu_item_id, item_name, unit_price, quantity}]
  subtotal             numeric(10,2) NOT NULL,
  delivery_fee         numeric(10,2) NOT NULL DEFAULT 49,
  total                numeric(10,2) NOT NULL,
  delivery_address     jsonb NOT NULL,  -- {street, municipality, notes}
  special_instructions text,
  created_at           timestamptz DEFAULT now(),
  accepted_at          timestamptz,
  ready_at             timestamptz,
  delivered_at         timestamptz
);
CREATE INDEX ON orders (customer_byahe_id);
CREATE INDEX ON orders (restaurant_id, status);
CREATE INDEX ON orders (created_at DESC);
```

**`order_items`** — normalized line items (for analytics; orders.items is the canonical snapshot)
```sql
CREATE TABLE order_items (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id     uuid NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  menu_item_id uuid REFERENCES menu_items(id) ON DELETE SET NULL,
  item_name    text NOT NULL,
  unit_price   numeric(10,2) NOT NULL,
  quantity     int NOT NULL,
  subtotal     numeric(10,2) NOT NULL
);
CREATE INDEX ON order_items (order_id);
```

All tables: `ALTER TABLE <name> ENABLE ROW LEVEL SECURITY;`
One policy per table: `service_role USING (true)` — all authorization logic lives in edge functions.

---

### Edge Functions — 13 functions

| Function | Method | Auth | Purpose |
|---|---|---|---|
| `user-sync` | POST | Bearer JWT | Upsert gateway user into local mirror |
| `restaurant-list` | GET | Bearer JWT | Active restaurants with search/filter/pagination. Computes `is_open` from operating_hours + current PH time. |
| `restaurant-detail` | GET ?slug= | Bearer JWT | Restaurant + full menu (categories + available items). Inactive restaurants visible to their owner only. |
| `order-create` | POST | Bearer JWT | Validate items exist + available. Lock in prices from DB. Insert order + order_items atomically. Return order. |
| `order-list` | GET | Bearer JWT | Caller's orders with nested restaurant snapshot + status. Active orders first, then past by date desc. |
| `order-detail` | GET ?id= | Bearer JWT | Single order, ownership-verified. Full detail. |
| `order-cancel` | POST | Bearer JWT | Cancel only if status = pending. |
| `merchant-setup` | POST | Bearer JWT + `merchant` role | Create or update the caller's restaurant. One restaurant per merchant. Auto-generates slug from name. |
| `merchant-restaurant` | GET | Bearer JWT + `merchant` role | Caller's restaurant with full menu (including unavailable items). Returns `{ restaurant: null }` if not yet set up. |
| `merchant-orders` | GET | Bearer JWT + `merchant` role | All orders for the merchant's restaurant. Query param `?status=active` returns pending+accepted+preparing+ready. |
| `merchant-order-status` | POST | Bearer JWT + `merchant` role | Advance order status. Validates allowed transition. Sets timestamp fields (accepted_at, ready_at, delivered_at). |
| `menu-category-save` | POST | Bearer JWT + `merchant` role | Upsert a menu category. Verifies category belongs to caller's restaurant. |
| `menu-item-save` | POST | Bearer JWT + `merchant` role | Upsert a menu item. Verifies item belongs to caller's restaurant. |
| `menu-item-toggle` | POST | Bearer JWT + `merchant` role | Toggle is_available on a single item. Fast path — just flips the boolean. |

All functions:
- Verify Bearer JWT (HMAC-SHA256, same `BYAHE_JWT_SECRET` as Core)
- Handle OPTIONS preflight and return mandatory CORS headers
- Use service_role key for all DB access

---

### Status transition rules (`merchant-order-status`)

```
pending   → accepted  | cancelled
accepted  → preparing | cancelled
preparing → ready
ready     → picked_up | delivered   (delivered = direct if restaurant delivers own orders)
picked_up → delivered
delivered → (terminal)
cancelled → (terminal)
```

Merchant may cancel from pending or accepted. Customer may cancel only from pending (via `order-cancel`).

---

---

## SECTION 2B — Food Backend Build Steps

### Phase 1 — Database
1. Create new Supabase project in Bolt (name: `byahe-food`)
2. Apply single migration: all 6 tables + indexes + RLS enable

### Phase 2 — Core edge functions
Deploy in order:
1. `user-sync`
2. `restaurant-list`
3. `restaurant-detail`
4. `order-create`
5. `order-list`
6. `order-detail`
7. `order-cancel`

### Phase 3 — Merchant edge functions
8. `merchant-setup`
9. `merchant-restaurant`
10. `merchant-orders`
11. `merchant-order-status`
12. `menu-category-save`
13. `menu-item-save`
14. `menu-item-toggle`

### Phase 4 — End-to-End Verification

```
1.  Login at byahe365.com
2.  Switch to Merchant persona (Profile page — requires merchant role)
3.  /merchant/restaurant → fill in restaurant details → save → status: active
4.  /merchant/menu → add 2 categories → add 3 items each
5.  Switch to Customer persona
6.  /food → restaurant appears in list
7.  Tap restaurant → browse menu → add items to cart
8.  /food/cart → confirm delivery address → Place Order
9.  /food/order/<id>/confirm → confirmation screen
10. /food/order/<id> → status = pending
11. Switch to Merchant persona → /merchant/orders → order appears in New column
12. Tap order → Accept → status = accepted
13. Switch to Customer → /food/order/<id> → status = accepted
14. Merchant: Preparing → Ready → Delivered
15. Customer: /food/orders → order appears in Past with delivered status
```

---

---

## SECTION 3 — How Gateway and Food Backend Connect

### 3.1 The one shared secret

Same pattern as Tickets. `BYAHE_JWT_SECRET` must be set in the Food project with the same value as the Core API project.

**Food project:** Supabase Dashboard → Edge Function Secrets → `BYAHE_JWT_SECRET` = same value as Core + Tickets projects.

### 3.2 Operating hours + `is_open`

`operating_hours` is stored as a JSON object keyed by 3-letter day (mon, tue, wed, thu, fri, sat, sun). Each value is either `{ open: "HH:mm", close: "HH:mm" }` or `null` (closed that day).

`restaurant-list` computes `is_open` server-side using the Philippine timezone (Asia/Manila, UTC+8):

```typescript
function isOpenNow(hours: Record<string, {open:string;close:string}|null>): boolean {
  const now = new Date(new Date().toLocaleString("en-US", { timeZone: "Asia/Manila" }));
  const day = ["sun","mon","tue","wed","thu","fri","sat"][now.getDay()];
  const slot = hours[day];
  if (!slot) return false;
  const [oh, om] = slot.open.split(":").map(Number);
  const [ch, cm] = slot.close.split(":").map(Number);
  const cur = now.getHours() * 60 + now.getMinutes();
  return cur >= oh * 60 + om && cur < ch * 60 + cm;
}
```

### 3.3 Cart cannot mix restaurants

When a customer adds an item from Restaurant B while the cart contains items from Restaurant A, `addItem()` in `cart.ts` must detect the conflict and show a confirmation dialog: *"Your cart has items from [Restaurant A]. Clear cart and add from [Restaurant B]?"* Clear only on confirmation.

### 3.4 Delivery fee

Fixed at ₱49 for MVP. The edge function always sets `delivery_fee = 49`. Variable delivery fees (based on distance) are a Phase 7+ concern.

### 3.5 Gateway env config

```
VITE_FOOD_API=https://<food-project-ref>.supabase.co/functions/v1
```

### 3.6 Checklist before going live

```
Food Supabase backend
[ ] Database migration applied (6 tables, RLS enabled)
[ ] All 13 edge functions deployed
[ ] CORS headers on every function, OPTIONS preflight handled
[ ] BYAHE_JWT_SECRET set in Food project (same value as Core + Tickets)

Gateway app
[ ] VITE_FOOD_API=https://<ref>.supabase.co/functions/v1 in .env
[ ] src/lib/foodApi.ts created
[ ] src/lib/cart.ts created (useCart hook + localStorage helpers)
[ ] Merchant persona wired: PERSONA_NAV, PERSONA_HOME, App.tsx guard + routes
[ ] ServicesPage Food Delivery card → route: "/food"
[ ] 6 customer food screens built in src/pages/food/
[ ] 5 merchant screens built in src/merchant/

End-to-end test
[ ] Merchant creates restaurant + menu → activates
[ ] Customer browses → adds to cart → places order
[ ] OrderConfirm + OrderTracking screens render correctly
[ ] Merchant receives order → advances through all status steps
[ ] Customer sees status updates on OrderTracking
[ ] MyOrders shows active + past orders
[ ] Second restaurant cart conflict → clears correctly on confirm
```
