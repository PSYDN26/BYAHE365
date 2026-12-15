---
tags: [architecture]
---
# Packages

Check each version on pub.dev in [[Phase 0 - Setup]]. Use the newest stable version.

| Need | Package | Note |
|---|---|---|
| State | `flutter_riverpod` | One provider per feature. |
| Routes | `go_router` | Redirect by role after login. |
| HTTP | `dio` | Add an interceptor for the JWT and 401 refresh. |
| Models | `freezed`, `json_serializable` | Code generation. |
| Secure storage | `flutter_secure_storage` | JWT and refresh token. |
| Map | `flutter_map` + OpenStreetMap tiles | Same as Leaflet today. |
| Routes on map | OSRM | Same server as today. |
| GPS | `geolocator` | Rider and customer pin. |
| Background GPS | `flutter_background_service` or similar | Rider only. Check store rules. |
| Push | `firebase_messaging` | Android, iOS and web. |
| Local alert | `flutter_local_notifications` | Sound and high-priority channel. |
| Sound (web) | `audioplayers` | Merchant new-order sound loop. |
| QR show | `qr_flutter` | My tickets. |
| QR scan | `mobile_scanner` | Organizer scanner. |
| Images | `image_picker` | KYC and menu photos. |
| Tables (web) | `data_table_2` | Admin lists. |
