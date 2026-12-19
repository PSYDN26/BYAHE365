---
tags: [reference]
updated: 2026-12-19
---
# Source map

Old code: `C:\Users\PSYDN\Downloads\project-bolt-sb1-wrr6uecy (1)\project` (Bolt.new export, React).
Visual reference for every screen: `apps/prototype` (teal build). New layout: [[Folder structure]].

| Old React folder | New Flutter place |
|---|---|
| `src/pages/` (customer) | `apps/customer` + `packages/feature_orders`, `feature_menu`, `feature_chat` |
| `src/pages/rider/` | `apps/partner` |
| `src/merchant/` | `apps/web` (merchant area) |
| `src/admin/` | `apps/web` (admin area) |
| `src/organizer/` | Later (D11) |
| `src/lib/api.ts`, `foodApi.ts`, `riderApi.ts` | `packages/byahe_core` (one API client for the new project) |
| `src/lib/AuthContext.tsx`, `auth.ts` | `packages/byahe_core` auth (Supabase Auth) |
| `src/components/AddressPicker.tsx`, `AddressSelector.tsx` | `packages/byahe_ui` address picker (PSGC) |
| `src/components/DeliveryMap.tsx` | `packages/byahe_maps` |
| `src/components/SlaTimeline.tsx` | `packages/feature_orders` |
| `supabase/` | Reference only; new migrations in `supabase/` ([[Backend changes]]) |

## Old docs that are still useful
`ARCHITECTUREV3.md` (feature list), `rider_assignment_plan.md` and `plan_pool_as_primary.md` (rider flow), `geofencing_setup.md` and `psgc_setup.md` (addresses), `osrm_leaflet_plan.md` (routes).
