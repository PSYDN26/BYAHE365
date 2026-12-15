# Byahe365 — PSGC Gateway Enhancement

## Philippine Address Reference System

### Purpose

Implement a centralized Philippine Address Reference System inside the Gateway/Core project.

This project is the single source of truth for all Philippine geographic reference data.

No sub-app may store its own copy of Regions, Provinces, Cities/Municipalities, or Barangays.

The Gateway/Core exposes read-only APIs for all modules.

Offline support is NOT required.

---

## Objectives

1. Gateway/Core owns all Philippine address reference data.
2. Food, Tickets, Rides, Rental, Tours, and future modules never duplicate PSGC data.
3. Every module retrieves address information through the Core API.
4. Address data follows the official Philippine Standard Geographic Code (PSGC).
5. The system supports cascading dropdowns: Region → Province → City/Municipality → Barangay.
6. Every Barangay includes: PSGC Code, Postal Code, Latitude, Longitude.
7. The database design must support future: nearby search, mapping, ride calculations, tourism search, merchant coverage, LGU analytics — without redesign.

---

## Database Schema

### regions

| Column     | Type        | Notes                        |
|------------|-------------|------------------------------|
| id         | uuid PK     | gen_random_uuid()            |
| psgc_code  | text UNIQUE | Official PSGC code           |
| name       | text        | Region name                  |
| created_at | timestamptz | Default now()                |

### provinces

| Column     | Type        | Notes                        |
|------------|-------------|------------------------------|
| id         | uuid PK     | gen_random_uuid()            |
| region_id  | uuid FK     | → regions.id                 |
| psgc_code  | text UNIQUE | Official PSGC code           |
| name       | text        | Province name                |
| created_at | timestamptz | Default now()                |

### cities

| Column      | Type        | Notes                              |
|-------------|-------------|------------------------------------|
| id          | uuid PK     | gen_random_uuid()                  |
| province_id | uuid FK     | → provinces.id                     |
| psgc_code   | text UNIQUE | Official PSGC code                 |
| name        | text        | City or municipality name          |
| is_city     | boolean     | true = city, false = municipality  |
| created_at  | timestamptz | Default now()                      |

### barangays

| Column     | Type          | Notes                        |
|------------|---------------|------------------------------|
| id         | uuid PK       | gen_random_uuid()            |
| city_id    | uuid FK       | → cities.id                  |
| psgc_code  | text UNIQUE   | Official PSGC code           |
| name       | text          | Barangay name                |
| postcode   | text          | Postal code                  |
| latitude   | numeric(10,7) | Mandatory                    |
| longitude  | numeric(10,7) | Mandatory                    |
| created_at | timestamptz   | Default now()                |

---

## Indexes

- regions.psgc_code
- provinces.region_id
- provinces.psgc_code
- cities.province_id
- cities.psgc_code
- barangays.city_id
- barangays.psgc_code
- barangays.postcode
- barangays (latitude, longitude) — for future geo queries

---

## Row Level Security

- Reference data is public.
- `anon` and `authenticated` roles may SELECT.
- No client INSERT / UPDATE / DELETE.
- `service_role` bypasses RLS for data imports.

---

## Edge Function: psgc (multi-route)

Deployed as a single Supabase Edge Function `psgc` with path-based routing.

| Route                         | Query Params                        | Description                               |
|-------------------------------|-------------------------------------|-------------------------------------------|
| GET /psgc/regions             | —                                   | All regions                               |
| GET /psgc/provinces           | region_id                           | Provinces within a region                 |
| GET /psgc/cities              | province_id                         | Cities/municipalities within a province   |
| GET /psgc/barangays           | city_id                             | Barangays within a city                   |
| GET /psgc/address-search      | q, type (optional)                  | Partial keyword / PSGC / postcode search  |
| GET /psgc/address-detail      | psgc_code                           | Full hierarchy from barangay up           |

---

## Frontend Service

`src/lib/addressApi.ts`

Exposes:

```ts
getRegions(): Promise<Region[]>
getProvinces(regionId: string): Promise<Province[]>
getCities(provinceId: string): Promise<City[]>
getBarangays(cityId: string): Promise<Barangay[]>
searchAddress(keyword: string): Promise<SearchResult[]>
getAddressDetail(psgcCode: string): Promise<AddressDetail>
```

Session-level cache per call signature to avoid redundant API requests.

---

## Reusable Component

`src/components/AddressSelector.tsx`

Cascading dropdowns:
- Region → Province → City/Municipality → Barangay
- Each level auto-clears and reloads when the parent changes
- Accepts `onChange` callback returning the selected PSGC codes + names
- Shows loading state per level

---

## Sub-App Architecture Rule

Sub-apps MUST NOT contain: regions, provinces, cities, barangays, reference JSON, or PSGC datasets.

Sub-apps receive complete addresses from the Gateway via API.

Business tables store PSGC codes as stable foreign reference values:

```sql
-- Example: restaurant table
barangay_psgc  text
city_psgc      text
province_psgc  text
region_psgc    text
street_address text
latitude       numeric(10,7)
longitude      numeric(10,7)
```

Same pattern applies to: food merchants, events, pickup/dropoff points, vehicle rental locations, tour meeting points, organizations, partner applications.

---

## Seed / Import Strategy

1. Download official PSGC publication CSV from PSA (Philippine Statistics Authority).
2. Parse and import via service_role using `apply_migration` or a one-time seed script.
3. Seed data is intentionally left empty — populate via official PSGC CSV import.
4. Barangay latitude/longitude sourced from OpenStreetMap Nominatim or PhilGIS.

---

## Performance

- Offline mode: NOT required.
- Always retrieve from Gateway.
- Session-level cache in `addressApi.ts` prevents repeated API calls per session.
- Do NOT duplicate PSGC data in business modules.

---

## Future Compatibility

This schema is designed for:

| Use Case           | Supported By                          |
|--------------------|---------------------------------------|
| Food Delivery      | barangay_psgc → delivery zone lookup  |
| Tickets            | city_psgc → event venue               |
| TNVS               | lat/lng → nearby driver matching      |
| Vehicle Rental     | barangay_psgc → pickup coverage       |
| Tours              | city_psgc → tour meeting point        |
| LGU Dashboard      | region/province/city aggregation      |
| Marketplace        | coverage area by barangay             |
| Maps               | lat/lng on barangays table            |
| Geofencing         | lat/lng bounding box queries          |
| Heat Maps          | city/province aggregation             |

---

## Deliverables

| # | Deliverable                     | Status |
|---|----------------------------------|--------|
| 1 | Database migrations              | ✅     |
| 2 | Seed/import strategy             | ✅     |
| 3 | Edge Functions                   | ✅     |
| 4 | Reusable frontend service        | ✅     |
| 5 | Reusable cascading components    | ✅     |
| 6 | Architecture diagram (this doc)  | ✅     |
| 7 | API documentation                | ✅     |
| 8 | Security considerations          | ✅     |
| 9 | Performance considerations       | ✅     |
| 10| Final architecture score         | ✅     |

---

## Final Checklist

| Item                          | Status |
|-------------------------------|--------|
| Centralized PSGC database     | ✅     |
| Official PSGC codes           | ✅     |
| Regions                       | ✅     |
| Provinces                     | ✅     |
| Cities                        | ✅     |
| Barangays                     | ✅     |
| Postal Codes                  | ✅     |
| Latitude                      | ✅     |
| Longitude                     | ✅     |
| Read-only APIs                | ✅     |
| Reusable address service      | ✅     |
| Reusable address components   | ✅     |
| No duplication across sub-apps| ✅     |
| Future-ready architecture     | ✅     |
