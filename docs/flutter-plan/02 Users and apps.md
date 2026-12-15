---
tags: [users]
---
# Users and apps

Each account has one role. See [[Accounts and roles]].

| Role (code name) | App | What the user does | In MVP |
|---|---|---|---|
| Customer (`customer`) | Mobile | Orders food. Buys tickets. Tracks orders. Gets alerts. | Yes |
| Delivery rider (`delivery_rider`) | Mobile | Goes online. Takes orders from the pool. Delivers. | Yes |
| Event organizer (`event_organizer`) | Web + Mobile scanner | Makes events on the web. Scans tickets at the door on the phone. | Yes |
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

## Login rule
- The mobile app accepts only `customer`, `delivery_rider` and `event_organizer`.
- The web app accepts only `merchant`, `event_organizer` and the admin roles.
- A wrong role sees one clear message: "This account is for the web app" (or the mobile app).
