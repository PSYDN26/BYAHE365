# Verification: Merchant PSGC & Address Update

## What was fixed

| Layer | Fix |
|-------|-----|
| Sub-App (`merchant-setup`) | `city_psgc` added to allowed update fields (already deployed) |
| Gateway App (`MerchantRestaurantPage`) | `AddressSelector` now re-mounts with pre-populated dropdowns when loading existing restaurant data |

---

## Section 1 — Gateway App verification prompt

**Goal:** Confirm the merchant profile form sends `city_psgc` and the dropdowns pre-populate on load.

### Step 1 — Open browser DevTools → Network tab, filter by `merchant-setup`

### Step 2 — Log in as merchant and open Restaurant Profile

> Log in as `merchant@byahe365.com` (or any merchant account).
> Navigate to **Merchant Dashboard → Restaurant Profile**.

**Expected (after fix):** The Region / Province / City / Barangay dropdowns load and show the
previously saved selections. They should NOT be blank if a restaurant already exists.

**Fail indicator:** All 4 dropdowns show blank / placeholder text even though the restaurant has
a saved address. This means the `key` prop fix was not applied.

### Step 3 — Change the city to a different value and save

1. Change the **City / Municipality** dropdown to a new city.
2. Select a barangay in the new city.
3. Click **Save Changes**.

### Step 4 — Inspect the network request payload

In DevTools → Network → `merchant-setup` request → Payload:

```json
{
  "city_psgc": "XXXXXXXXXX",
  "barangay_psgc": "XXXXXXXXXX",
  "region_psgc": "XXXXXXXXXX",
  "province_psgc": "XXXXXXXXXX",
  "street_address": "...",
  ...
}
```

**Pass:** All 4 PSGC fields are present with non-empty 10-digit values.
**Fail:** `city_psgc` is missing or `""` — the form is not mapping the dropdown selection correctly.

### Step 5 — Check the response

Response body should contain the updated `restaurant` object:

```json
{
  "restaurant": {
    "city_psgc": "XXXXXXXXXX",
    ...
  }
}
```

**Pass:** `city_psgc` in response matches what was sent.
**Fail:** `city_psgc` is `null` / `""` — the sub-app update did not persist (check Section 2).

### Step 6 — Reload the page and confirm dropdowns still show the new city

Navigate away and back to Restaurant Profile.
**Pass:** Dropdowns load and show the city you just saved.
**Fail:** Dropdowns are blank — reverse-resolve via `getAddressDetail` is failing. Check that the
barangay PSGC code saved in the DB exists in the Gateway Core's PSGC reference tables.

---

## Section 2 — Sub-App verification prompt

**Goal:** Confirm `merchant-setup` accepts and persists `city_psgc` in the food backend DB.

### Step 1 — Direct API call with a known merchant JWT

Get a JWT by logging in as the merchant through the gateway app (DevTools → any API call →
copy the `Authorization: Bearer <token>` header value).

Then call:

```bash
curl -X POST https://<FOOD_BACKEND_URL>/functions/v1/merchant-setup \
  -H "Authorization: Bearer <MERCHANT_JWT>" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Test Kitchen",
    "category": "casual",
    "region_psgc": "1700000000",
    "province_psgc": "1705700000",
    "city_psgc": "1705205000",
    "barangay_psgc": "170520501001",
    "street_address": "123 Rizal Street",
    "latitude": 11.7754,
    "longitude": 124.8857,
    "status": "active"
  }'
```

**Pass:** Response contains `restaurant.city_psgc = "1705205000"`.
**Fail:** Response contains `city_psgc: null` or missing — the update is not being applied. Check
that the deployed function matches the code in `supabase/food-backend/functions/merchant-setup/index.ts`.

### Step 2 — Confirm DB persistence

After the API call, query the food backend's restaurants table:

```sql
SELECT id, name, city_psgc, barangay_psgc, street_address
FROM restaurants
WHERE owner_byahe_id = 'BYAHE-XXXXXX';
```

**Pass:** `city_psgc` = `"1705205000"` (or whichever value you sent).
**Fail:** `city_psgc` is still `null` — check whether the service role key has UPDATE permissions
on the `restaurants` table.

### Step 3 — Confirm the rider pool matches

Rider `rider@byahe365.com` has `city_psgc = 1705205000`.
Once the restaurant has the same `city_psgc`, the rider's Available Offers page should show
open-pool orders from that restaurant.

Query to verify match:

```sql
SELECT o.id, o.status, o.assignment_state, r.city_psgc AS restaurant_city
FROM orders o
JOIN restaurants r ON r.id = o.restaurant_id
WHERE o.status = 'ready' AND o.assignment_state = 'open_pool';
```

**Pass:** Rows returned with `restaurant_city = 1705205000`.
**Fail:** No rows — either no orders are in `open_pool` state yet, or the restaurant's
`city_psgc` still doesn't match the rider's city.

---

## Quick DB check (Gateway Core)

Run these to confirm current state:

```sql
-- Rider PSGC
SELECT byahe_id, city_psgc, status FROM riders WHERE byahe_id = 'BYAHE-000008';

-- Restaurant PSGC (if restaurants table exists in gateway core)
SELECT name, city_psgc, status FROM restaurants;
```

Expected: rider `city_psgc = 1705205000`. Restaurant should have the same value after a
successful save from the merchant profile form.
