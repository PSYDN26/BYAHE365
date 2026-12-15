# Byahe365 Architecture V3
### Feature Prioritization Roadmap — MVP to Scale
**Assumptions:** Core API + Auth + KYC + Roles + Permissions already exist. Bolt.new + Supabase. Mobile-first PWA. Limited dev resources. Goal is fastest possible MVP launch.

---

## Foundation — Already Shipped (Core API)

Do not rebuild any of this. Every sub-app consumes it.

| Capability | Status |
|---|---|
| User registration + login (JWT) | Done |
| KYC submission + admin review | Done |
| Roles (14 platform roles, seeded) | Done |
| Role-based permissions (DB-driven matrix) | Done |
| Partner applications (apply + admin review) | Done |
| Organizations + members | Done |
| Audit logging | Done |
| Admin panel (users, KYC, applications, orgs, permissions, audit) | Done |

**Cross-app contract every sub-app must follow:**
1. Store `BYAHE_JWT_SECRET` in edge function secrets
2. Call `POST core-api/user-sync` on first user visit
3. Maintain local `users` table keyed by `external_user_id = BYAHE-XXXXXX`
4. Verify JWT on every authenticated request

---

## Cross-App Shared Features (Build Once, Reuse Everywhere)

These live in the Core API project, not in sub-apps.

### P1 — Already Done
- Authentication, KYC, Roles, Permissions, User Profiles, Organization Management

### P2 — Build Before or Alongside Second Sub-App

**Wallet**
```
Tables (Core API):
  wallet_accounts → user_id, balance (numeric), currency, status
  wallet_ledger   → id, account_id, type (credit/debit), amount, ref_id, ref_type, note, created_at

Edge functions (Core API):
  wallet-balance  GET   Current balance
  wallet-credit   POST  System/admin adds funds
  wallet-debit    POST  Sub-app deducts for purchase (service_role)
  wallet-history  GET   Paginated ledger

Admin page:
  /admin/wallet   View accounts, manual credit/debit, ledger audit

New permissions: view_wallets, manage_wallets
```

**Notifications**
```
Table (Core API):
  notifications → id, user_id, title, body, type, read_at, ref_id, ref_type, created_at

Edge functions (Core API):
  notifications-list  GET   User's notifications + unread count
  notifications-read  POST  Mark one or all as read
  notify-user         POST  Internal — called by other functions (order updates, KYC results, etc.)

Consumer UI (Core Shell):
  Notification bell in AppShell header
  /notifications page
```

**Reviews & Ratings**
```
Table (Core API):
  reviews → id, reviewer_byahe_id, target_id, target_type (restaurant/event/tour/vehicle/rider/driver),
            rating (1-5), comment, created_at

Edge functions (Core API):
  review-submit  POST  Submit review (once per booking)
  review-list    GET   Reviews for a target entity

Used by: Food, Tickets, Tours, Rental, Rides
```

### P3 — After Real Transaction Volume

**Coupons**
```
Table (Core API):
  coupons → id, code, type (percent/fixed), value, min_order, max_uses, uses_count,
            valid_from, valid_until, scope (platform/module/merchant), created_by

Edge functions (Core API):
  coupon-validate  POST  Check if code is valid for a given cart
  coupon-redeem    POST  Mark coupon as used (called at checkout)
```

**Loyalty Points / Referral / Rewards** — Design only after Wallet is live and at least 2 sub-apps have real transactions.

---

## Module 1 — Food Delivery (`food.byahe365.com`)

**Roles:** `customer`, `merchant`, `delivery_rider`
**New Bolt project.** Own Supabase. Connects to Core API for identity.

### P1 — Launch Blocker

**Database tables:**
```
restaurants      → id, merchant_byahe_id, name, slug, address, municipality, category,
                   logo_url, cover_url, is_open, delivery_radius_km, created_at
menu_categories  → id, restaurant_id, name, display_order
menu_items       → id, category_id, name, description, price, photo_url, is_available
orders           → id, customer_byahe_id, restaurant_id, rider_byahe_id, status,
                   subtotal, delivery_fee, total, delivery_address, created_at, updated_at
order_items      → id, order_id, item_id, item_name, unit_price, quantity
cart_sessions    → id, customer_byahe_id, restaurant_id, items (jsonb), updated_at
```

**Order status workflow:**
```
pending → accepted → preparing → ready_for_pickup → picked_up → delivered
       ↘ rejected (merchant)                                  ↘ cancelled (customer, before accepted)
```

**Edge functions:**
```
food-restaurants      GET    Browse / search / filter restaurants
food-restaurant       GET    Single restaurant + menu
food-order-create     POST   Place order, create order record
food-order-status     GET    Track order (customer polling)
food-order-list       GET    Customer order history (exposes /orders?user=BYAHE-XXXXXX)
food-order-cancel     POST   Customer cancels (only if status = pending)
merchant-profile      GET    Merchant's restaurant profile
merchant-profile-save POST   Create or update restaurant profile
merchant-menu-save    POST   Create / update menu item
merchant-menu-delete  DELETE Delete menu item
merchant-orders       GET    Merchant sees incoming + active orders
merchant-order-update POST   Accept, reject, mark preparing, mark ready
rider-availability    POST   Rider sets online/offline
rider-deliveries      GET    Available pickups near rider
rider-delivery-accept POST   Rider accepts a delivery
rider-delivery-update POST   Rider marks picked_up or delivered
delivery-fee          POST   Compute delivery fee from distance
```

**Consumer screens (12):**
Restaurant list, restaurant detail, cart, checkout, order confirmation, order tracking, order history, merchant onboarding, merchant dashboard, menu editor, rider dashboard, rider delivery detail

**Admin additions (in Core API admin):**
Add `view_food_reports` permission + `/admin/food` page showing order counts, GMV, top restaurants.

---

### P2 — Better If It Has

**Customer:** Favorites (saved restaurants), reorder (duplicate last order cart), promo codes (coupon-validate integration), ratings (review-submit integration), multiple saved addresses

**Merchant:** Business hours scheduler (open/close by day+time), item availability toggle, sales dashboard (daily/weekly revenue, top items)

**Rider:** Earnings page (sum of completed deliveries), daily delivery count, delivery streak

**System:**
- Push notifications via `notify-user` (order accepted, rider picked up, delivered)
- Rider assignment automation (auto-assign nearest available rider when order is ready)

**Additional tables for P2:**
```
saved_addresses   → id, customer_byahe_id, label, address, is_default
business_hours    → id, restaurant_id, day_of_week (0-6), open_time, close_time, is_closed
rider_earnings    → id, rider_byahe_id, order_id, amount, settled_at
```

---

### P3 — Good to Have

Live GPS tracking (requires Supabase Realtime + PostGIS), scheduled orders, group ordering, loyalty rewards integration, AI recommendations, merchant ads/promoted placement

---

## Module 2 — Tickets (`tickets.byahe365.com`)

**Roles:** `customer`, `event_organizer`
**New Bolt project.** Recommended first sub-app to build — cleanest bounded domain.

### P1 — Launch Blocker

**Database tables:**
```
events        → id, organizer_byahe_id, title, slug, description, date, end_date,
                venue, municipality, category, cover_url, status (draft/published/cancelled),
                created_at
ticket_types  → id, event_id, name, description, price, capacity, sold_count
bookings      → id, customer_byahe_id, event_id, ticket_type_id, quantity,
                total, status (confirmed/cancelled/used), qr_code, created_at
```

**Edge functions:**
```
events-list           GET    Browse / search events (published only)
event-detail          GET    Event + available ticket types
ticket-book           POST   Purchase tickets, generate QR codes, deduct capacity
ticket-list           GET    Customer's bookings (/orders?user=BYAHE-XXXXXX)
ticket-detail         GET    Single booking + QR
organizer-events      GET    Organizer's event list
organizer-event-save  POST   Create / update event
organizer-event-pub   POST   Publish / unpublish / cancel event
ticket-type-save      POST   Create / update ticket type
ticket-validate       POST   Scan QR at door, mark as used (organizer only)
```

**Consumer screens (8):**
Event discovery, event detail, ticket selection, checkout, booking confirmation, my tickets, QR viewer, organizer dashboard, event editor, ticket type editor, QR scanner

---

### P2

Seating categories (e.g., VIP / General), promo codes (coupon-validate integration), event analytics (views, conversion, revenue), ticket transfer (reassign QR to another BYAHE-XXXXXX)

**Additional tables for P2:**
```
ticket_transfers → id, booking_id, from_byahe_id, to_byahe_id, transferred_at
event_analytics  → id, event_id, views, unique_visitors, updated_at
```

---

### P3

Reserved seating map (SVG seat picker), waitlist (notify when capacity opens), sponsor banners per event, livestream URL embed

---

## Module 3 — Rides / TNVS Beta (`rides.byahe365.com`)

**Roles:** `customer`, `tnvs_driver`
**New Bolt project.** Build after Food is stable — requires real-time architecture.

### P1 — Launch Blocker

**Database tables:**
```
driver_profiles  → id, driver_byahe_id, vehicle_type, plate, model, color,
                   is_online, current_lat, current_lng, updated_at
rides            → id, passenger_byahe_id, driver_byahe_id, pickup_address, pickup_lat, pickup_lng,
                   dropoff_address, dropoff_lat, dropoff_lng, fare_estimate, fare_final,
                   status, requested_at, accepted_at, started_at, completed_at, cancelled_at
```

**Ride status workflow:**
```
requested → accepted → driver_arriving → trip_started → trip_completed
          ↘ cancelled (passenger, before accepted)
          ↘ no_drivers (timeout, no accept within 2 min)
```

**Edge functions:**
```
ride-request      POST   Passenger requests ride with pickup + dropoff
ride-fare         POST   Compute fare estimate
ride-cancel       POST   Passenger cancels (only if status = requested/accepted)
ride-status       GET    Passenger polls ride status
ride-history      GET    Passenger ride history (/orders?user=BYAHE-XXXXXX)
driver-go-online  POST   Driver sets online (starts appearing in dispatch)
driver-go-offline POST   Driver sets offline
driver-rides      GET    Available ride requests near driver
driver-accept     POST   Driver accepts ride
driver-update     POST   Driver updates status (arriving, started, completed)
```

**Note on real-time:** Use Supabase Realtime subscriptions on the `rides` table for status updates. Driver location updates write to `driver_profiles.current_lat/lng` every 5s while trip is active (polling, not WebSocket, is sufficient for beta).

**Consumer screens (8):**
Passenger home (map + pickup), fare estimate, ride confirmation, ride tracking, ride history, driver home (online toggle + request queue), ride detail (accept/update), driver trip screen

---

### P2

Driver earnings (sum of completed fares), driver ratings + passenger ratings (review-submit integration), ride history with route summary, basic map with static route display

**Additional tables for P2:**
```
ride_ratings → id, ride_id, rated_by_byahe_id, rating (1-5), comment, created_at
driver_earnings → id, driver_byahe_id, ride_id, amount, settled_at
```

---

### P3

Live GPS tracking on map (PostGIS + Realtime), scheduled rides, shared rides (route matching), dynamic pricing (surge), SOS button (creates priority support ticket)

---

## Module 4 — Vehicle Rental (`rental.byahe365.com`)

**Roles:** `customer`, `car_rental_provider`
**New Bolt project.** Simplest domain — good quick follow-up after Tickets.

### P1 — Launch Blocker

**Database tables:**
```
vehicles          → id, provider_byahe_id, make, model, year, plate, type (sedan/suv/van/motorcycle),
                    price_per_day, municipality, cover_url, description, is_available, created_at
vehicle_bookings  → id, customer_byahe_id, vehicle_id, start_date, end_date, days_count,
                    total, status (pending/confirmed/cancelled/completed), created_at
```

**Edge functions:**
```
vehicles-list         GET    Browse / filter vehicles (by type, municipality, dates)
vehicle-detail        GET    Single vehicle detail
rental-book           POST   Create booking (checks date conflicts first)
rental-list           GET    Customer's bookings (/orders?user=BYAHE-XXXXXX)
rental-cancel         POST   Cancel booking (if status = pending/confirmed, before start_date)
provider-vehicles     GET    Provider's vehicle list
provider-vehicle-save POST   Add / edit vehicle
provider-bookings     GET    Provider sees incoming + active bookings
provider-booking-upd  POST   Confirm or reject booking
```

**Consumer screens (8):**
Vehicle discovery, vehicle detail, date picker + checkout, booking confirmation, my bookings, provider dashboard, vehicle editor, booking manager

---

### P2

Driver option (add-on at checkout — provider provides a driver), security deposit tracking, multiple photos per vehicle (photo gallery)

**Additional table for P2:**
```
vehicle_photos → id, vehicle_id, url, display_order
```

---

### P3

Insurance add-ons (checkbox at checkout, priced separately), digital contract signing (PDF generation + signature capture), vehicle inspection reports (pre/post photos uploaded by provider)

---

## Module 5 — Tours & Activities (`tours.byahe365.com`)

**Roles:** `customer`, `tour_operator`, `activity_provider`
**New Bolt project.** Similar booking pattern to Tickets.

### P1 — Launch Blocker

**Database tables:**
```
tour_packages     → id, operator_byahe_id, title, description, price_per_pax, duration_days,
                    max_pax, municipality, cover_url, inclusions (jsonb), status, created_at
tour_schedules    → id, package_id, date, available_slots, status (open/full/cancelled)
tour_bookings     → id, customer_byahe_id, schedule_id, pax_count, total,
                    status (pending/confirmed/cancelled/completed), created_at
activities        → id, provider_byahe_id, title, category, description, price_per_person,
                    duration_hours, max_pax, municipality, cover_url, status, created_at
activity_bookings → id, customer_byahe_id, activity_id, date, pax_count, total,
                    status (pending/confirmed/cancelled/completed), created_at
```

**Edge functions:**
```
tours-list            GET    Browse / search tours
tour-detail           GET    Package + available schedules
tour-book             POST   Book tour, deduct slots
tours-history         GET    Customer bookings (/orders?user=BYAHE-XXXXXX)
activities-list       GET    Browse activities
activity-detail       GET    Activity detail
activity-book         POST   Book activity
operator-packages     GET    Operator's tour packages
operator-package-save POST   Create / edit package
schedule-save         POST   Add schedule date
provider-activities   GET    Provider's activities
provider-act-save     POST   Create / edit activity
booking-update        POST   Operator/provider confirms or cancels booking
```

**Consumer screens (10):**
Tour discovery, tour detail, schedule picker, checkout, booking confirmation, activity discovery, activity detail, my bookings, operator dashboard, activity provider dashboard

---

### P2

Reviews (review-submit integration), tour gallery (multiple photos), itinerary builder (day-by-day breakdown in jsonb)

**Additional table for P2:**
```
tour_media → id, package_id, url, caption, display_order
```

---

### P3

Dynamic pricing (early bird, last-minute), group bookings (one booking for multiple travelers with individual info), tour guide assignment (internal staff member linked to a schedule)

---

## Module 6 — LGU Dashboard (`lgu.byahe365.com`)

**Roles:** `lgu_partner`
**New Bolt project (read-only analytics).** No own Supabase — reads from Core API edge functions only.

### P1 — Launch Blocker

**New edge functions to add to Core API:**
```
lgu-stats        GET   Summary: users, verified KYC, active merchants,
                        events count, tours count, rentals — scoped to caller's municipality
lgu-users        GET   User list filtered to org's municipality (paginated)
lgu-merchants    GET   Active merchants in municipality
```

**Consumer screens (4):**
Dashboard (stat cards), users table, merchants table, reports page

**How scoping works:** `lgu_partner` users are members of an `organization` with `type = lgu` and a `region` field. Edge functions filter all data by `region` matching the caller's org.

---

### P2

Heat maps (choropleth by barangay using Leaflet.js), monthly trend charts (registrations, bookings, revenue per month), export to CSV/PDF

---

### P3

Predictive analytics (forecast tourism volume by month), economic impact analysis, cross-municipality benchmarking

---

## Build Order — Optimized for Limited Resources

```
PHASE 0 — Already done
  [x] Core API + Home Shell + Admin Panel

PHASE 1 — First external app (pilot the JWT contract)
  [ ] Tickets — medium complexity, fastest to ship, proves the pattern
      Estimated tables: 3 | Edge functions: 11 | Screens: 11

PHASE 2 — Second app + shared infra
  [ ] Notifications (in Core API) — needed by Food, Rides, everything
  [ ] Vehicle Rental — simplest domain, quick delivery
      Estimated tables: 2 | Edge functions: 10 | Screens: 8

PHASE 3 — Third app + begin P2 work
  [ ] Tours & Activities — similar to Tickets, fast to build after
  [ ] Reviews & Ratings (in Core API) — needed by Food and Tours
  [ ] Wallet (in Core API) — needed before Food goes live

PHASE 4 — Highest complexity
  [ ] Food Delivery — most screens, most complex workflow, most roles
      Estimated tables: 6 | Edge functions: 16 | Screens: 12

PHASE 5 — Real-time
  [ ] Rides — real-time dispatch, build only after Food proves platform stability
  [ ] LGU Dashboard — read-only, build when data exists to show

PHASE 6 — Monetization layer
  [ ] Coupons (Core API) — deploy to all apps via coupon-validate
  [ ] Loyalty / Referral — design only after 2+ apps have real transactions
```

---

## Summary: Total New Bolt Projects

| # | Project | Domain | P1 Tables | P1 Functions | Primary Roles |
|---|---|---|---|---|---|
| 1 | Tickets | tickets.byahe365.com | 3 | 11 | customer, event_organizer |
| 2 | Vehicle Rental | rental.byahe365.com | 2 | 10 | customer, car_rental_provider |
| 3 | Tours & Activities | tours.byahe365.com | 5 | 12 | customer, tour_operator, activity_provider |
| 4 | Food Delivery | food.byahe365.com | 6 | 16 | customer, merchant, delivery_rider |
| 5 | Rides / TNVS | rides.byahe365.com | 2 | 11 | customer, tnvs_driver |
| 6 | LGU Dashboard | lgu.byahe365.com | 0 (reads Core API) | 3 (in Core API) | lgu_partner |

**Total: 6 new Bolt projects**

---

## Shared Constraints — All Projects Must Follow

| Rule | Detail |
|---|---|
| JWT verification | Every authenticated edge function must verify `BYAHE_JWT_SECRET` |
| user-sync on first visit | No exceptions — local `users` table keyed to `BYAHE-XXXXXX` |
| No passwords stored | Sub-apps receive and verify JWTs, never handle credentials |
| RLS on every table | Service_role for system writes, user-scoped for direct reads |
| Audit admin actions | Any internal-role action must log to Core API `audit_log` |
| Brand font | `Plus Jakarta Sans` across all projects |
| Brand colors | `#0F5C4D` green, `#F7941D` orange, `#0f172a` dark — no purple |
| Payments | Cash/GCash/Maya/PayMongo until Wallet is live |
| Orders endpoint | Every sub-app exposes `GET /orders?user=BYAHE-XXXXXX` |
