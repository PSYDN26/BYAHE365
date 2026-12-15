# Saved Addresses Feature Plan

## Overview

A system that lets users save, manage, and quickly reuse delivery addresses — with their verified KYC home address automatically available as a saved address, plus the ability to add more addresses and see recently used ones.

---

## Address Types

| Type | Description | Editable | Deletable |
|------|-------------|----------|-----------|
| `home` | Sourced from KYC `kyc_data` — reflects verified address | No (edit via KYC resubmission) | No |
| `saved` | User-created named addresses (e.g. "Office", "Mom's House") | Yes | Yes |
| `recent` | Auto-captured from the last N completed delivery orders | No (read-only) | Yes (remove from list) |

---

## Database Changes

### New table: `user_addresses`

```sql
CREATE TABLE user_addresses (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  label       text NOT NULL,                    -- "Home", "Office", etc.
  street      text NOT NULL,
  region_psgc text NOT NULL,
  province_psgc text NOT NULL,
  city_psgc   text NOT NULL,
  barangay_psgc text NOT NULL,
  latitude    numeric,
  longitude   numeric,
  notes       text,
  is_default  boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);
```

RLS: `authenticated` users can only see/write their own rows.

### `orders` table — no schema change needed

The `delivery_address` JSONB already captures everything. Recent addresses are derived by querying the last N delivered orders for a user.

---

## Edge Function: `user-addresses`

Single function handles all address CRUD:

| Method | Action |
|--------|--------|
| `GET`  | Returns: `{ home, saved, recent }` |
| `POST` | Create a new saved address |
| `PUT`  | Update a saved address (label, street, coords, etc.) |
| `DELETE` | Remove a saved address |

### GET response shape

```json
{
  "home": {
    "label": "Home",
    "street": "123 Rizal St.",
    "barangay_psgc": "042101001",
    "city_psgc": "042101",
    "province_psgc": "0421",
    "region_psgc": "04",
    "latitude": 13.4124,
    "longitude": 121.1789
  },
  "saved": [
    {
      "id": "uuid",
      "label": "Office",
      "street": "456 Bonifacio Ave.",
      "barangay_psgc": "...",
      ...
    }
  ],
  "recent": [
    {
      "order_id": "uuid",
      "used_at": "2026-06-25T...",
      "street": "...",
      "barangay_psgc": "...",
      ...
    }
  ]
}
```

The `home` entry is assembled from `profiles.kyc_data` — it's read-only and only returned if KYC status is `verified` or `pending` (has data). If not verified, `home` is `null`.

---

## Frontend: `AddressPicker` Component

A new reusable bottom-sheet component used wherever a delivery address is needed.

### Behavior

1. Opens as a modal/bottom-sheet
2. Shows three sections:
   - **Home** (from KYC, if available) — tap to select
   - **Saved Addresses** — tap to select; edit/delete actions
   - **Recent** (last 5 delivery orders) — tap to select; dismiss action
   - **Add new address** button → opens `AddressSelector` form inline
3. On selection → pre-fills all delivery fields in the parent form
4. Can also be opened from a "Manage Addresses" page in Profile

### Props

```typescript
interface AddressPickerProps {
  onSelect: (address: DeliveryAddress) => void;
  onClose: () => void;
}
```

---

## Affected Sub-Apps

### 1. Food Delivery — `CartPage.tsx`
**Change:** Replace the current inline `AddressSelector` + street + coords fields with a single "Select Address" button that opens `AddressPicker`. Coordinates still auto-fill from barangay; user can still adjust manually after picking.

**Auto-save on order:** After a successful order, the delivery address is stored automatically as a recent address (no action needed — derived from orders table).

### 2. Profile Page — `ProfilePage.tsx`
**Change:** Add an "Addresses" card section between Account Info and KYC section:
- Shows home address (from KYC) as read-only
- Lists saved addresses with edit/delete
- "Add address" button

### 3. KYC Modal — `ProfilePage.tsx` (KycModal)
**Change:** After successful KYC submission, offer "Save as Home Address" — actually automatic since `home` is always derived from `kyc_data`.

### 4. Tickets Sub-App
**No change needed** — tickets checkout has no address input.

### 5. Merchant / Organizer Sub-Apps
**No change needed** — they use restaurant-side addresses, not customer delivery addresses.

---

## `addressApi.ts` additions

```typescript
export interface SavedAddress {
  id: string;
  label: string;
  street: string;
  region_psgc: string;
  province_psgc: string;
  city_psgc: string;
  barangay_psgc: string;
  latitude: number | null;
  longitude: number | null;
  notes: string | null;
  is_default: boolean;
}

export interface HomeAddress {
  label: "Home";
  street: string;
  region_psgc: string | null;
  province_psgc: string | null;
  city_psgc: string | null;
  barangay_psgc: string | null;
  latitude: null;
  longitude: null;
  notes: null;
}

export interface RecentAddress {
  order_id: string;
  used_at: string;
  street: string;
  region_psgc: string;
  province_psgc: string;
  city_psgc: string;
  barangay_psgc: string;
  latitude: number;
  longitude: number;
  notes?: string;
}

// GET /user-addresses
export function getSavedAddresses(): Promise<{
  home: HomeAddress | null;
  saved: SavedAddress[];
  recent: RecentAddress[];
}>

// POST /user-addresses
export function createAddress(p: Omit<SavedAddress, "id" | "is_default">): Promise<{ address: SavedAddress }>

// PUT /user-addresses  (body: { id, ...fields })
export function updateAddress(p: { id: string } & Partial<Omit<SavedAddress, "id">>): Promise<{ address: SavedAddress }>

// DELETE /user-addresses  (body: { id })
export function deleteAddress(id: string): Promise<{ success: boolean }>
```

---

## Open Questions for You

1. **Recent addresses limit** — how many recent delivery addresses should be shown? (Suggested: last 5 unique barangay+street combos)

2. **Home address behavior** — KYC stores `address` as a free-text field plus optional PSGC codes. If PSGC codes are missing (KYC submitted before PSGC was mandatory), should the home address still show up but without auto-fill capability? Or hide it if PSGC codes are absent?

3. **Default address** — should one saved address be markable as "Default" (auto-pre-filled when CartPage loads, without needing to open the picker)?

4. **Can the home address be copied to a saved address?** — e.g. user wants to save a variant of their home address as "Home (Office side entrance)".

5. **Coordinate requirement** — food orders currently require `latitude`/`longitude` but they're optional on `user_addresses`. For food delivery, coordinates are derived from the selected barangay (from PSGC data). Should saved addresses store coordinates, or always re-derive them at order time from the barangay's PSGC lat/lng?

6. **Manage Addresses page** — should this be a dedicated `/profile/addresses` page, or an in-profile bottom sheet?

7. **Partner application address** — the partner apply modal also uses `AddressSelector` for merchant/errand runner. Should saved addresses also auto-fill there?
