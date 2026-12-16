---
tags: [users]
---
# Users and apps

Each account has one role. See [[Accounts and roles]].

| Role (code name) | App | What the user does | In MVP |
|---|---|---|---|
| Customer (`customer`) | Mobile | Orders food. Buys tickets. Tracks orders. Gets alerts. | Yes |
| Delivery rider (`delivery_rider`) | Mobile | Goes online. Takes orders from the pool. Delivers. | Yes |
| Event organizer (`event_organizer`) | Web + Mobile scanner | Makes events on the web. Scans tickets at the door on the phone. | No — next sprint ([[01 Decisions]] D11) |
| Merchant (`merchant`) | Web | Manages the restaurant, menu and orders. | Yes |
| Super admin (`super_admin`) | Web | Full control: users, KYC, roles, partner applications. | Yes |
| Admin manager (`admin_manager`) | Web | Daily operations: live orders, riders. | Yes |
| Admin executive (`admin_executive`) | Web | Same as admin manager. Permissions decide the details. | Yes |
| LGU partner (`lgu_partner`) | Web | Tourism reports. | No (Could) |
| TNVS driver (`tnvs_driver`) | Mobile | Rides. | No (later) |
| Errand runner (`errand_runner`) | Mobile | Errands. | No (later) |
| Tour operator (`tour_operator`) | Web | Tours. | No (later) |
| Car rental provider (`car_rental_provider`) | Web | Rentals. | No (later) |
| Activity provider (`activity_provider`) | Web | Activities. | No (later) |

## Mobile apps (decision D15 pending)
Suggested: two apps from one code base.
- **Byahe365** — customer only. Small. No background location.
- **Byahe365 Partner** — delivery rider now. Later: TNVS driver, errand runner, organizer scanner.

## Login rule
- Byahe365 accepts only `customer`. Byahe365 Partner accepts only partner roles (now `delivery_rider`).
- The web app accepts only `merchant` and the admin roles (and `event_organizer` when tickets start).
- A wrong role sees one clear message: "This account is for the web app" (or the mobile app).
