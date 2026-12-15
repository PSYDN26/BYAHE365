# Plan: Pool-as-Primary — Available Offers Board

Replace the auto-assignment / pending-offer polling system with a simple
first-come-first-served **Available Offers** board. Any online rider sees all
unclaimed orders in their city and can grab one instantly.

---

## What Changes at a Glance

| Old system | New system |
|------------|------------|
| `rider-assignment-trigger` scores & queues riders | Removed / bypassed |
| `rider_assignments` creates pending rows | No new pending rows created |
| Rider polls `rider-pending-offers` every 4 s | Removed |
| Offer banner with 30 s countdown on Home | Removed |
| `RiderPoolPage` is a fallback screen | Becomes the PRIMARY offers screen |
| Order starts as `auto_assign`, falls to `open_pool` | Order goes straight to `open_pool` |

---

## Section 1 — Gateway Core (Main App)

### What to build / change

#### 1.1 Remove pending-offer polling from `RiderHomePage`

File: `src/pages/rider/RiderHomePage.tsx`

- Delete the `OfferBanner` component entirely (lines 23–95).
- Remove `offers` state, `responding` state, `offerPollRef`, `pollOffers`, `stopOfferPoll`.
- Remove the `{offers.length > 0 && ...}` banner zone render block (lines 289–301).
- In `startOnlineServices` remove the `pollOffers()` call and the `setInterval(pollOffers, 4000)` line.
- In `stopOnlineServices` remove `setOffers([])`.
- Update the "Pending Offers" stat card to show a live count from the pool instead,
  OR replace it with a "Tap to see available orders" shortcut card.
- The **Active Delivery** green banner (lines 259–286) stays — it shows when a rider already
  has a grabbed order.

**Prompt for this task:**
> In `src/pages/rider/RiderHomePage.tsx` remove the entire pending-offer system:
> delete the `OfferBanner` component, `offers` state, `responding` state,
> `offerPollRef`, `pollOffers` callback, and `stopOfferPoll`. Remove the offers
> render block and the offer poll calls inside `startOnlineServices` /
> `stopOnlineServices`. Replace the "Pending Offers" stat card with an
> "Available Orders" tappable card that navigates to `/rider/pool`. Keep the
> active-delivery green banner unchanged.

---

#### 1.2 Elevate `RiderPoolPage` as the primary offers screen

File: `src/pages/rider/RiderPoolPage.tsx`

Current page already works. Improvements needed:

- **Rename header** from "Available Orders" to "Available Offers".
- **Reduce auto-refresh to 5 s** (currently 8 s) so new orders appear quickly.
- **Add an "Online only" gate**: if rider status is not `online` or `busy`, show
  a full-screen prompt: "Go online to see available offers" with a button that
  navigates back to Home to toggle status. Read rider status from
  `localStorage` / auth context or add a `status` prop passed from the router.
- **Show a live badge count** in the tab bar when `orders.length > 0`.
- **Add pull-to-refresh** feel: show a subtle spinning indicator during the
  auto-refresh interval.
- **After a successful grab**: navigate directly to `/rider/delivery` instead
  of showing an inline success message.

**Prompt for this task:**
> Improve `src/pages/rider/RiderPoolPage.tsx`:
> 1. Rename header text to "Available Offers".
> 2. Change the auto-refresh interval from 8000 ms to 5000 ms.
> 3. After a successful `grabOrder`, navigate to `/rider/delivery` immediately.
> 4. Add an offline gate: check rider status from `getRiderProfile()` on mount;
>    if the rider is `offline` show a full-screen "You are offline" state with
>    a button to go back to Home instead of loading the pool.
> Do not change the grab logic or UI card design.

---

#### 1.3 Clean up `riderApi.ts`

File: `src/lib/riderApi.ts`

Remove the following exports that are no longer called anywhere:
- `getPendingOffers` (line 171–173)
- `respondToOffer` (line 174–178)
- `PendingOffer` interface (lines 112–123)

Keep `PoolOrder`, `getOpenPool`, `grabOrder` — these are the new primary path.

**Prompt for this task:**
> In `src/lib/riderApi.ts` delete the `PendingOffer` interface and the
> `getPendingOffers` and `respondToOffer` export functions. They are no longer
> used. Do not touch any other exports.

---

#### 1.4 Remove dead Gateway Core edge functions (optional / cleanup)

These Gateway Core proxy functions are no longer called by the frontend:

- `supabase/functions/rider-pending-offers/index.ts`
- `supabase/functions/rider-respond/index.ts`
- `supabase/functions/rider-assignment-trigger/index.ts`

They can be left deployed (harmless) or deleted. Flag them with a comment
`// DEPRECATED — pending-offer flow removed` until a cleanup pass confirms
nothing else calls them.

---

## Section 2 — Sub-App / Food Backend

### What to build / change

#### 2.1 Change `merchant-order-status` to skip auto-assign and go straight to pool

File: `supabase/food-backend/functions/merchant-order-status/index.ts`

Current behavior at line 88–96 when status becomes `"ready"`:
```
assignment_state = "auto_assign"
```
Then at lines 124–133 it fires `rider-assignment-trigger` via fetch.

**New behavior:**
- Set `assignment_state = "open_pool"` directly (not `"auto_assign"`).
- Remove the `rider-assignment-trigger` fetch call entirely (lines 124–133).
- No other changes needed — `rider-open-pool` already filters on
  `assignment_state = "open_pool"`.

**Prompt for this task:**
> In `supabase/food-backend/functions/merchant-order-status/index.ts`,
> find the block at line 88 where `status === "ready"` is handled.
> Change `assignment_state: "auto_assign"` to `assignment_state: "open_pool"`.
> Then delete the fire-and-forget `fetch` call to `rider-assignment-trigger`
> (lines 124–133). Deploy the updated function.

---

#### 2.2 Verify `rider-open-pool` filter is correct

File: `supabase/food-backend/functions/rider-open-pool/index.ts`

Current filter (line 54–56):
```ts
.eq("assignment_state", "open_pool")
.eq("restaurants.city_psgc", rider.city_psgc)
.in("status", ["ready"])
```

This is already correct for the new flow. No changes needed.

The only thing to verify: ensure the order is also filtered to exclude
`status = "assigned"` (already covered by `.in("status", ["ready"])`).

---

#### 2.3 Verify `rider-grab-order` atomic claim still works

File: `supabase/food-backend/functions/rider-grab-order/index.ts`

The optimistic lock on lines 52–64:
```ts
.eq("assignment_state", "open_pool")
.eq("status", "ready")
```
This prevents two riders claiming the same order simultaneously — returns 409
if the order is gone. No changes needed.

The only change: the insert into `rider_assignments` at line 90 uses
`outcome: "manual_grab"` and `tier: "open_pool"`. This is fine — it becomes
an audit/history record only, not a pending offer.

---

#### 2.4 Deprecate / simplify `rider-assignment-trigger`

File: `supabase/food-backend/functions/rider-assignment-trigger/index.ts`

This function is no longer called by `merchant-order-status`. It may still be
callable by admin (via `adminRetryAssignment` in `riderApi.ts`) or directly.

Options:
- **Keep as-is** for admin use (admin can still push an order to a specific
  rider via `admin-assign-rider`).
- **Simplify**: remove the scoring / queuing logic; instead just move the
  order to `open_pool` if it is stuck in `auto_assign`.

**Prompt for this task (if simplifying):**
> In `supabase/food-backend/functions/rider-assignment-trigger/index.ts`,
> replace the scoring and pending-offer creation logic with a simple operation:
> find the order by `order_id`, and if its `assignment_state` is `"auto_assign"`
> or `null` and status is `"ready"`, update it to `assignment_state = "open_pool"`.
> Return `{ action: "moved_to_pool", order_id }`. This makes the trigger a
> "push to pool" fallback rather than a push-offer mechanism. Deploy the
> updated function.

---

#### 2.5 Deprecate `rider-pending-offers` and `rider-respond`

Files:
- `supabase/food-backend/functions/rider-pending-offers/index.ts`
- `supabase/food-backend/functions/rider-respond/index.ts`

No frontend code will call these after Section 1 is complete. They can be
left deployed (they won't break anything) or deleted.

Mark as deprecated by adding a comment at the top of each:
```ts
// DEPRECATED: pending-offer flow replaced by open pool (plan_pool_as_primary.md)
```

---

## Execution Order

1. **Sub-App first** — deploy the updated `merchant-order-status` (Section 2.1).
   This is the safest change: orders now land in `open_pool` immediately.
   The existing `RiderPoolPage` will already show them correctly.

2. **Gateway Core cleanup** — remove offer polling from `RiderHomePage`,
   clean `riderApi.ts` (Sections 1.1, 1.3). No new code required, only removal.

3. **Pool page improvements** — enhance `RiderPoolPage` (Section 1.2).
   This is additive and can be done independently.

4. **Deprecate / clean up sub-app functions** (Section 2.4, 2.5) — after
   confirming the new flow works end-to-end in production.

---

## What Does NOT Change

- `rider-grab-order` — identical behavior, already handles atomic claiming.
- `rider-open-pool` — identical behavior, filter already correct.
- `RiderDeliveryPage` — no change, rider still uses it after grabbing.
- `admin-assign-rider` — admin can still force-assign a rider directly,
  bypassing the pool entirely.
- `rider-location-update` — GPS heartbeat on the Gateway Core is unchanged.
- `rider-profile` — unchanged.
- `rider-order-update` — rider still marks on_the_way / delivered the same way.
- `rider_assignments` table — kept for history/audit. New rows are inserted
  with `outcome: "manual_grab"` by `rider-grab-order`. No new pending rows.
