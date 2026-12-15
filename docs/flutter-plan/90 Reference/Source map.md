---
tags: [reference]
---
# Source map

Old code: `C:\Users\PSYDN\Downloads\project-bolt-sb1-wrr6uecy (1)\project` (Bolt.new export, React).

| Old React folder | New Flutter place |
|---|---|
| `src/pages/` (customer) | `apps/mobile/lib/features/{home,food,tickets,profile,notifications}` |
| `src/pages/rider/` | `apps/mobile/lib/features/rider` |
| `src/organizer/OrganizerScannerPage.tsx` | `apps/mobile/lib/features/scanner` |
| `src/organizer/` (other) | `apps/web/lib/features/organizer` |
| `src/merchant/` | `apps/web/lib/features/merchant` |
| `src/admin/` | `apps/web/lib/features/admin` |
| `src/lib/api.ts` | `packages/byahe_core/lib/api/core_api.dart` |
| `src/lib/foodApi.ts`, `riderApi.ts` | `packages/byahe_core/lib/api/food_api.dart` |
| `src/lib/ticketsApi.ts` | `packages/byahe_core/lib/api/tickets_api.dart` |
| `src/lib/AuthContext.tsx`, `auth.ts` | `packages/byahe_core/lib/auth/` |
| `src/components/AddressPicker.tsx`, `AddressSelector.tsx` | `packages/byahe_ui/lib/address/` |
| `src/components/DeliveryMap.tsx` | `packages/byahe_ui/lib/map/` |
| `src/components/SlaTimeline.tsx` | `packages/byahe_ui/lib/order/` |
| `supabase/` | `supabase/` (copy) |

## Old docs that are still useful
- `ARCHITECTUREV3.md` — feature list per module.
- `setup_subapp.md` — JWT and sub-app rules.
- `rider_assignment_plan.md`, `plan_pool_as_primary.md` — rider flow.
- `geofencing_setup.md`, `psgc_setup.md` — addresses.
- `osrm_leaflet_plan.md` — map and routes.
