# Byahe365 Sub-App Session Compatibility Plan

This document tracks changes required in each sub-app project
as a direct result of Gateway changes described in session_plan.md.

Update this file whenever session_plan.md is modified or a phase is completed.

---

## Sub-Apps in Scope

| Sub-App | Supabase Project | Env Var |
|---|---|---|
| Food | ztzqepzshdulmmeoknng | VITE_FOOD_API |
| Tickets | lxbtrrbtymzzkqtxygef | VITE_TICKETS_API |

---

## What Changes in the Gateway JWT

After Phase 1 is complete, every JWT issued by the Gateway will include:

New claim: `sid` (string UUID)

All other existing claims are unchanged:
- sub
- byahe_id
- email
- name
- roles
- iss
- iat
- exp

The `sid` claim is additional. It does not break existing JWT parsing in sub-apps
because sub-apps do not validate unknown claims — they only verify the HMAC
signature and extract the claims they care about.

---

## Sub-App Responsibilities (Unchanged)

Sub-apps are responsible for:
- Verifying the JWT signature using BYAHE_JWT_SECRET.
- Extracting user identity (sub, byahe_id, roles).
- Performing business logic and CRUD.

Sub-apps are NOT responsible for:
- Validating session_id against any database.
- Creating sessions.
- Invalidating sessions.
- Any authentication state management.

Session enforcement is the Gateway's exclusive responsibility.

---

## Food Backend — Required Changes

### Immediate (Phase 1 Gateway deploy)

None. The Food backend will continue to work without modification.
The `sid` claim in the JWT is ignored by Food functions because they
only extract the claims they use (sub, roles, byahe_id).

### 401 Handling Behavior

When the Gateway frontend detects a session eviction (401 with
"Another session is active"), it redirects to login before any
Food API call would be made with the invalid token.
No change needed in Food edge functions.

### Future Recommendation (not blocking Phase 1)

Food functions contain duplicated verifyJwt implementations.
When refactored, create `supabase/food-backend/functions/_shared/auth.ts`
with JWT signature verification ONLY — no session validation needed.

Files to update when this refactor occurs:
- supabase/food-backend/functions/restaurant-list/index.ts
- supabase/food-backend/functions/restaurant-detail/index.ts
- supabase/food-backend/functions/order-create/index.ts
- supabase/food-backend/functions/order-list/index.ts
- supabase/food-backend/functions/order-detail/index.ts
- supabase/food-backend/functions/order-cancel/index.ts
- supabase/food-backend/functions/merchant-restaurant/index.ts
- supabase/food-backend/functions/merchant-setup/index.ts
- supabase/food-backend/functions/merchant-orders/index.ts
- supabase/food-backend/functions/merchant-order-status/index.ts
- supabase/food-backend/functions/menu-category-save/index.ts
- supabase/food-backend/functions/menu-item-save/index.ts
- supabase/food-backend/functions/menu-item-toggle/index.ts

---

## Tickets Backend — Required Changes

### Immediate (Phase 1 Gateway deploy)

None. Same reasoning as Food. The `sid` claim is new but ignored.

### Future Recommendation (not blocking Phase 1)

Same refactor as Food backend — create a `_shared/auth.ts` for JWT
signature verification only (no session validation).

---

## BYAHE_JWT_SECRET Dependency

Both sub-apps share the same BYAHE_JWT_SECRET as the Gateway.
This secret must remain identical across all three Supabase projects.

If the secret is rotated:
1. Update Gateway Supabase secret first.
2. Update Food Supabase secret.
3. Update Tickets Supabase secret.
4. All active users will be logged out (expected).
5. New logins will receive tokens signed with the new secret.

---

## Compatibility Matrix

| Change | Food Backend | Tickets Backend | Action Required |
|---|---|---|---|
| New `sid` claim in JWT | No impact | No impact | None |
| JWT expiry grace removed | No impact | No impact | None |
| user_sessions table created | No impact | No impact | None |
| auth-logout endpoint added | No impact | No impact | None |
| 401 session message on frontend | No impact | No impact | None |
| BYAHE_JWT_SECRET rotated (future) | Secret update needed | Secret update needed | Coordinate deploy |

---

## Status Tracking

| Phase | Gateway Status | Food Status | Tickets Status |
|---|---|---|---|
| Phase 1 DB + Shared modules | ✅ Completed | N/A | N/A |
| Phase 2 Auth functions | ✅ Completed | N/A | N/A |
| Phase 3 Core functions | ✅ Completed | N/A | N/A |
| Phase 4 Frontend | ✅ Completed | N/A | N/A |
| Future: Sub-app shared auth | N/A | Pending (not blocking) | Pending (not blocking) |
