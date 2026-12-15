# Byahe365 — PSGC Geofencing Integration Plan

## Purpose

Replace all free-text municipality/address fields with PSGC-backed structured
addresses + GPS coordinates across every module.

After this plan is fully executed:
- Every restaurant has a confirmed barangay PSGC code + exact lat/lng pin.
- Every event venue has a confirmed city PSGC code + lat/lng.
- Every food delivery order carries a barangay-level address + drop pin coordinates.
- Every partner application (merchant, errand runner, activity provider) stores a
  PSGC-normalized address.
- Every customer KYC optionally stores PSGC codes alongside their free-text address.
- No free-text municipality string survives in any business table.

The system is then geofencing-ready: delivery zones, rider dispatch, merchant
coverage areas, and LGU dashboards can all be built on top of the PSGC + coordinate
data without any schema redesign.

---

## Prerequisites — Already Done

| Item | Status |
|------|--------|
| `regions` table | Applied |
| `provinces` table | Applied |
| `cities` table | Applied |
| `barangays` table (with lat/lng, postcode) | Applied |
| RLS policies (anon + authenticated SELECT) | Applied |
| `psgc` edge function (6 routes) | Deployed |
| `src/lib/addressApi.ts` | Created |
| `src/components/AddressSelector.tsx` | Created |
| PSGC CSV seed files in `supabase/functions/psgc/` | Staged |

---

## Current Address Fields (Before)

| Context | Table / Storage | Fields | Format |
|---------|----------------|--------|--------|
| Restaurant | `restaurants` table | `municipality text`, `address text` | Free text |
| Food Order | `orders.delivery_address` jsonb | `{ street, municipality, notes }` | Free text |
| Event | `events` table (pending migration) | `municipality text`, `venue text` | Free text |
| User KYC | `profiles.kyc_data` jsonb | `address`, `municipality` | Free text |
| Partner (Merchant) | `partner_applications.form_data` jsonb | `address` | Free text |
| Partner (Errand) | `partner_applications.form_data` jsonb | `barangay` | Free text |
| Partner (Activity) | `partner_applications.form_data` jsonb | `location` | Free text |

---

## Target Address Fields (After)

| Context | Fields | Notes |
|---------|--------|-------|
| Restaurant | `region_psgc`, `province_psgc`, `city_psgc`, `barangay_psgc`, `street_address`, `latitude`, `longitude` | All mandatory |
| Food Order delivery_address | `region_psgc`, `province_psgc`, `city_psgc`, `barangay_psgc`, `street`, `latitude`, `longitude`, `notes?` | Barangay + pin mandatory |
| Event | `region_psgc`, `province_psgc`, `city_psgc`, `barangay_psgc?`, `latitude`, `longitude` | Barangay optional |
| KYC (customer) | `region_psgc?`, `province_psgc?`, `city_psgc?`, `barangay_psgc?` + existing `address`, `municipality` | All optional |
| Partner (Merchant) | `region_psgc`, `province_psgc`, `city_psgc`, `barangay_psgc`, `street_address` | All mandatory |
| Partner (Errand) | `region_psgc`, `province_psgc`, `city_psgc`, `barangay_psgc` | All mandatory |
| Partner (Activity) | `region_psgc`, `province_psgc`, `city_psgc` | City minimum, mandatory |

---

## Phase Overview

| Phase | Name | Scope | Files Changed |
|-------|------|-------|---------------|
| 0 | Seed PSGC Data | Database | psgc importer edge function |
| 1 | Database — Restaurants + Orders | Database migration | `food-backend/migration.sql`, new migration |
| 2 | Database — Events | Database migration | New migration |
| 3 | TypeScript Interfaces | Frontend types | `foodApi.ts`, `ticketsApi.ts`, `api.ts` |
| 4 | Edge Functions — Food Backend | Supabase functions | `merchant-setup`, `order-create`, `merchant-restaurant`, `restaurant-detail`, `restaurant-list` |
| 5 | Edge Functions — Core Auth | Supabase functions | `kyc-submit`, `partner-apply` |
| 6 | Frontend — Merchant Setup | React page | `MerchantRestaurantPage.tsx` |
| 7 | Frontend — Event Editor | React page | `OrganizerEventEditorPage.tsx` |
| 8 | Frontend — Cart / Delivery | React page | `CartPage.tsx` |
| 9 | Frontend — Profile / KYC / Partners | React page | `ProfilePage.tsx` |
| 10 | Display Updates | React pages (read-only) | `FoodPage.tsx`, `RestaurantPage.tsx`, `EventDetailPage.tsx`, `OrderTrackingPage.tsx` |

---

## Phase 0 — Seed PSGC Reference Data

**Goal:** Populate `regions`, `provinces`, `cities`, `barangays` tables from the
official PSGC CSV files already staged at
`supabase/functions/psgc/PSGC_Minimal_Byahe365.csv`.

**Action:**
- Create a one-shot `psgc-import` edge function that reads the CSV, parses it,
  and upserts rows into the 4 reference tables using the `service_role` key.
- CSV structure to parse: columns for `psgc_code`, `name`, `type`
  (Region/Province/City/Municipality/Barangay), `parent_code`, `postcode`,
  `latitude`, `longitude`.
- Use `UPSERT ON CONFLICT (psgc_code)` so the function is safe to re-run.
- After seeding, delete / disable the import function (not a public endpoint).

**Validation:**
```sql
SELECT COUNT(*) FROM regions;    -- expect > 0
SELECT COUNT(*) FROM provinces;  -- expect > 0
SELECT COUNT(*) FROM cities;     -- expect > 0
SELECT COUNT(*) FROM barangays;  -- expect > 0
```

---

## Phase 1 — Database: Restaurants + Orders

**Goal:** Drop the legacy `municipality` and `address` text columns from
`restaurants`. Replace with PSGC codes + coordinates. Restructure the
`delivery_address` JSONB shape in `orders`.

**Decision:** Truncate both tables before altering (confirmed: delete all
current records for a clean swap).

### Migration SQL (apply via `apply_migration`)

```sql
/*
# PSGC Phase 1: Restructure restaurants and orders for PSGC + geofencing

1. Restaurants table
   - TRUNCATE (all existing records deleted by user decision)
   - DROP columns: municipality (text), address (text)
   - ADD columns:
       region_psgc   text NOT NULL
       province_psgc text NOT NULL
       city_psgc     text NOT NULL
       barangay_psgc text NOT NULL
       street_address text NOT NULL
       latitude      numeric(10,7) NOT NULL DEFAULT 0
       longitude     numeric(10,7) NOT NULL DEFAULT 0

2. Orders table
   - TRUNCATE (all existing records deleted by user decision)
   - delivery_address JSONB shape changes from:
       { street, municipality, notes }
     to:
       { street, barangay_psgc, city_psgc, province_psgc, region_psgc,
         latitude, longitude, notes }
   - No column ALTER needed (JSONB) — shape is enforced at the edge function level.

3. Indexes
   - idx_restaurants_city_psgc     ON restaurants (city_psgc)
   - idx_restaurants_barangay_psgc ON restaurants (barangay_psgc)
   - idx_restaurants_lat_lng       ON restaurants (latitude, longitude)
   - idx_orders_barangay_psgc      ON orders ((delivery_address->>'barangay_psgc'))
*/

TRUNCATE restaurants CASCADE;
TRUNCATE orders CASCADE;

ALTER TABLE restaurants
  DROP COLUMN IF EXISTS municipality,
  DROP COLUMN IF EXISTS address;

ALTER TABLE restaurants
  ADD COLUMN IF NOT EXISTS region_psgc    text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS province_psgc  text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS city_psgc      text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS barangay_psgc  text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS street_address text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS latitude       numeric(10,7) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS longitude      numeric(10,7) NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_restaurants_city_psgc
  ON restaurants (city_psgc);
CREATE INDEX IF NOT EXISTS idx_restaurants_barangay_psgc
  ON restaurants (barangay_psgc);
CREATE INDEX IF NOT EXISTS idx_restaurants_lat_lng
  ON restaurants (latitude, longitude);
CREATE INDEX IF NOT EXISTS idx_orders_delivery_barangay
  ON orders ((delivery_address->>'barangay_psgc'));
```

**Filename:** `20260627_psgc_phase1_restaurants_orders`

---

## Phase 2 — Database: Events

**Goal:** Add PSGC fields + coordinates to the `events` table (tickets module).
Drop `municipality` text column. Keep `venue` (name of the venue, e.g. "SM Seaside Cebu").

**Decision:** Truncate events before altering.

### Migration SQL

```sql
/*
# PSGC Phase 2: Restructure events table for PSGC + geofencing

1. Events table
   - TRUNCATE (all existing records deleted)
   - DROP column: municipality (text)
   - ADD columns:
       region_psgc    text NOT NULL DEFAULT ''
       province_psgc  text NOT NULL DEFAULT ''
       city_psgc      text NOT NULL DEFAULT ''
       barangay_psgc  text            (nullable — barangay optional for events)
       latitude       numeric(10,7) NOT NULL DEFAULT 0
       longitude      numeric(10,7) NOT NULL DEFAULT 0
   - KEEP column: venue (text) — this is the venue name, not the address

2. Indexes
   - idx_events_city_psgc     ON events (city_psgc)
   - idx_events_lat_lng       ON events (latitude, longitude)
*/

TRUNCATE events CASCADE;

ALTER TABLE events
  DROP COLUMN IF EXISTS municipality;

ALTER TABLE events
  ADD COLUMN IF NOT EXISTS region_psgc    text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS province_psgc  text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS city_psgc      text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS barangay_psgc  text,
  ADD COLUMN IF NOT EXISTS latitude       numeric(10,7) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS longitude      numeric(10,7) NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_events_city_psgc
  ON events (city_psgc);
CREATE INDEX IF NOT EXISTS idx_events_lat_lng
  ON events (latitude, longitude);
```

**Filename:** `20260627_psgc_phase2_events`

---

## Phase 3 — TypeScript Interfaces

**Goal:** Update all TypeScript type definitions to match the new PSGC column shapes.
No database work in this phase — types only.

### `src/lib/foodApi.ts`

**Restaurant interface — change:**

```typescript
// REMOVE:
municipality: string;
address: string;

// ADD:
region_psgc: string;
province_psgc: string;
city_psgc: string;
barangay_psgc: string;
street_address: string;
latitude: number;
longitude: number;
```

**Order.delivery_address type — change:**

```typescript
// REMOVE:
delivery_address: { street: string; municipality: string; notes?: string };

// ADD:
delivery_address: {
  street: string;
  barangay_psgc: string;
  city_psgc: string;
  province_psgc: string;
  region_psgc: string;
  latitude: number;
  longitude: number;
  notes?: string;
};
```

**Order.restaurant Pick — change:**

```typescript
// REMOVE:
restaurant?: Pick<Restaurant, "id" | "name" | "cover_url" | "municipality">;

// ADD:
restaurant?: Pick<Restaurant, "id" | "name" | "cover_url" | "city_psgc">;
```

---

### `src/lib/ticketsApi.ts`

**TicketEvent interface — change:**

```typescript
// REMOVE:
municipality: string;

// ADD:
region_psgc: string;
province_psgc: string;
city_psgc: string;
barangay_psgc: string | null;
latitude: number;
longitude: number;
```

---

### `src/lib/api.ts`

**AdminKycDetail.kyc.data — add optional PSGC fields:**

```typescript
// ADD alongside existing address / municipality fields:
region_psgc?: string;
province_psgc?: string;
city_psgc?: string;
barangay_psgc?: string;
```

---

## Phase 4 — Edge Functions: Food Backend

### `supabase/food-backend/functions/merchant-setup/index.ts`

**Current destructure:**
```typescript
const { name, description, category, municipality, address, ... } = body;
```

**New destructure:**
```typescript
const { name, description, category,
        region_psgc, province_psgc, city_psgc, barangay_psgc,
        street_address, latitude, longitude,
        cover_url, logo_url, operating_hours, status } = body;
```

**Validation — add:**
```typescript
if (!region_psgc || !province_psgc || !city_psgc || !barangay_psgc || !street_address) {
  return json({ error: "Full PSGC address is required for merchant setup" }, 400);
}
```

**updates object — change:**
```typescript
// REMOVE: municipality, address
// ADD:
region_psgc:    region_psgc,
province_psgc:  province_psgc,
city_psgc:      city_psgc,
barangay_psgc:  barangay_psgc,
street_address: street_address,
latitude:       Number(latitude) || 0,
longitude:      Number(longitude) || 0,
```

---

### `supabase/food-backend/functions/order-create/index.ts`

**Validation — change:**
```typescript
// REMOVE:
if (!delivery_address?.street || !delivery_address?.municipality) { ... }

// ADD:
if (!delivery_address?.street || !delivery_address?.barangay_psgc ||
    !delivery_address?.city_psgc || !delivery_address?.province_psgc ||
    !delivery_address?.region_psgc) {
  return json({ error: "Full PSGC delivery address is required" }, 400);
}
```

No other changes to order-create — `delivery_address` is stored as-is in JSONB.

---

### `supabase/food-backend/functions/merchant-restaurant/index.ts`
### `supabase/food-backend/functions/restaurant-detail/index.ts`
### `supabase/food-backend/functions/restaurant-list/index.ts`

**SELECT query — change the selected columns:**

All three functions query `restaurants`. Update every `.select(...)` that includes
`municipality` or `address`:

```typescript
// REMOVE from select string:
"municipality", "address"

// ADD to select string:
"region_psgc", "province_psgc", "city_psgc", "barangay_psgc",
"street_address", "latitude", "longitude"
```

In `restaurant-list`, the `municipality` filter query param must be updated to
filter on `city_psgc` instead:

```typescript
// REMOVE:
if (municipality) query = query.eq("municipality", municipality);

// ADD:
if (city_psgc) query = query.eq("city_psgc", city_psgc);
```

---

## Phase 5 — Edge Functions: Core Auth

### `supabase/functions/kyc-submit/index.ts`

**Current destructure:**
```typescript
const { full_name, birthdate, id_type, id_number, address, municipality, id_image_path } = body;
```

**New destructure:**
```typescript
const { full_name, birthdate, id_type, id_number, address, municipality,
        region_psgc, province_psgc, city_psgc, barangay_psgc,
        id_image_path } = body;
```

**Validation — change:**
```typescript
// REMOVE the municipality from required check (it becomes optional):
if (!full_name || !birthdate || !id_type || !id_number || !address || !municipality) { ... }

// REPLACE WITH (address stays required, municipality + psgc optional):
if (!full_name || !birthdate || !id_type || !id_number || !address) {
  return err("Required fields: full_name, birthdate, id_type, id_number, address", 400);
}
```

**kyc_data payload — add PSGC fields:**
```typescript
kyc_data: {
  full_name, birthdate, id_type, id_number, address, municipality,
  region_psgc:   region_psgc   ?? null,
  province_psgc: province_psgc ?? null,
  city_psgc:     city_psgc     ?? null,
  barangay_psgc: barangay_psgc ?? null,
  id_image_path,
},
```

---

### `supabase/functions/partner-apply/index.ts`

**POST handler — add PSGC validation per role:**

Roles that require PSGC in `form_data`:

| Role | Required PSGC fields in form_data |
|------|----------------------------------|
| `merchant` | `region_psgc`, `province_psgc`, `city_psgc`, `barangay_psgc`, `street_address` |
| `errand_runner` | `region_psgc`, `province_psgc`, `city_psgc`, `barangay_psgc` |
| `activity_provider` | `region_psgc`, `province_psgc`, `city_psgc` |

Add this validation before the INSERT:
```typescript
const PSGC_REQUIRED_FIELDS: Record<string, string[]> = {
  merchant:          ["region_psgc","province_psgc","city_psgc","barangay_psgc","street_address"],
  errand_runner:     ["region_psgc","province_psgc","city_psgc","barangay_psgc"],
  activity_provider: ["region_psgc","province_psgc","city_psgc"],
};

const requiredPsgc = PSGC_REQUIRED_FIELDS[role_name];
if (requiredPsgc) {
  const missing = requiredPsgc.filter(f => !form_data[f]);
  if (missing.length > 0) {
    return err(`Missing required address fields: ${missing.join(", ")}`, 400);
  }
}
```

---

## Phase 6 — Frontend: Merchant Setup Page

**File:** `src/merchant/MerchantRestaurantPage.tsx`

### Remove

- The `MUNICIPALITIES` constant array (hardcoded list).
- `const [municipality, setMunicipality] = useState(MUNICIPALITIES[0])` state.
- `const [address, setAddress] = useState("")` state.
- The `<select>` for municipality in the form JSX.
- The `address` text input in the form JSX.

### Add

```typescript
import AddressSelector, { AddressSelection } from "../components/AddressSelector";
import type { Barangay } from "../lib/addressApi";

// State
const [addrSelection, setAddrSelection] = useState<AddressSelection>({
  region: null, province: null, city: null, barangay: null,
});
const [streetAddress, setStreetAddress] = useState("");
const [latitude, setLatitude] = useState("");
const [longitude, setLongitude] = useState("");
```

```typescript
// When barangay is selected, pre-fill lat/lng from the barangay record
function handleAddressChange(sel: AddressSelection) {
  setAddrSelection(sel);
  if (sel.barangay) {
    setLatitude(String(sel.barangay.latitude));
    setLongitude(String(sel.barangay.longitude));
  }
}
```

**In JSX — replace the municipality dropdown and address text input with:**

```tsx
<AddressSelector
  value={addrSelection}
  onChange={handleAddressChange}
  required
/>

<label>Street Address *</label>
<input
  value={streetAddress}
  onChange={e => setStreetAddress(e.target.value)}
  placeholder="House/Unit No., Street Name"
  required
/>

<label>Latitude *</label>
<input type="number" value={latitude} onChange={e => setLatitude(e.target.value)} step="0.0000001" />

<label>Longitude *</label>
<input type="number" value={longitude} onChange={e => setLongitude(e.target.value)} step="0.0000001" />
```

**In `handleSave()` payload — change:**
```typescript
// REMOVE: municipality, address
// ADD:
region_psgc:    addrSelection.region?.psgc_code    ?? "",
province_psgc:  addrSelection.province?.psgc_code  ?? "",
city_psgc:      addrSelection.city?.psgc_code      ?? "",
barangay_psgc:  addrSelection.barangay?.psgc_code  ?? "",
street_address: streetAddress.trim(),
latitude:       parseFloat(latitude) || 0,
longitude:      parseFloat(longitude) || 0,
```

**Pre-fill on load** — when fetching existing restaurant data, reverse-resolve
PSGC codes into selection objects using `getAddressDetail(barangay_psgc)` from
`addressApi.ts`.

---

## Phase 7 — Frontend: Event Editor

**File:** `src/organizer/OrganizerEventEditorPage.tsx`

### Remove

- `municipality` from `form` state object.
- The hardcoded `<select>` or dropdown for municipality in the JSX.

### Add

```typescript
import AddressSelector, { AddressSelection } from "../components/AddressSelector";

const [addrSelection, setAddrSelection] = useState<AddressSelection>({
  region: null, province: null, city: null, barangay: null,
});
const [latitude, setLatitude] = useState("");
const [longitude, setLongitude] = useState("");
```

```typescript
function handleAddressChange(sel: AddressSelection) {
  setAddrSelection(sel);
  // Pre-fill from barangay if selected, otherwise from city (for events, barangay is optional)
  const src = sel.barangay ?? sel.city;
  if (!src) return;
  // cities don't carry lat/lng in the City type — for events, use barangay coords
  if (sel.barangay) {
    setLatitude(String(sel.barangay.latitude));
    setLongitude(String(sel.barangay.longitude));
  }
}
```

**In JSX — keep `venue` text input (venue name). Add below it:**

```tsx
<AddressSelector
  value={addrSelection}
  onChange={handleAddressChange}
  required
/>
<label>Latitude</label>
<input type="number" value={latitude} onChange={e => setLatitude(e.target.value)} step="0.0000001" />
<label>Longitude</label>
<input type="number" value={longitude} onChange={e => setLongitude(e.target.value)} step="0.0000001" />
```

**In submit payload — change:**
```typescript
// REMOVE: municipality from form state spread
// ADD:
region_psgc:   addrSelection.region?.psgc_code   ?? "",
province_psgc: addrSelection.province?.psgc_code ?? "",
city_psgc:     addrSelection.city?.psgc_code     ?? "",
barangay_psgc: addrSelection.barangay?.psgc_code ?? null,
latitude:      parseFloat(latitude) || 0,
longitude:     parseFloat(longitude) || 0,
```

---

## Phase 8 — Frontend: Cart / Delivery Address

**File:** `src/pages/food/CartPage.tsx`

### Remove

- `MUNICIPALITIES` constant array.
- `const [municipality, setMunicipality] = useState(MUNICIPALITIES[0])` state.
- The `<select>` for municipality in the form JSX.

### Add

```typescript
import AddressSelector, { AddressSelection } from "../../components/AddressSelector";

const [addrSelection, setAddrSelection] = useState<AddressSelection>({
  region: null, province: null, city: null, barangay: null,
});
const [latitude, setLatitude] = useState("");
const [longitude, setLongitude] = useState("");
```

```typescript
function handleAddressChange(sel: AddressSelection) {
  setAddrSelection(sel);
  if (sel.barangay) {
    setLatitude(String(sel.barangay.latitude));
    setLongitude(String(sel.barangay.longitude));
  }
}
```

**In JSX — replace municipality dropdown with:**

```tsx
<AddressSelector
  value={addrSelection}
  onChange={handleAddressChange}
  required
/>
{/* Exact drop pin — pre-filled from barangay, customer can adjust */}
<label>Exact Location — Latitude</label>
<input type="number" value={latitude} onChange={e => setLatitude(e.target.value)} step="0.0000001" />
<label>Exact Location — Longitude</label>
<input type="number" value={longitude} onChange={e => setLongitude(e.target.value)} step="0.0000001" />
```

**Validation — add:**
```typescript
if (!addrSelection.barangay) {
  setError("Please select your delivery barangay.");
  return;
}
if (!street.trim()) {
  setError("Please enter your street / house number.");
  return;
}
```

**In `placeOrder()` delivery_address payload — change:**
```typescript
delivery_address: {
  street:        street.trim(),
  barangay_psgc: addrSelection.barangay?.psgc_code ?? "",
  city_psgc:     addrSelection.city?.psgc_code     ?? "",
  province_psgc: addrSelection.province?.psgc_code ?? "",
  region_psgc:   addrSelection.region?.psgc_code   ?? "",
  latitude:      parseFloat(latitude) || 0,
  longitude:     parseFloat(longitude) || 0,
  notes:         notes.trim() || undefined,
},
```

---

## Phase 9 — Frontend: Profile / KYC / Partner Applications

**File:** `src/pages/ProfilePage.tsx`

### KYC Modal (Customer — Optional PSGC)

Add `AddressSelector` above the existing "Home Address" free-text field inside
the KYC modal.

```typescript
const [kycAddr, setKycAddr] = useState<AddressSelection>({
  region: null, province: null, city: null, barangay: null,
});
```

```tsx
{/* Optional — above the existing address textarea */}
<p style={{ fontSize: 12, color: "#64748b" }}>
  Optional: Select your barangay for faster future lookups.
</p>
<AddressSelector
  value={kycAddr}
  onChange={setKycAddr}
  required={false}
/>
```

**In KYC submit payload — add PSGC fields:**
```typescript
{
  ...values,
  region_psgc:   kycAddr.region?.psgc_code   ?? undefined,
  province_psgc: kycAddr.province?.psgc_code ?? undefined,
  city_psgc:     kycAddr.city?.psgc_code     ?? undefined,
  barangay_psgc: kycAddr.barangay?.psgc_code ?? undefined,
}
```

---

### Partner Application Forms (Mandatory PSGC)

Three roles in `PARTNER_ROLES` that carry address fields:

#### Merchant

Replace the `address` free-text field definition in `PARTNER_ROLES` with a
custom render slot. The merchant application modal must:

- Render `AddressSelector` (full 4-level, mandatory).
- Render a `street_address` text input.
- On submit, inject PSGC codes into `form_data`:
  ```typescript
  form_data: {
    ...otherFields,
    region_psgc:    sel.region?.psgc_code    ?? "",
    province_psgc:  sel.province?.psgc_code  ?? "",
    city_psgc:      sel.city?.psgc_code      ?? "",
    barangay_psgc:  sel.barangay?.psgc_code  ?? "",
    street_address: streetAddress,
  }
  ```

#### Errand Runner

Replace the `barangay` free-text field with `AddressSelector` (full 4-level, mandatory).

```typescript
form_data: {
  ...otherFields,
  region_psgc:   sel.region?.psgc_code   ?? "",
  province_psgc: sel.province?.psgc_code ?? "",
  city_psgc:     sel.city?.psgc_code     ?? "",
  barangay_psgc: sel.barangay?.psgc_code ?? "",
}
```

#### Activity Provider

Replace the `location` free-text field with `AddressSelector` (stop at city level minimum, barangay optional).

```typescript
form_data: {
  ...otherFields,
  region_psgc:   sel.region?.psgc_code   ?? "",
  province_psgc: sel.province?.psgc_code ?? "",
  city_psgc:     sel.city?.psgc_code     ?? "",
  barangay_psgc: sel.barangay?.psgc_code ?? "",
}
```

---

## Phase 10 — Display Updates (Read-Only Pages)

These pages display address data but do not write it. They need to resolve
PSGC codes to human-readable city/barangay names.

### Strategy

Add a helper in `addressApi.ts`:

```typescript
// Lazy-loaded city name cache
const cityNameCache = new Map<string, string>();

export async function resolveCityName(cityPsgcCode: string): Promise<string> {
  if (cityNameCache.has(cityPsgcCode)) return cityNameCache.get(cityPsgcCode)!;
  const detail = await getAddressDetail(cityPsgcCode);
  const name = detail.city?.name ?? cityPsgcCode;
  cityNameCache.set(cityPsgcCode, name);
  return name;
}
```

---

### `src/pages/food/FoodPage.tsx`

- Remove the `MUNICIPALITIES` filter dropdown (hardcoded list).
- Replace with a `city_psgc` filter using a `<select>` populated from `getRegions()`
  → `getCities()` or a simple city search via `searchAddress()`.
- In the restaurant card, resolve `city_psgc` to a city name for display using
  `resolveCityName(r.city_psgc)`.

---

### `src/pages/food/RestaurantPage.tsx`

- Replace `restaurant.municipality` display with `resolveCityName(restaurant.city_psgc)`.
- Display `restaurant.street_address` below the city name.

---

### `src/pages/tickets/EventDetailPage.tsx`

- Replace `event.municipality` display with `resolveCityName(event.city_psgc)`.
- No other address display changes needed.

---

### `src/pages/food/OrderTrackingPage.tsx`

- Replace `order.delivery_address.municipality` display with PSGC-resolved labels.
- Display pattern:
  ```
  {street}, Brgy. {barangayName}, {cityName}
  ```
- Resolve names lazily on component mount using `getAddressDetail(barangay_psgc)`.

---

## Execution Order

Execute phases strictly in this order. Each phase depends on the previous.

```
Phase 0  →  Phase 1  →  Phase 2  →  Phase 3
                                      ↓
                         Phase 4  (edge fn changes need Phase 1+3)
                         Phase 5  (edge fn changes need Phase 3)
                                      ↓
                         Phase 6  (UI needs Phase 4 deployed)
                         Phase 7  (UI needs Phase 4 deployed)
                         Phase 8  (UI needs Phase 4 deployed)
                         Phase 9  (UI needs Phase 5 deployed)
                                      ↓
                         Phase 10 (display needs Phase 3 + addressApi helper)
```

Phases 6, 7, 8, 9 can run in parallel after Phase 4+5 are complete.
Phase 10 can run in parallel with 6–9.

---

## Geofencing Readiness After Completion

Once all phases are done, the following geofencing capabilities are unblocked
with zero schema changes required:

| Capability | Query / Technique |
|-----------|-------------------|
| Delivery zone check | `SELECT * FROM barangays WHERE city_id = :city AND psgc_code = :barangay_psgc` |
| Nearest restaurants | `ORDER BY (lat - restaurant.lat)^2 + (lng - restaurant.lng)^2` (approx) or PostGIS |
| Rider dispatch to nearest order | `ORDER BY (lat - delivery.latitude)^2 + ...` |
| LGU merchant count by city | `SELECT city_psgc, COUNT(*) FROM restaurants GROUP BY city_psgc` |
| Coverage heatmap by province | `SELECT province_psgc, COUNT(*) FROM restaurants GROUP BY province_psgc` |
| Event venue proximity search | `ORDER BY (lat - event.latitude)^2 + ...` |
| PostGIS upgrade path | Add `EXTENSION postgis`, convert lat/lng to `GEOMETRY(POINT, 4326)`, enable `ST_DWithin` |

---

## File Change Summary

| File | Phase | Change Type |
|------|-------|-------------|
| DB migration (restaurants + orders) | 1 | TRUNCATE + DROP + ADD columns |
| DB migration (events) | 2 | TRUNCATE + DROP + ADD columns |
| `src/lib/foodApi.ts` | 3 | Interface update |
| `src/lib/ticketsApi.ts` | 3 | Interface update |
| `src/lib/api.ts` | 3 | Interface update |
| `supabase/food-backend/functions/merchant-setup/index.ts` | 4 | Field swap + validation |
| `supabase/food-backend/functions/order-create/index.ts` | 4 | Validation update |
| `supabase/food-backend/functions/merchant-restaurant/index.ts` | 4 | SELECT update |
| `supabase/food-backend/functions/restaurant-detail/index.ts` | 4 | SELECT update |
| `supabase/food-backend/functions/restaurant-list/index.ts` | 4 | SELECT + filter update |
| `supabase/functions/kyc-submit/index.ts` | 5 | Accept optional PSGC |
| `supabase/functions/partner-apply/index.ts` | 5 | Mandatory PSGC validation |
| `src/merchant/MerchantRestaurantPage.tsx` | 6 | AddressSelector + coords |
| `src/organizer/OrganizerEventEditorPage.tsx` | 7 | AddressSelector + coords |
| `src/pages/food/CartPage.tsx` | 8 | AddressSelector + coords |
| `src/pages/ProfilePage.tsx` | 9 | KYC optional + partner mandatory |
| `src/lib/addressApi.ts` | 10 | Add `resolveCityName` helper |
| `src/pages/food/FoodPage.tsx` | 10 | Display + filter update |
| `src/pages/food/RestaurantPage.tsx` | 10 | Display update |
| `src/pages/tickets/EventDetailPage.tsx` | 10 | Display update |
| `src/pages/food/OrderTrackingPage.tsx` | 10 | Display update |

**Total files changed: 21**
