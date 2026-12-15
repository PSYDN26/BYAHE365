---
tags: [web, admin]
role: super_admin, admin_manager, admin_executive
---
# Admin portal

Roles: `super_admin`, `admin_manager`, `admin_executive`. App: web.
The permissions table decides which menu items each admin sees.

## Side menu and screens
| Screen | What it does | Old React file |
|---|---|---|
| Dashboard | Counts: users, pending KYC, live orders, late orders. | `admin/AdminDashboard.tsx` |
| Users | Search users. Open KYC. Approve or reject. | `admin/AdminUsersPage.tsx` |
| Applications | Rider, merchant, organizer applications. Approve or reject. | `admin/AdminApplicationsPage.tsx` |
| Permissions | Role and permission matrix. Super admin only. | `admin/AdminPermissionsPage.tsx` |
| Live orders | All active food orders. Late orders in red. Auto refresh. | `admin/AdminLiveOrdersPage.tsx` |
| Riders | Riders, status, city. | `admin/AdminRidersPage.tsx` |
| Assignments | Assign or reassign a rider by hand. | `admin/AdminAssignmentsPage.tsx` |
| Organizations | Should. | `admin/AdminOrgsPage.tsx` |
| Audit log | Should. | `admin/AdminAuditPage.tsx` |

## Not moved
Pitch decks and the architecture explorer stay in the old React app.

## Alerts
Late-order alert with sound on Live orders. See [[Alerts and notifications]].
