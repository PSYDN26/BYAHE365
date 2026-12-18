# Byahe365 MVP prototype (Flutter)

Clickable UI prototype with sample data. No backend yet.

| Part | What it shows |
|---|---|
| Byahe365 (customer) | Login, home, Food, Express (parcel booking), Pasalubong (souvenir shops), cart, road-route fee, tracking on hex map, inbox, KYC, addresses, help, delete account. No "coming soon" screens (App Store / Play rule) |
| Byahe365 Partner (rider) | Location notice, online switch, loud new-order alert, pool, route confirm, hex tracking with off-route warning, cash collect, history |
| Merchant portal (web) | Pick a mode per device: POS split screen (order monitor + work area), FOH phone (chat, calls, deposit checks) or Phone only (quiet new-order strip). Store categories, large-order deposit + QR, menu, dashboard |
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
- `lib/data/chat.dart` + `lib/widgets/chat_ui.dart` — customer/rider chat and in-app voice call per order (numbers hidden). Open only while a rider is on the order (assigned / picked up); closes on delivery or cancel. After that the chat is read-only and either side can Report; reports carry a copy of the conversation and show in Admin → Reports. The call is simulated: production needs a masked-number or VoIP service (e.g. Twilio Proxy, Agora) and a chat backend.
- `lib/core/theme.dart` — brand color tokens.
- `lib/data/home_content.dart` — what the customer home shows, edited in Admin → Homepage, and `suggest()`: ranks food places per customer from previous orders, recommendations, road distance and reviews (weights set by admin).
