# Byahe365 MVP prototype (Flutter)

Clickable UI prototype with sample data. No backend yet.

| Part | What it shows |
|---|---|
| Byahe365 (customer) | Login, home, Food, Express (parcel booking), Pasalubong (souvenir shops), cart, road-route fee, tracking on hex map, inbox, KYC, addresses, help, delete account. No "coming soon" screens (App Store / Play rule) |
| Byahe365 Partner (rider) | Location notice, online switch, loud new-order alert, pool, route confirm, hex tracking with off-route warning, cash collect, history |
| Merchant portal (web) | New-order alert with sound, order board, menu, restaurant, dashboard |
| Admin portal (web) | Dashboard, **Homepage editor** (hero photos, deals, featured food: manual or automatic suggestions), live hex map, late-order alert, KYC, applications, riders, permissions |

## Run
```
flutter pub get
flutter run -d chrome          # all four prototypes from one launcher
flutter run -d <android-id>    # on a phone
flutter run --dart-define=OSM_TILES=true   # real OpenStreetMap tiles instead of the sample map
```
Built with Flutter 3.50.3 (Dart 3.14), Material via `material_ui`.

## Key files
- `lib/geo/geo.dart` — hex grid (same cell size as H3 res 9), corridor, off-route check. Replace with the `h3` package when wiring the backend.
- `lib/geo/roads.dart` — sample road network + router (stand-in for OSRM) and `FareConfig` (the one place for the fee formula). `routes()` returns the cheapest route (shortest road km) first, and every fee uses it.
- `lib/core/theme.dart` — brand color tokens.
- `lib/data/home_content.dart` — what the customer home shows, edited in Admin → Homepage, and `suggest()`: ranks food places per customer from previous orders, recommendations, road distance and reviews (weights set by admin).
