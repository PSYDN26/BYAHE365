# Byahe365 Sub-App Architecture Standard
## New Sub-App Setup & Gateway Sync Guide — v3

This is the single canonical reference for:
- Creating a new Byahe365 business sub-app from scratch
- Syncing an existing sub-app after Gateway changes

Read this file in full before making any changes to auth, fetch patterns, or JWT
handling in any sub-app project.

---

## Platform Architecture Overview

Byahe365 has three Supabase projects:

| Project | ID | Role |
|---|---|---|
| Gateway Core | tzlrrhhgexpeiqqhawxy | Auth, identity, sessions, RBAC |
| Food | ztzqepzshdulmmeoknng | Food ordering sub-app |
| Tickets | lxbtrrbtymzzkqtxygef | Event ticketing sub-app |

**The Gateway is the ONLY authentication authority.**

- All login, registration, logout, and session management happen on the Gateway.
- Sub-apps are stateless — they verify JWT signatures and run business logic only.
- Sub-apps never create sessions, never invalidate sessions, never query `user_sessions`.
- The Gateway's `user_sessions` table is in the Gateway Core Supabase project and is
  inaccessible from Food or Tickets projects.

Frontend env vars:
```
VITE_SUPABASE_URL    — Gateway Core URL
VITE_FOOD_API       — Food backend base URL  (https://ztzqepzshdulmmeoknng.supabase.co/functions/v1)
VITE_TICKETS_API    — Tickets backend base URL (https://lxbtrrbtymzzkqtxygef.supabase.co/functions/v1)
```

---

## What a Sub-App Owns vs What It Never Touches

| Owns | Never Touches |
|---|---|
| Business-domain database schema | Authentication (login, register, logout) |
| Edge Functions exposing a REST API | JWT generation or refresh |
| Business logic, CRUD | Session creation or deactivation |
| Provider/operator-facing APIs | `user_sessions` table or any reference to it |
| Role checks inside function code | User identity, profiles, roles, KYC |
| Own domain RLS (service role policy) | Core admin endpoints |

---

## JWT Specification

Every token issued by the Gateway contains these claims:

```typescript
{
  sub: string;       // user UUID (Gateway Core users.id)
  sid: string;       // session UUID — extract but NEVER validate against a table
  byahe_id: string;  // human-readable ID e.g. "BY-123456"
  email: string;
  name: string;      // display_name from profiles
  roles: string[];   // e.g. ["customer", "merchant"]
  iss: string;       // always "byahe365-core"
  iat: number;       // issued at (Unix seconds)
  exp: number;       // expires at (Unix seconds, 7 days from login)
}
```

Algorithm: **HMAC-SHA256**
Secret: `BYAHE_JWT_SECRET` — must be identical across all three Supabase projects.
Expiry: 7 days from issuance. No grace period after expiry.

**`sid` rule:** Sub-apps extract `sid` onto the `AuthUser` object for logging or
tracing purposes only. They must never validate it against any database table.
Session enforcement is the Gateway's exclusive responsibility.

---

## Required Env Vars in Every Sub-App Supabase Project

| Variable | Source | Notes |
|---|---|---|
| `SUPABASE_URL` | Auto-provisioned | This project's URL |
| `SUPABASE_SERVICE_ROLE_KEY` | Auto-provisioned | This project's service role |
| `BYAHE_JWT_SECRET` | **Set manually** | Must match Gateway Core exactly |
| `BYAHE_JWT_ISSUER` | **Set manually** | Set to `byahe365-core` |

If `BYAHE_JWT_SECRET` differs between projects, JWT verification will fail with
signature errors for all requests. This is the most common integration mistake.

---

## Standard Project Structure

```
supabase/
├── functions/
│   ├── _shared/
│   │   ├── auth.ts          ← JWT verification (HMAC-SHA256, Web Crypto)
│   │   ├── cors.ts          ← CORS headers constant
│   │   ├── errors.ts        ← Catch-all error handler
│   │   ├── logger.ts        ← Structured JSON logger
│   │   ├── responses.ts     ← HTTP response helpers
│   │   └── validation.ts    ← Input validation utilities
│   ├── <function-name>/
│   │   └── index.ts
│   └── ...
└── migrations/
    └── <timestamp>_<description>.sql
```

---

## Step 1 — Create All _shared Modules

Create all six files below before writing any edge function. Edge functions import
only from `../_shared/` — they never contain inline JWT code, inline CORS headers,
or inline response constructors.

### `supabase/functions/_shared/cors.ts`

```typescript
export const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey",
};
```

---

### `supabase/functions/_shared/auth.ts`

```typescript
export interface AuthUser {
  sub: string;
  byahe_id: string;
  roles: string[];
  sid: string | null;
  exp: number;
  iat: number;
  iss: string | null;
}

function base64UrlDecode(str: string): Uint8Array {
  const base64 = str.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4);
  const binary = atob(padded);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

/**
 * Verifies a Byahe365 JWT using HMAC-SHA256 (Web Crypto API).
 * Returns a typed AuthUser on success, null on any failure.
 * Does NOT validate sid — session enforcement belongs to Core only.
 */
export async function verifyJwt(token: string): Promise<AuthUser | null> {
  try {
    const secret = Deno.env.get("BYAHE_JWT_SECRET");
    if (!secret) {
      console.error("[auth] BYAHE_JWT_SECRET is not set");
      return null;
    }

    const parts = token.split(".");
    if (parts.length !== 3) return null;

    const [headerB64, payloadB64, sigB64] = parts;
    const encoder = new TextEncoder();

    const key = await crypto.subtle.importKey(
      "raw",
      encoder.encode(secret),
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["verify"],
    );

    const valid = await crypto.subtle.verify(
      "HMAC",
      key,
      base64UrlDecode(sigB64),
      encoder.encode(`${headerB64}.${payloadB64}`),
    );
    if (!valid) return null;

    const payload = JSON.parse(
      new TextDecoder().decode(base64UrlDecode(payloadB64)),
    ) as Record<string, unknown>;

    const now = Math.floor(Date.now() / 1000);
    if (typeof payload.exp === "number" && payload.exp < now) return null;

    const expectedIss = Deno.env.get("BYAHE_JWT_ISSUER");
    if (expectedIss && payload.iss !== expectedIss) return null;

    if (!payload.byahe_id) return null;

    return {
      sub: (payload.sub as string) ?? (payload.byahe_id as string),
      byahe_id: payload.byahe_id as string,
      roles: Array.isArray(payload.roles) ? (payload.roles as string[]) : [],
      sid: (payload.sid as string | undefined) ?? null,
      exp: (payload.exp as number) ?? 0,
      iat: (payload.iat as number) ?? 0,
      iss: (payload.iss as string | undefined) ?? null,
    };
  } catch {
    return null;
  }
}

export function hasRole(user: AuthUser, role: string): boolean {
  return user.roles.includes(role);
}

export function extractToken(req: Request): string {
  return (req.headers.get("Authorization") ?? "").replace("Bearer ", "").trim();
}
```

**Note on existing Food functions:** The Food backend currently uses
`https://deno.land/x/djwt@v3.0.0/mod.ts` for JWT verification. This is legacy.
New functions in existing sub-apps and all new sub-apps must use the `crypto.subtle`
pattern above. Migrating old Food functions to the shared module is tracked in
`priority_2.md`.

---

### `supabase/functions/_shared/responses.ts`

```typescript
import { corsHeaders } from "./cors.ts";

export function handleOptions(): Response {
  return new Response(null, { status: 200, headers: corsHeaders });
}

export function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

export function errorResponse(message: string, status: number): Response {
  return new Response(JSON.stringify({ error: message }), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

export const unauthorized = (message = "Unauthorized") => errorResponse(message, 401);
export const forbidden    = (message = "Forbidden")     => errorResponse(message, 403);
export const notFound     = (message = "Not found")     => errorResponse(message, 404);
export const badRequest   = (message: string)           => errorResponse(message, 400);
```

---

### `supabase/functions/_shared/errors.ts`

```typescript
import { errorResponse } from "./responses.ts";
import { logger } from "./logger.ts";

export function toErrorResponse(err: unknown): Response {
  const message = err instanceof Error ? err.message : String(err);
  logger.error("Unhandled error", { error: message });
  return errorResponse(message, 500);
}
```

---

### `supabase/functions/_shared/logger.ts`

```typescript
type LogLevel = "info" | "warn" | "error";

function log(level: LogLevel, msg: string, ctx?: Record<string, unknown>): void {
  const entry: Record<string, unknown> = { level, msg, ts: new Date().toISOString() };
  if (ctx) Object.assign(entry, ctx);
  if (level === "error") {
    console.error(JSON.stringify(entry));
  } else {
    console.log(JSON.stringify(entry));
  }
}

export const logger = {
  info:  (msg: string, ctx?: Record<string, unknown>) => log("info",  msg, ctx),
  warn:  (msg: string, ctx?: Record<string, unknown>) => log("warn",  msg, ctx),
  error: (msg: string, ctx?: Record<string, unknown>) => log("error", msg, ctx),
};
```

---

### `supabase/functions/_shared/validation.ts`

```typescript
export function requireString(value: unknown, name: string): string {
  if (typeof value !== "string" || !value.trim()) throw new Error(`${name} is required`);
  return value;
}

export function requirePositiveNumber(value: unknown, name: string): number {
  const n = Number(value);
  if (isNaN(n) || n <= 0) throw new Error(`${name} must be a positive number`);
  return n;
}

export function requireArray(value: unknown, name: string): unknown[] {
  if (!Array.isArray(value) || value.length === 0) throw new Error(`${name} must be a non-empty array`);
  return value;
}

export function parseIntParam(value: string | null, fallback: number): number {
  if (!value) return fallback;
  const n = parseInt(value, 10);
  return isNaN(n) ? fallback : n;
}
```

---

## Step 2 — Write the Database Migration

Create `supabase/migrations/<timestamp>_create_<domain>_tables.sql`.

Rules:
- RLS enabled on every table immediately after creation.
- One `service_role` policy per table — all access control lives in edge function code.
- Never use `auth.uid()` — identity comes from `byahe_id` in the JWT, not Supabase auth.
- Owner/customer columns use plain `text NOT NULL` named `owner_byahe_id` or
  `customer_byahe_id`. No FK to a local users mirror.

```sql
-- ─── <table_name> ─────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS <table_name> (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_byahe_id   text NOT NULL,
  -- domain columns here
  created_at       timestamptz DEFAULT now()
);

ALTER TABLE <table_name> ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "service_role_all_<table_name>" ON <table_name>;
CREATE POLICY "service_role_all_<table_name>" ON <table_name>
  FOR ALL TO service_role USING (true) WITH CHECK (true);
```

Apply using the `apply_migration` Supabase MCP tool. Never use the Supabase CLI.

---

## Step 3 — Write Edge Functions

### Standard function template (authenticated endpoint)

```typescript
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { verifyJwt, extractToken } from "../_shared/auth.ts";
import { handleOptions, json, unauthorized, badRequest } from "../_shared/responses.ts";
import { toErrorResponse } from "../_shared/errors.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return handleOptions();

  try {
    const user = await verifyJwt(extractToken(req));
    if (!user) return unauthorized();

    // business logic here

    return json({ result });
  } catch (err) {
    return toErrorResponse(err);
  }
});
```

### Role-gated function template (merchant / organizer routes)

```typescript
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { verifyJwt, extractToken, hasRole } from "../_shared/auth.ts";
import { handleOptions, json, unauthorized, forbidden, badRequest } from "../_shared/responses.ts";
import { toErrorResponse } from "../_shared/errors.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return handleOptions();

  try {
    const user = await verifyJwt(extractToken(req));
    if (!user) return unauthorized();
    if (!hasRole(user, "merchant")) return forbidden("Merchant role required");

    // business logic here

    return json({ result });
  } catch (err) {
    return toErrorResponse(err);
  }
});
```

### AuthUser fields

```typescript
user.byahe_id   // string — primary owner identifier, use for all data ownership checks
user.roles      // string[] — e.g. ["customer"], ["merchant"], ["event_organizer"]
user.sub        // string — JWT subject (same as byahe_id)
user.sid        // string | null — session ID from Core (expose only, never validate)
user.exp        // number — token expiry unix timestamp
user.iat        // number — token issued-at unix timestamp
user.iss        // string | null — token issuer
```

### Response helper reference

| Helper | Status | Use for |
|---|---|---|
| `json(data)` | 200 | Success |
| `json(data, 201)` | 201 | Created resource |
| `unauthorized()` | 401 | Missing or invalid JWT |
| `forbidden("msg")` | 403 | Valid JWT but wrong role or ownership |
| `notFound("msg")` | 404 | Resource not found |
| `badRequest("msg")` | 400 | Invalid input |
| `handleOptions()` | 200 | CORS preflight |
| `toErrorResponse(err)` | 500 | All catch blocks |

### Function classification

Every function must belong to exactly one category:

| Category | Description | Examples |
|---|---|---|
| **Customer API** | Read/query for end users | `restaurant-list`, `ticket-search` |
| **Transaction API** | Write operations by customers | `order-create`, `booking-checkout` |
| **Provider API** | Operator/merchant write operations | `merchant-setup`, `menu-item-save` |
| **Utility** | Internal sync / maintenance | Avoid in new sub-apps |

Never create functions in these categories — they belong in Gateway Core:
`auth-*`, profile management, role assignment, KYC, platform admin.

---

## Step 4 — Deploy

Deploy using the `deploy_edge_function` Supabase MCP tool.

Always set `verify_jwt: false`. JWT verification is handled inside each function
via `BYAHE_JWT_SECRET` — Supabase's built-in JWT verification is NOT used.

---

## Role Reference

Roles are embedded in the JWT `roles` array. Check them with `hasRole(user, role)`.

| Role | Who has it | Typical sub-app usage |
|---|---|---|
| `customer` | All registered users | Browse, order, book tickets |
| `merchant` | Approved food business owners | Access to `merchant-*` endpoints |
| `event_organizer` | Approved event hosts | Access to `organizer-*` endpoints |
| `admin_manager` | Internal staff | Read-only audit queries |
| `admin_executive` | Internal staff | Same as manager |
| `super_admin` | Platform owner | Full access everywhere |

Role assignment happens only on the Gateway (`assign-role`, `admin-review-application`).
Sub-apps must never assign or remove roles.

---

## Frontend API Client Pattern

The Gateway frontend calls sub-apps through dedicated API modules (`foodApi.ts`,
`ticketsApi.ts`). When creating a new sub-app, create `src/lib/<domain>Api.ts`
following this exact pattern.

```typescript
import { getToken, clearToken } from "./auth";

const SESSION_INVALID_CODE = "SESSION_INVALID"; // exported from src/lib/api.ts

const BASE = import.meta.env.VITE_<DOMAIN>_API as string;

async function req<T>(path: string, init: RequestInit = {}): Promise<T> {
  if (!BASE) throw new Error("<Domain> service not configured");
  const token = getToken();
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    ...(init.headers as Record<string, string>),
  };
  if (token) headers["Authorization"] = `Bearer ${token}`;

  const res = await fetch(`${BASE}/${path}`, { ...init, headers });

  if (res.status === 401) {
    const body = await res.json().catch(() => ({})) as { error?: string; code?: string };
    clearToken();
    if (body.code === SESSION_INVALID_CODE || body.error === "Another session is active") {
      window.location.href = "/login?reason=session";
    } else {
      window.location.href = "/login";
    }
    throw new Error(body.error || "Unauthorized");
  }

  const data = await res.json();
  if (!res.ok) throw new Error(data.error || `${res.status}`);
  return data as T;
}
```

Rules:
- Always get the token from `getToken()` — never pass tokens as props or query params.
- Always use the full 401 handler above — the `?reason=session` redirect is required.
- Never call `auth-refresh` from a sub-app API module. Token refresh is Gateway-only.
- Add `VITE_<DOMAIN>_API` to `.env` pointing to the sub-app's functions base URL.

---

## Gateway Sync Notice (2026-06-26 — Phase 1)

This section is for existing sub-apps that were running before the Gateway session
enforcement upgrade.

### What changed in the Gateway JWT

A new `sid` claim was added:

```
sid: string  (UUID — the active session ID)
```

All other claims are unchanged: `sub`, `byahe_id`, `email`, `name`, `roles`, `iss`, `iat`, `exp`.

### What you must NOT do

- Do NOT validate `sid` against any database table.
- Do NOT query `user_sessions` — it belongs to Gateway Core only.
- Do NOT add session creation or deactivation logic to sub-apps.

### Actions required NOW

None. The `sid` claim is additive. Existing JWT signature verification is unaffected.
The Food and Tickets backends were verified compatible on 2026-06-26 without modification.

### BYAHE_JWT_SECRET

The shared secret has NOT been rotated. All three projects still use the same value.
No action needed.

If the secret is ever rotated, the Gateway team will notify sub-app owners to update
the secret in their Supabase project environment variables simultaneously. See
`priority_2.md` for the full rotation procedure.

---

## Final Checklist — New Sub-App Ready for Gateway Integration

- [ ] All 6 `_shared/` modules exist and match this document
- [ ] No edge function contains inline `corsHeaders`
- [ ] No edge function contains an inline `verifyJwt` function
- [ ] No edge function contains inline `base64urlDecode`
- [ ] Every function imports only from `../_shared/`
- [ ] JWT verification uses `crypto.subtle` HMAC-SHA256 (not djwt)
- [ ] `BYAHE_JWT_SECRET` is set in this project's Supabase secrets
- [ ] `BYAHE_JWT_ISSUER` is set to `byahe365-core`
- [ ] `sid` claim is extracted onto `AuthUser` but never validated against a table
- [ ] No function generates a JWT
- [ ] No `user_sessions` table exists
- [ ] No session validation logic exists
- [ ] No outbound calls to Gateway Core edge functions
- [ ] No `supabase.auth.*` calls anywhere
- [ ] RLS enabled on every table with a `service_role` policy
- [ ] All functions deployed with `verify_jwt: false`
- [ ] Frontend API module created in `src/lib/<domain>Api.ts` with session-aware 401 handler
- [ ] `VITE_<DOMAIN>_API` added to Gateway `.env`
- [ ] All endpoint URLs shared with the Gateway team
