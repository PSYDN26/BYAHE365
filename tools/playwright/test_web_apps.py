#!/usr/bin/env python3
"""Automated Playwright E2E test suite for Byahe365 Flutter Web apps.

Tests both compiled Flutter Web apps locally:
  1. apps/customer/build/web  (Customer web app)
  2. apps/web/build/web       (Merchant + Admin/CSR ops web portal)

Safety guarantees (per AGENTS.md):
  - Zero live SMS/OTP calls: any request to otp-ticket, sms-send, /auth/v1/otp,
    /auth/v1/signup, /auth/v1/verify, or /auth/v1/recover is aborted and fails
    the test immediately.
  - Zero staging DB mutations: all Supabase Auth, PostgREST, Storage, and OSRM
    requests are intercepted deterministically via Playwright page.route().
  - Local static servers serve the compiled Flutter Web bundles from HEAD.

Run:
  python3 tools/playwright/test_web_apps.py
"""

from __future__ import annotations

import base64
import functools
import http.server
import json
import os
import socketserver
import threading
import time
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlparse

from playwright.sync_api import Browser, BrowserContext, Page, Route, sync_playwright

REPO_ROOT = Path(__file__).resolve().parents[2]
CUSTOMER_BUILD_DIR = REPO_ROOT / "apps" / "customer" / "build" / "web"
OPS_BUILD_DIR = REPO_ROOT / "apps" / "web" / "build" / "web"
SCREENSHOT_DIR = Path(
    os.environ.get(
        "PLAYWRIGHT_SCREENSHOT_DIR",
        str(REPO_ROOT / "tools" / "playwright" / "artifacts"),
    )
)
RESULTS_FILE = SCREENSHOT_DIR / "results.json"

SUPABASE_HOST = "jpvzoqzzxdulxlvomofe.supabase.co"
ROUTING_HOST = "routing.byahe365.com"

# Valid 1x1 transparent PNG for mocked map tiles and storage images.
TINY_PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII="
)

FORBIDDEN_SMS_PATTERNS = (
    "/functions/v1/otp-ticket",
    "/functions/v1/sms-send",
    "/functions/v1/notify-send",
    "/auth/v1/otp",
    "/auth/v1/signup",
    "/auth/v1/verify",
    "/auth/v1/recover",
)


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def make_mock_jwt(
    *,
    user_id: str,
    public_id: str,
    app_role: str,
    app_status: str = "active",
    app_roles: dict[str, str] | None = None,
    phone: str = "",
    email: str = "",
    pw_changed: bool = True,
    aal: str = "aal1",
) -> str:
    now = int(time.time())
    header = {"alg": "HS256", "typ": "JWT"}
    payload: dict[str, Any] = {
        "aud": "authenticated",
        "exp": now + 3600,
        "iat": now,
        "sub": user_id,
        "role": "authenticated",
        "aal": aal,
        "phone": phone,
        "email": email,
        "public_id": public_id,
        "app_role": app_role,
        "app_status": app_status,
        "app_roles": app_roles or {app_role: app_status},
        "user_metadata": {"pw_changed": pw_changed},
        "app_metadata": {"provider": "email" if email and not phone else "phone"},
    }
    return (
        f"{_b64url(json.dumps(header).encode())}."
        f"{_b64url(json.dumps(payload).encode())}."
        "mock-signature"
    )


def make_auth_response(
    *,
    user_id: str,
    public_id: str,
    app_role: str,
    app_status: str = "active",
    app_roles: dict[str, str] | None = None,
    phone: str = "",
    email: str = "",
    pw_changed: bool = True,
) -> dict[str, Any]:
    token = make_mock_jwt(
        user_id=user_id,
        public_id=public_id,
        app_role=app_role,
        app_status=app_status,
        app_roles=app_roles,
        phone=phone,
        email=email,
        pw_changed=pw_changed,
    )
    now = int(time.time())
    return {
        "access_token": token,
        "token_type": "bearer",
        "expires_in": 3600,
        "expires_at": now + 3600,
        "refresh_token": f"mock-refresh-{user_id}",
        "user": {
            "id": user_id,
            "aud": "authenticated",
            "role": "authenticated",
            "email": email,
            "phone": phone,
            "user_metadata": {"pw_changed": pw_changed},
            "app_metadata": {"provider": "email" if email and not phone else "phone"},
            "factors": [],
            "created_at": "2026-12-20T00:00:00Z",
            "updated_at": "2026-12-20T00:00:00Z",
        },
    }


# Deterministic sample accounts
ACCOUNTS: dict[str, dict[str, Any]] = {
    "customer": {
        "user_id": "11111111-1111-4111-8111-111111111111",
        "public_id": "BYAHE-C0001",
        "display_name": "Juan Dela Cruz",
        "phone": "+639171234567",
        "email": "",
        "app_role": "customer",
        "app_status": "active",
        "app_roles": {"customer": "active"},
    },
    "merchant": {
        "user_id": "22222222-2222-4222-8222-222222222222",
        "public_id": "BYAHE-M0001",
        "display_name": "Calapan Grill Owner",
        "phone": "+639172222222",
        "email": "",
        "app_role": "merchant",
        "app_status": "active",
        "app_roles": {"merchant": "active"},
    },
    "pending_merchant": {
        "user_id": "33333333-3333-4333-8333-333333333333",
        "public_id": "BYAHE-M0002",
        "display_name": "Pending Eatery",
        "phone": "+639173333333",
        "email": "",
        "app_role": "merchant",
        "app_status": "pending_review",
        "app_roles": {"merchant": "pending_review"},
    },
    "super_admin": {
        "user_id": "44444444-4444-4444-8444-444444444444",
        "public_id": "BYAHE-A0001",
        "display_name": "Admin Reyes",
        "phone": "",
        "email": "admin@byahe365.com",
        "app_role": "super_admin",
        "app_status": "active",
        "app_roles": {"super_admin": "active"},
        "pw_changed": True,
    },
    "first_login_staff": {
        "user_id": "55555555-5555-4555-8555-555555555555",
        "public_id": "BYAHE-A0002",
        "display_name": "New Staff",
        "phone": "",
        "email": "newstaff@byahe365.com",
        "app_role": "csr",
        "app_status": "active",
        "app_roles": {"csr": "active"},
        "pw_changed": False,
    },
}

STORE_FOOD = {
    "id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1",
    "kind": "restaurant",
    "status": "live",
    "name": "Calapan Grill",
    "description": "Authentic Mindoro grilled meals and tapsilog",
    "phone": "+639179990001",
    "street": "J.P. Rizal St, Calapan",
    "lat": 13.4115,
    "lng": 121.1803,
    "logo_path": "stores/grill-logo.webp",
    "cover_path": "stores/grill-cover.webp",
    "accepting_orders": True,
    "prep_minutes": 20,
    "delivery_limit_m": 7000,
    "deposit_threshold_centavos": 150000,
    "deposit_kind": "percent",
    "deposit_value": 50,
    "rating_avg": 4.8,
    "rating_count": 42,
    "owner_id": ACCOUNTS["merchant"]["user_id"],
    "created_at": "2026-12-20T01:00:00Z",
    "store_category_links": [{"store_categories": {"name": "Rice Meals"}}],
}

STORE_PASALUBONG = {
    "id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2",
    "kind": "pasalubong",
    "status": "live",
    "name": "Mindoro Delights",
    "description": "Banana chips, calamansi concentrate, and kakanin",
    "phone": "+639179990002",
    "street": "Leuterio St, Calapan",
    "lat": 13.4130,
    "lng": 121.1820,
    "logo_path": "stores/delights-logo.webp",
    "cover_path": "stores/delights-cover.webp",
    "accepting_orders": True,
    "prep_minutes": 15,
    "delivery_limit_m": 7000,
    "deposit_threshold_centavos": None,
    "deposit_kind": None,
    "deposit_value": None,
    "rating_avg": 4.9,
    "rating_count": 28,
    "owner_id": "66666666-6666-4666-8666-666666666666",
    "created_at": "2026-12-20T02:00:00Z",
    "store_category_links": [{"store_categories": {"name": "Pasalubong"}}],
}

NOW_ISO = "2026-12-23T10:00:00Z"

SAMPLE_ORDER_ACTIVE = {
    "id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1",
    "code": "BY-000123",
    "service": "food",
    "status": "preparing",
    "customer_id": ACCOUNTS["customer"]["user_id"],
    "store_id": STORE_FOOD["id"],
    "rider_id": None,
    "items_total_centavos": 33000,
    "delivery_fee_centavos": 4900,
    "rider_pay_centavos": 3900,
    "deposit_centavos": 0,
    "cash_due_centavos": 37900,
    "if_missing": "remove",
    "pickup_text": "Calapan Grill, J.P. Rizal St",
    "dropoff_text": "12 Rizal St, Balite, City of Calapan",
    "dropoff_landmark": "Near blue gate",
    "note": "Extra calamansi",
    "parcel_size": None,
    "parcel_description": None,
    "payer": None,
    "recipient_name": None,
    "recipient_phone": None,
    "sender_name": None,
    "sender_phone": None,
    "placed_at": NOW_ISO,
    "version": 2,
}

SAMPLE_ORDER_DELIVERED = {
    **SAMPLE_ORDER_ACTIVE,
    "id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2",
    "code": "BY-000120",
    "status": "delivered",
    "items_total_centavos": 45000,
    "cash_due_centavos": 49900,
}

SAMPLE_ORDER_ITEMS = [
    {
        "id": "cccccccc-cccc-4ccc-8ccc-ccccccccccc1",
        "order_id": SAMPLE_ORDER_ACTIVE["id"],
        "menu_item_id": "dddddddd-dddd-4ddd-8ddd-ddddddddddd1",
        "name": "Chicken Inasal",
        "unit_price_centavos": 16500,
        "qty": 2,
        "is_available": True,
    }
]


class SpaHttpHandler(http.server.SimpleHTTPRequestHandler):
    """Serves static Flutter Web files with index.html fallback for GoRouter."""

    def __init__(self, *args: Any, directory: str, **kwargs: Any) -> None:
        super().__init__(*args, directory=directory, **kwargs)

    def do_GET(self) -> None:  # noqa: N802
        parsed = urlparse(self.path)
        rel = parsed.path.lstrip("/")
        target = Path(self.directory) / rel
        if rel and not target.exists():
            self.path = "/index.html"
        super().do_GET()

    def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
        # Quiet server logs during test execution.
        return


class StaticServer:
    def __init__(self, directory: Path) -> None:
        handler = functools.partial(SpaHttpHandler, directory=str(directory))
        self._httpd = socketserver.TCPServer(("127.0.0.1", 0), handler)
        self.port = self._httpd.server_address[1]
        self.url = f"http://127.0.0.1:{self.port}"
        self._thread = threading.Thread(target=self._httpd.serve_forever, daemon=True)

    def start(self) -> None:
        self._thread.start()

    def stop(self) -> None:
        self._httpd.shutdown()
        self._httpd.server_close()


class MockBackend:
    """Intercepts Supabase + tile traffic deterministically and guards against SMS."""

    def __init__(self) -> None:
        self.active_account: dict[str, Any] | None = None
        self.forbidden_calls: list[str] = []
        self.captured_requests: list[tuple[str, str]] = []

        # Columns of the active order that a test changes (B365-072).
        self.order_changes: dict[str, Any] = {}
        self.order_moves: list[dict[str, Any]] = []

    def attach(self, page: Page) -> None:
        page.route("**/*", self._handle)

    def _json(self, route: Route, data: Any, status: int = 200) -> None:
        route.fulfill(
            status=status,
            headers={
                "content-type": "application/json",
                "access-control-allow-origin": "*",
            },
            body=json.dumps(data),
        )

    def _handle(self, route: Route) -> None:
        req = route.request
        url = req.url
        parsed = urlparse(url)
        host = parsed.hostname or ""

        # Always let local app server requests through directly.
        if host in ("127.0.0.1", "localhost"):
            route.continue_()
            return

        # Serve tiny PNG for OpenStreetMap tiles or storage media so maps/images never hang.
        if "openstreetmap.org" in host or "/storage/v1/object/" in parsed.path:
            route.fulfill(status=200, content_type="image/png", body=TINY_PNG)
            return

        # Guard against external routing or unknown hosts.
        if host == ROUTING_HOST:
            self._json(route, {"code": "Ok", "routes": [{"distance": 2536, "duration": 279}]})
            return

        if host != SUPABASE_HOST:
            route.continue_()
            return

        self.captured_requests.append((req.method, parsed.path + (f"?{parsed.query}" if parsed.query else "")))

        # Accept with a preparation time, as food.order_move answers it.
        if parsed.path.endswith("/functions/v1/order-move") and req.method == "POST":
            move = json.loads(req.post_data or "{}")
            self.order_moves.append(move)
            now = datetime.now(timezone.utc)
            prep = move.get("prep_minutes") or 0
            self.order_changes = {
                "status": move["to"],
                "prep_minutes": prep,
                "ready_due_at": (now + timedelta(minutes=prep)).isoformat(),
                "eta_at": (now + timedelta(minutes=prep + 8)).isoformat(),
            }
            self._json(route, {"order_id": move["order_id"], "status": move["to"]})
            return

        # HARD SAFETY GUARD: never permit live OTP / SMS / signup calls.
        for forbidden in FORBIDDEN_SMS_PATTERNS:
            if forbidden in parsed.path:
                self.forbidden_calls.append(f"{req.method} {url}")
                self._json(
                    route,
                    {"error": "blocked_by_playwright_safety_guard"},
                    status=403,
                )
                return

        if req.method == "OPTIONS":
            route.fulfill(
                status=204,
                headers={
                    "access-control-allow-origin": "*",
                    "access-control-allow-methods": "GET,POST,PUT,PATCH,DELETE,OPTIONS",
                    "access-control-allow-headers": "*",
                },
            )
            return

        path = parsed.path
        qs = parse_qs(parsed.query)
        accept = req.headers.get("accept", "")
        wants_single = "application/vnd.pgrst.object+json" in accept

        # --- Auth endpoints ---
        if path == "/auth/v1/token":
            grant_type = qs.get("grant_type", [""])[0]
            if grant_type == "refresh_token" and self.active_account:
                self._json(route, make_auth_response(**_auth_kwargs(self.active_account)))
                return
            body = json.loads(req.post_data or "{}")
            phone = body.get("phone", "")
            email = body.get("email", "")
            password = body.get("password", "")
            if password != "TestPass123":
                self._json(
                    route,
                    {"code": 400, "error_code": "invalid_credentials", "msg": "Invalid login credentials"},
                    status=400,
                )
                return
            matched = None
            for acc in ACCOUNTS.values():
                if (phone and acc["phone"] == phone) or (email and acc["email"] == email):
                    matched = acc
                    break
            if matched is None:
                self._json(
                    route,
                    {"code": 400, "error_code": "invalid_credentials", "msg": "Invalid login credentials"},
                    status=400,
                )
                return
            self.active_account = matched
            self._json(route, make_auth_response(**_auth_kwargs(matched)))
            return

        if path == "/auth/v1/user":
            if not self.active_account:
                self._json(route, {"message": "Not signed in"}, status=401)
                return
            self._json(route, make_auth_response(**_auth_kwargs(self.active_account))["user"])
            return

        if path == "/auth/v1/logout":
            self.active_account = None
            route.fulfill(status=204, headers={"access-control-allow-origin": "*"})
            return

        if path.startswith("/auth/v1/factors"):
            # Simulate a clean TOTP enrollment response for MfaGate verification.
            self._json(
                route,
                {
                    "id": "totp-factor-1",
                    "type": "totp",
                    "friendly_name": "Authenticator",
                    "totp": {
                        "qr_code": "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 10 10'><rect width='10' height='10'/></svg>",
                        "secret": "JBSWY3DPEHPK3PXP",
                        "uri": "otpauth://totp/Byahe365:admin@byahe365.com?secret=JBSWY3DPEHPK3PXP&issuer=Byahe365",
                    },
                },
            )
            return

        if path == "/functions/v1/staff-setup":
            self._json(
                route,
                {"error": {"code": "invalid_code", "message": "That set-up code is not valid."}},
                status=400,
            )
            return

        # --- PostgREST RPCs ---
        if path.startswith("/rest/v1/rpc/"):
            rpc_name = path.removeprefix("/rest/v1/rpc/")
            self._handle_rpc(route, rpc_name, json.loads(req.post_data or "{}"))
            return

        # --- PostgREST Tables ---
        if path.startswith("/rest/v1/"):
            table = path.removeprefix("/rest/v1/")
            self._handle_table(route, table, qs, wants_single)
            return

        self._json(route, [])

    def _handle_rpc(self, route: Route, name: str, params: dict[str, Any]) -> None:
        # Merchant modes (B365-032): this device holds no mode until it claims one.
        if name == "store_mode_heartbeat":
            self._json(route, getattr(self, "store_mode", None))
            return
        if name == "claim_store_mode":
            self.store_mode = params.get("p_mode")
            self._json(route, {"ok": True, "mode": self.store_mode})
            return
        if name == "release_store_mode":
            self.store_mode = None
            self._json(route, None)
            return
        if name == "find_address":
            self.address_searches = [*getattr(self, "address_searches", []), params]
            self._json(
                route,
                [
                    {"id": "w1", "name": "J.P. Rizal Street", "category": "street",
                     "subtitle": "Street, Balite, City of Calapan",
                     "lat": 13.412, "lng": 121.181, "distance_m": 120, "source": "street"},
                    {"id": "n9", "name": "Test Bakery", "category": "bakery",
                     "subtitle": "Bakery, Balite, City of Calapan",
                     "lat": 13.4125, "lng": 121.1815, "distance_m": 160, "source": "osm"},
                ],
            )
            return
        if name == "home_suggestions":
            self._json(
                route,
                [
                    {"store_id": STORE_FOOD["id"], "reasons": ["Rated 4.8", "Near you"]},
                ],
            )
            return
        if name == "my_cod_eligible":
            self._json(route, True)
            return
        if name == "my_identity":
            self._json(route, {"state": "staff"})
            return
        if name == "my_cod_status":
            self._json(route, {"level": "full"})
            return
        if name == "service_area_shapes":
            self._json(
                route,
                [
                    {
                        "id": 1,
                        "name": "Calapan City",
                        "is_active": True,
                        "geojson": {
                            "type": "Polygon",
                            "coordinates": [
                                [
                                    [121.14, 13.38],
                                    [121.22, 13.38],
                                    [121.22, 13.45],
                                    [121.14, 13.45],
                                    [121.14, 13.38],
                                ]
                            ],
                        },
                    }
                ],
            )
            return
        if name == "service_status":
            self._json(route, {"ok": True, "reason": "ok", "area_name": "Calapan City"})
            return
        if name == "my_application":
            self._json(
                route,
                {
                    "role": params.get("p_role", "merchant"),
                    "status": "pending_review",
                    "required": [
                        "government_id",
                        "business_permit",
                        "dti_or_sec",
                        "bir_2303",
                    ],
                    "store": {
                        "name": "Pending Eatery",
                        "status": "pending_review",
                    },
                    "documents": [
                        {"type": "government_id", "status": "submitted", "note": None},
                    ],
                },
            )
            return
        if name == "waiting_promos":
            self._json(
                route,
                [
                    {
                        "id": "promo-1",
                        "kind": "ad",
                        "title": "Calapan Partner Welcome Guide",
                        "body": "Prepare your menu photos and operating hours while we review your papers.",
                        "photo_path": "promo/welcome.webp",
                        "video_url": None,
                        "link_url": "https://byahe365.com",
                        "local": True,
                    }
                ],
            )
            return
        if name == "admin_late_orders":
            self._json(
                route,
                [
                    {
                        "order_id": "o-late",
                        "code": "BY-000777",
                        "status": "preparing",
                        "service": "food",
                        "rider_id": None,
                        "reason": "No rider yet",
                        "minutes": 14,
                    }
                ],
            )
            return
        # B365-079: how often a number made and deleted an account.
        if name == "admin_number_history":
            self._json(
                route,
                {
                    "made": 2,
                    "deleted": 1,
                    "kept": 0,
                    "events": [
                        {"kind": "made", "scope": "account", "day": "2026-12-28"},
                        {"kind": "erased", "scope": "account", "day": "2026-11-30"},
                        {"kind": "deleted", "scope": "account", "day": "2026-10-31"},
                        {"kind": "made", "scope": "account", "day": "2026-10-02"},
                    ],
                },
            )
            return
        if name == "admin_bans":
            self._json(
                route,
                [
                    {
                        "id": 5,
                        "scope": "delivery_rider",
                        "user_id": "u-banned",
                        "public_id": "BYAHE-BAN222",
                        "name": "Rico Rider",
                        "phone": "+639170000088",
                        "phone_last4": "0088",
                        "reason": "cash_not_returned",
                        "note": "Asked two times",
                        "created_at": "2026-12-28T04:00:00Z",
                        "created_by": "Admin",
                        "ends_at": None,
                        "appeal": "I gave the cash to the office on Monday.",
                        "appealed_at": "2026-12-28T06:00:00Z",
                        "ended_at": None,
                        "ended_by": None,
                        "end_note": None,
                    }
                ],
            )
            return
        if name == "admin_ban_lookup":
            work = {
                "to_release": 0,
                "to_finish": 1,
                "store_cancel": 0,
                "store_on_the_way": 0,
                "own_cancel": 0,
                "own_going_on": 0,
            }
            self._json(
                route,
                {
                    "user_id": "u-1",
                    "public_id": "BYAHE-AAA222",
                    "name": "Juan Rider",
                    "phone": "+639170000001",
                    "staff": False,
                    "roles": {"customer": "active", "delivery_rider": "active"},
                    "banned": [],
                    "past_bans": 1,
                    "cash_owed_centavos": 45000,
                    "work": {
                        "account": work,
                        "delivery_rider": work,
                        "merchant": {**work, "to_finish": 0},
                    },
                },
            )
            return
        if name == "admin_counts":
            self._json(
                route,
                {
                    "partners_pending": 3,
                    "kyc_pending": 5,
                    "stores_pending": 2,
                    "reports_open": 1,
                    "orders_active": 4,
                    "orders_late": 1,
                    "support_open": 2,
                    "orders_today": 12,
                    "delivered_today": 8,
                },
            )
            return
        if name == "admin_application":
            self._json(
                route,
                {
                    "role": "merchant",
                    "status": "pending_review",
                    "documents": [
                        {"type": "government_id", "status": "submitted", "note": None},
                        {"type": "business_permit", "status": "approved", "note": None},
                        {"type": "dti_or_sec", "status": None, "note": None},
                        {"type": "bir_2303", "status": None, "note": None},
                    ],
                },
            )
            return
        if name == "admin_service_areas":
            self._json(
                route,
                [
                    {
                        "id": 1,
                        "name": "Calapan City",
                        "is_active": True,
                        "services": ["food", "pasalubong", "express"],
                        "opens_at": None,
                        "closes_at": None,
                        "geojson": {
                            "type": "Polygon",
                            "coordinates": [
                                [
                                    [121.14, 13.38],
                                    [121.22, 13.38],
                                    [121.22, 13.45],
                                    [121.14, 13.45],
                                    [121.14, 13.38],
                                ]
                            ],
                        },
                    }
                ],
            )
            return
        # Promotions (B365-050): no live promotions in the mock, so the
        # server price equals the menu price.
        if name == "price_cart":
            prices = {
                "dddddddd-dddd-4ddd-8ddd-ddddddddddd1": 16500,
                "dddddddd-dddd-4ddd-8ddd-ddddddddddd2": 5500,
            }
            lines = [
                {
                    "menu_item_id": i["menu_item_id"],
                    "qty": i["qty"],
                    "list_price_centavos": prices.get(i["menu_item_id"], 0),
                    "unit_price_centavos": prices.get(i["menu_item_id"], 0),
                    "percent": 0,
                }
                for i in params.get("p_items") or []
            ]
            total = sum(l["unit_price_centavos"] * l["qty"] for l in lines)
            self._json(
                route,
                {
                    "lines": lines,
                    "list_total_centavos": total,
                    "items_total_centavos": total,
                    "discount_centavos": 0,
                    "voucher_applied": False,
                    "voucher_message": None,
                },
            )
            return
        if name in ("place_suggestion_queue", "place_report_queue", "admin_audit"):
            self._json(route, [])
            return
        if name == "admin_users":
            self._json(
                route,
                [
                    {
                        "id": ACCOUNTS["customer"]["user_id"],
                        "public_id": "BYAHE-C0001",
                        "display_name": "Juan Dela Cruz",
                        "phone": "+639171234567",
                        "email": None,
                        "role": "customer",
                        "status": "active",
                        "roles": {"customer": "active"},
                        "created_at": NOW_ISO,
                        "last_sign_in_at": NOW_ISO,
                    }
                ],
            )
            return
        self._json(route, [])

    def _handle_table(
        self,
        route: Route,
        table: str,
        qs: dict[str, list[str]],
        wants_single: bool,
    ) -> None:
        acc = self.active_account or ACCOUNTS["customer"]
        if table == "profiles":
            row = {
                "id": acc["user_id"],
                "public_id": acc["public_id"],
                "role": acc["app_role"],
                "status": acc["app_status"],
                "display_name": acc["display_name"],
                "phone": acc["phone"] or None,
                "created_at": NOW_ISO,
            }
            self._json(route, row if wants_single else [row])
            return

        if table == "home_banners":
            self._json(
                route,
                [
                    {
                        "id": "banner-1",
                        "title": "Calapan Food Week",
                        "subtitle": "Fresh meals delivered hot",
                        "photo_path": "home/banner-1.webp",
                        "link_store_id": STORE_FOOD["id"],
                        "link_service": None,
                        "is_active": True,
                        "sort": 0,
                    }
                ],
            )
            return

        if table == "home_featured":
            self._json(route, [{"store_id": STORE_FOOD["id"], "sort": 0}])
            return

        if table == "home_settings":
            row = {
                "id": True,
                "mode": "manual",
                "max_items": 4,
                "w_orders": 40,
                "w_distance": 30,
                "w_rating": 30,
                "w_reco": 0,
            }
            self._json(route, row if wants_single else [row])
            return

        if table == "dispatch_settings":
            row = {"pickup_booking_fee_centavos": 500, "pickup_convenience_fee_centavos": 500}
            self._json(route, row if wants_single else [row])
            return

        if table == "stores":
            kind_filter = qs.get("kind", [""])[0]
            id_filter = qs.get("id", [""])[0]
            owner_filter = qs.get("owner_id", [""])[0]
            stores = [STORE_FOOD, STORE_PASALUBONG]
            if id_filter.startswith("eq."):
                target_id = id_filter[3:]
                stores = [s for s in stores if s["id"] == target_id]
            elif owner_filter.startswith("eq."):
                target_owner = owner_filter[3:]
                stores = [s for s in stores if s["owner_id"] == target_owner]
            elif kind_filter == "eq.restaurant":
                stores = [STORE_FOOD]
            elif kind_filter == "eq.pasalubong":
                stores = [STORE_PASALUBONG]
            if wants_single:
                self._json(route, stores[0] if stores else STORE_FOOD)
            else:
                self._json(route, stores)
            return

        if table == "menu_categories":
            self._json(
                route,
                [
                    {"id": "cat-1", "name": "Rice Meals", "sort": 0},
                    {"id": "cat-2", "name": "Drinks", "sort": 1},
                ],
            )
            return

        if table == "menu_items":
            self._json(
                route,
                [
                    {
                        "id": "dddddddd-dddd-4ddd-8ddd-ddddddddddd1",
                        "store_id": STORE_FOOD["id"],
                        "category_id": "cat-1",
                        "name": "Chicken Inasal",
                        "description": "Charcoal grilled chicken leg with java rice",
                        "price_centavos": 16500,
                        "photo_path": "menu/inasal.webp",
                        "is_available": True,
                        "sort": 0,
                    },
                    {
                        "id": "dddddddd-dddd-4ddd-8ddd-ddddddddddd2",
                        "store_id": STORE_FOOD["id"],
                        "category_id": "cat-2",
                        "name": "Calamansi Juice",
                        "description": "Fresh Mindoro calamansi",
                        "price_centavos": 5500,
                        "photo_path": "menu/calamansi.webp",
                        "is_available": True,
                        "sort": 1,
                    },
                ],
            )
            return

        if table == "store_hours":
            self._json(
                route,
                [
                    {"day_of_week": d, "opens_at": "08:00:00", "closes_at": "21:00:00", "is_closed": False}
                    for d in range(7)
                ],
            )
            return

        if table == "orders":
            status_filter = qs.get("status", [""])[0]
            if "delivered" in status_filter:
                self._json(route, [SAMPLE_ORDER_DELIVERED])
            else:
                self._json(route, [{**SAMPLE_ORDER_ACTIVE, **self.order_changes}])
            return

        if table == "order_items":
            self._json(route, SAMPLE_ORDER_ITEMS)
            return

        if table == "addresses":
            self._json(
                route,
                [
                    {
                        "id": "addr-1",
                        "label": "home",
                        "barangay_code": "1705205002",
                        "street": "12 Rizal St",
                        "landmark": "Near blue gate",
                        "is_default": True,
                        "lat": 13.412,
                        "lng": 121.181,
                        "barangay": {"name": "Balite", "city": {"name": "City of Calapan"}},
                    }
                ],
            )
            return

        if table == "kyc_documents":
            self._json(
                route,
                [
                    {
                        "id": "kyc-1",
                        "doc_type": "government_id",
                        "status": "approved",
                        "review_note": None,
                        "created_at": NOW_ISO,
                    },
                    {
                        "id": "kyc-2",
                        "doc_type": "selfie",
                        "status": "approved",
                        "review_note": None,
                        "created_at": NOW_ISO,
                    },
                ],
            )
            return

        if table == "ops_alerts":
            self._json(
                route,
                [{"id": 1, "kind": "sms_credit_low", "detail": {}, "created_at": NOW_ISO}],
            )
            return

        if table == "message_reports":
            self._json(
                route,
                [
                    {
                        "id": 7,
                        "order_id": SAMPLE_ORDER_ACTIVE["id"],
                        "reason": "Asked to pay outside the app",
                        "status": "open",
                        "created_at": NOW_ISO,
                        "orders": {"code": "BY-000123"},
                    }
                ],
            )
            return

        if table == "account_roles":
            self._json(
                route,
                [
                    {
                        "user_id": ACCOUNTS["pending_merchant"]["user_id"],
                        "role": "merchant",
                        "status": "pending_review",
                        "created_at": NOW_ISO,
                        "profiles": {
                            "id": ACCOUNTS["pending_merchant"]["user_id"],
                            "public_id": "BYAHE-M0002",
                            "status": "active",
                            "display_name": "Pending Eatery",
                            "phone": "+639173333333",
                        },
                    },
                    {
                        "user_id": ACCOUNTS["merchant"]["user_id"],
                        "role": "merchant",
                        "status": "active",
                        "created_at": NOW_ISO,
                        "profiles": {
                            "id": ACCOUNTS["merchant"]["user_id"],
                            "public_id": "BYAHE-M0001",
                            "status": "active",
                            "display_name": "Calapan Grill Owner",
                            "phone": "+639172222222",
                        },
                    },
                ],
            )
            return

        if table == "store_categories":
            self._json(
                route,
                [
                    {"id": 1, "name": "Rice Meals", "sort": 0, "is_active": True},
                    {"id": 2, "name": "Kakanin", "sort": 1, "is_active": False},
                ],
            )
            return

        if table == "deposit_qrs":
            self._json(route, [] if not wants_single else None)
            return

        if table == "dispatch_settings":
            row = {"id": True, "pause_without_riders": True, "rider_job_radius_m": 5000}
            self._json(route, row if wants_single else [row])
            return

        if table == "promos":
            self._json(
                route,
                [
                    {
                        "id": "promo-1",
                        "kind": "ad",
                        "title": "Calapan Partner Welcome Guide",
                        "body": "Prepare your menu photos while waiting.",
                        "photo_path": "promo/welcome.webp",
                        "video_url": None,
                        "link_url": "https://byahe365.com",
                        "audience": ["merchant", "delivery_rider"],
                        "area_id": None,
                        "is_active": True,
                        "sort": 0,
                    }
                ],
            )
            return

        if table == "psgc":
            if "1705205000" in qs.get("parent_code", [""])[0]:
                self._json(route, [{"code": "1705205002", "name": "Balite", "in_service": True}])
                return
            self._json(
                route,
                [
                    {"code": "1705205000", "name": "City of Calapan", "in_service": True},
                ],
            )
            return

        self._json(route, {} if wants_single else [])


def _auth_kwargs(acc: dict[str, Any]) -> dict[str, Any]:
    return {
        "user_id": acc["user_id"],
        "public_id": acc["public_id"],
        "app_role": acc["app_role"],
        "app_status": acc["app_status"],
        "app_roles": acc["app_roles"],
        "phone": acc.get("phone", ""),
        "email": acc.get("email", ""),
        "pw_changed": acc.get("pw_changed", True),
    }


def enable_flutter_semantics(page: Page, timeout_ms: int = 20000) -> None:
    """Wait for Flutter Web bootstrap and activate its DOM semantics tree."""
    page.wait_for_selector("flutter-view, flt-glass-pane", timeout=timeout_ms)
    already_active = page.evaluate(
        "() => Boolean(document.querySelector('flt-semantics-host flt-semantics'))"
    )
    if already_active:
        return
    placeholder = page.locator("flt-semantics-placeholder").first
    placeholder.wait_for(state="attached", timeout=timeout_ms)
    page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
    page.wait_for_selector("flt-semantics-host flt-semantics", timeout=timeout_ms)


def semantics_text(page: Page) -> str:
    """Return all visible semantics labels & text from Flutter's semantics host."""
    return page.evaluate(
        """() => {
            const host = document.querySelector('flt-semantics-host');
            if (!host) return '';
            const parts = [];
            const walk = (el) => {
                if (el.getAttribute) {
                    const al = el.getAttribute('aria-label');
                    if (al) parts.push(al);
                }
                if (el.value) parts.push(String(el.value));
                for (const node of el.childNodes) {
                    if (node.nodeType === 3 && node.textContent.trim()) {
                        parts.push(node.textContent.trim());
                    } else if (node.nodeType === 1) {
                        walk(node);
                    }
                }
            };
            walk(host);
            return parts.join('\\n');
        }"""
    )


def wait_for_text(page: Page, needle: str, timeout_s: float = 12.0) -> None:
    deadline = time.time() + timeout_s
    last_text = ""
    while time.time() < deadline:
        last_text = semantics_text(page)
        if needle.lower() in last_text.lower():
            return
        page.wait_for_timeout(200)
    raise AssertionError(
        f"Timed out waiting for text {needle!r} in Flutter semantics tree.\n"
        f"Current semantics text:\n{last_text[:1500]}"
    )


def click_semantics(page: Page, label_substring: str, *, exact: bool = False, timeout_s: float = 10.0) -> None:
    """Find a Flutter semantics node matching text/aria-label and click its center."""
    deadline = time.time() + timeout_s
    while time.time() < deadline:
        box = page.evaluate(
            """({needle, exact}) => {
                const host = document.querySelector('flt-semantics-host');
                if (!host) return null;
                const lower = needle.toLowerCase();
                const nodes = Array.from(host.querySelectorAll('flt-semantics, button, input, textarea, [role]'));
                // Prefer leaf-most matching elements with non-zero bounding boxes.
                const matches = [];
                for (const el of nodes) {
                    const al = (el.getAttribute('aria-label') || '').trim();
                    const txt = (el.textContent || '').trim();
                    const combined = (al || txt).toLowerCase();
                    const hit = exact
                        ? (al.toLowerCase() === lower || txt.toLowerCase() === lower)
                        : (al.toLowerCase().includes(lower) || txt.toLowerCase().includes(lower));
                    if (!hit) continue;
                    const rect = el.getBoundingClientRect();
                    if (rect.width > 1 && rect.height > 1) {
                        matches.push({
                            x: rect.left + rect.width / 2,
                            y: rect.top + rect.height / 2,
                            area: rect.width * rect.height,
                            isBtn: el.getAttribute('role') === 'button' || el.tagName === 'BUTTON',
                        });
                    }
                }
                if (!matches.length) return null;
                matches.sort((a, b) => (b.isBtn - a.isBtn) || (a.area - b.area));
                return matches[0];
            }""",
            {"needle": label_substring, "exact": exact},
        )
        if box:
            page.mouse.click(box["x"], box["y"])
            page.wait_for_timeout(350)
            return
        page.wait_for_timeout(200)
    raise AssertionError(
        f"Could not find clickable Flutter semantics element matching {label_substring!r}.\n"
        f"Available semantics text:\n{semantics_text(page)[:1500]}"
    )


def fill_input_by_index(page: Page, index: int, value: str) -> None:
    """Focus the Nth visible text input in Flutter's semantics host and type."""
    deadline = time.time() + 10.0
    while time.time() < deadline:
        inputs = page.locator("flt-semantics-host input, flt-semantics-host textarea")
        if inputs.count() > index:
            el = inputs.nth(index)
            box = el.bounding_box()
            if box and box["width"] > 1 and box["height"] > 1:
                page.mouse.click(box["x"] + box["width"] / 2, box["y"] + box["height"] / 2)
                page.wait_for_timeout(150)
                page.keyboard.press("Control+A")
                page.keyboard.type(value, delay=15)
                page.wait_for_timeout(150)
                return
        page.wait_for_timeout(200)
    raise AssertionError(f"Could not find input index {index} in Flutter semantics host.")


class ByaheWebPlaywrightSuite(unittest.TestCase):
    browser: Browser
    customer_server: StaticServer
    ops_server: StaticServer
    pw: Any
    test_records: list[dict[str, Any]] = []

    @classmethod
    def setUpClass(cls) -> None:
        if not CUSTOMER_BUILD_DIR.exists():
            raise RuntimeError(f"Customer web build missing at {CUSTOMER_BUILD_DIR}")
        if not OPS_BUILD_DIR.exists():
            raise RuntimeError(f"Ops web build missing at {OPS_BUILD_DIR}")
        SCREENSHOT_DIR.mkdir(parents=True, exist_ok=True)
        cls.customer_server = StaticServer(CUSTOMER_BUILD_DIR)
        cls.ops_server = StaticServer(OPS_BUILD_DIR)
        cls.customer_server.start()
        cls.ops_server.start()
        cls.pw = sync_playwright().start()
        cls.browser = cls.pw.chromium.launch(
            headless=True,
            # Optional: a pre-installed Chromium (e.g. a cloud sandbox).
            executable_path=os.environ.get("PLAYWRIGHT_CHROMIUM_PATH") or None,
            args=["--no-sandbox", "--disable-dev-shm-usage"],
        )

    @classmethod
    def tearDownClass(cls) -> None:
        RESULTS_FILE.write_text(
            json.dumps(
                {
                    "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                    "customer_url": cls.customer_server.url,
                    "ops_url": cls.ops_server.url,
                    "results": cls.test_records,
                },
                indent=2,
            )
        )
        cls.browser.close()
        cls.pw.stop()
        cls.customer_server.stop()
        cls.ops_server.stop()

    def _open_page(
        self,
        url: str,
        *,
        viewport: dict[str, int] | None = None,
    ) -> tuple[BrowserContext, Page, MockBackend, list[str], list[str]]:
        context = self.browser.new_context(viewport=viewport or {"width": 1280, "height": 800})
        page = context.new_page()
        console_errors: list[str] = []
        page_errors: list[str] = []
        page.on(
            "console",
            lambda msg: console_errors.append(msg.text) if msg.type == "error" else None,
        )
        page.on("pageerror", lambda err: page_errors.append(str(err)))
        backend = MockBackend()
        backend.attach(page)
        page.goto(url, wait_until="domcontentloaded", timeout=30000)
        enable_flutter_semantics(page)
        return context, page, backend, console_errors, page_errors

    def _record(
        self,
        name: str,
        app: str,
        *,
        passed: bool,
        console_errors: list[str],
        page_errors: list[str],
        forbidden_calls: list[str],
        screenshot: str | None = None,
        note: str = "",
    ) -> None:
        self.test_records.append(
            {
                "test": name,
                "app": app,
                "passed": passed,
                "console_errors": console_errors,
                "page_errors": page_errors,
                "forbidden_sms_calls": forbidden_calls,
                "screenshot": screenshot,
                "note": note,
            }
        )

    def _assert_clean(
        self,
        backend: MockBackend,
        console_errors: list[str],
        page_errors: list[str],
    ) -> None:
        self.assertEqual(
            backend.forbidden_calls,
            [],
            f"SAFETY VIOLATION: Forbidden SMS/OTP calls attempted: {backend.forbidden_calls}",
        )
        self.assertEqual(page_errors, [], f"Uncaught page errors: {page_errors}")
        # Ignore harmless websocket realtime disconnect errors when offline/mocked.
        real_console_errors = [
            e for e in console_errors if "realtime" not in e.lower() and "websocket" not in e.lower()
        ]
        self.assertEqual(real_console_errors, [], f"Console errors: {real_console_errors}")

    # ------------------------------------------------------------------
    # SUITE A: CUSTOMER WEB APP (apps/customer)
    # ------------------------------------------------------------------

    def test_01_customer_welcome_manifest_and_protected_redirect(self) -> None:
        ctx, page, backend, cerrs, perrs = self._open_page(
            self.customer_server.url,
            viewport={"width": 390, "height": 844},
        )
        try:
            # Verify title and PWA manifest load cleanly.
            self.assertIn("Byahe365", page.title())
            manifest_resp = page.request.get(f"{self.customer_server.url}/manifest.json")
            self.assertEqual(manifest_resp.status, 200)

            wait_for_text(page, "Your daily journey partner")
            wait_for_text(page, "Food")
            wait_for_text(page, "Express")
            wait_for_text(page, "Pasalubong")
            wait_for_text(page, "Create account")
            wait_for_text(page, "Log in")

            shot = str(SCREENSHOT_DIR / "01_customer_welcome.png")
            page.screenshot(path=shot)

            # Deep-linking to /#/home while signed out must redirect to /sign-in.
            page.goto(f"{self.customer_server.url}/#/home", wait_until="domcontentloaded")
            enable_flutter_semantics(page)
            wait_for_text(page, "Log in to your Byahe365 account")

            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "customer_welcome_and_auth_redirect",
                "apps/customer",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
                screenshot=shot,
            )
        finally:
            ctx.close()

    def test_02_customer_signup_validation_and_sms_guard(self) -> None:
        ctx, page, backend, cerrs, perrs = self._open_page(
            self.customer_server.url,
            viewport={"width": 390, "height": 844},
        )
        try:
            wait_for_text(page, "Create account")
            click_semantics(page, "Create account", exact=True)
            wait_for_text(page, "Full name")
            wait_for_text(page, "We will send an SMS code")

            # Submit empty form -> client validation catches missing fields, ZERO SMS calls.
            click_semantics(page, "Send SMS code", exact=True)
            wait_for_text(page, "Enter your name.")

            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "customer_signup_validation_no_sms",
                "apps/customer",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
            )
        finally:
            ctx.close()

    def test_03_customer_sign_in_and_full_journey(self) -> None:
        ctx, page, backend, cerrs, perrs = self._open_page(
            self.customer_server.url,
            viewport={"width": 390, "height": 844},
        )
        try:
            wait_for_text(page, "Log in")
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Log in to your Byahe365 account")

            # Wrong password check first.
            fill_input_by_index(page, 0, "09171234567")
            fill_input_by_index(page, 1, "WrongPass9")
            click_semantics(page, "Log in", exact=True)
            page.wait_for_timeout(800)
            wait_for_text(page, "Log in to your Byahe365 account")
            # Same body as Supabase Auth today (error_code), so the app's real
            # message shows, not the generic "Something went wrong".
            wait_for_text(page, "Wrong mobile number or password.")
            # Chromium logs a console error for the intentional 400 response.
            cerrs[:] = [e for e in cerrs if "status of 400" not in e]

            # Valid mocked login -> lands on Customer Home.
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Juan")
            wait_for_text(page, "Balite, City of Calapan")
            wait_for_text(page, "Calapan Grill")
            wait_for_text(page, "Mindoro Delights")
            # The wrong-password note must not follow the person home.
            page.wait_for_timeout(300)
            assert "wrong mobile number" not in semantics_text(page).lower(), (
                "sign-in error note lingered on Home"
            )

            # No horizontal overflow on 390px mobile viewport.
            overflow = page.evaluate(
                "document.documentElement.scrollWidth > document.documentElement.clientWidth"
            )
            self.assertFalse(overflow, "Customer home overflowed horizontally on 390px viewport")

            shot_home = str(SCREENSHOT_DIR / "02_customer_home_mobile.png")
            page.screenshot(path=shot_home)

            # Combined Food + Pasalubong search (/search).
            click_semantics(page, "Search food and pasalubong")
            wait_for_text(page, "Calapan Grill")
            wait_for_text(page, "Mindoro Delights")
            click_semantics(page, "Pasalubong", exact=True)
            page.wait_for_timeout(300)
            wait_for_text(page, "Mindoro Delights")
            shot_search = str(SCREENSHOT_DIR / "03_customer_search.png")
            page.screenshot(path=shot_search)

            # Go back, open Food tab, then open Calapan Grill store -> menu items.
            click_semantics(page, "Back", exact=True)
            wait_for_text(page, "Food. Local meals")
            click_semantics(page, "Food. Local meals")
            wait_for_text(page, "Calapan Grill")
            click_semantics(page, "Calapan Grill")
            wait_for_text(page, "Chicken Inasal")
            click_semantics(page, "Add Chicken Inasal")
            wait_for_text(page, "₱165")
            click_semantics(page, "Drinks", exact=True)
            wait_for_text(page, "Calamansi Juice")
            shot_store = str(SCREENSHOT_DIR / "04_customer_store_menu.png")
            page.screenshot(path=shot_store)

            # Return to shell and check bottom pill tabs: Activity, Express, Profile.
            click_semantics(page, "Back", exact=True)
            wait_for_text(page, "Calapan Grill")

            click_semantics(page, "Activity")
            wait_for_text(page, "2× Chicken Inasal")
            wait_for_text(page, "Preparing")
            wait_for_text(page, "₱379")

            click_semantics(page, "Express")
            wait_for_text(page, "Express")

            # The browser has notifications off: the card says so and can be
            # hidden (B365-066).
            wait_for_text(page, "Turn on notifications for this site")
            page.screenshot(path=str(SCREENSHOT_DIR / "04b_customer_call_alerts_card.png"))
            click_semantics(page, "Hide", exact=True)
            assert "Turn on notifications" not in semantics_text(page)

            click_semantics(page, "Profile")
            wait_for_text(page, "Juan Dela Cruz")
            wait_for_text(page, "BYAHE-C0001")
            wait_for_text(page, "Verified")
            shot_profile = str(SCREENSHOT_DIR / "05_customer_profile.png")
            page.screenshot(path=shot_profile)

            # Open Saved addresses.
            wait_for_text(page, "Addresses")
            click_semantics(page, "Manage", exact=True)
            wait_for_text(page, "Saved addresses")
            wait_for_text(page, "12 Rizal St")
            click_semantics(page, "Back", exact=True)

            # Drag-scroll Profile down and open My documents (KYC upload screen).
            wait_for_text(page, "Juan Dela Cruz")
            page.mouse.move(195, 620)
            page.mouse.down()
            page.mouse.move(195, 180, steps=12)
            page.mouse.up()
            page.wait_for_timeout(500)
            wait_for_text(page, "My documents")
            click_semantics(page, "My documents")
            wait_for_text(page, "Cash on delivery enabled")
            wait_for_text(page, "Valid government ID")

            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "customer_signed_in_home_search_store_tabs_profile_kyc_addresses",
                "apps/customer",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
                screenshot=shot_home,
                note="Tested Home, combined Search, Food list, Store menu, Activity, Express, Profile, KYC status, Saved addresses",
            )
        finally:
            ctx.close()

    # ------------------------------------------------------------------
    # SUITE B: OPS / PARTNERS WEB APP (apps/web)
    # ------------------------------------------------------------------

    def test_04_ops_welcome_staff_setup_and_email_toggle(self) -> None:
        ctx, page, backend, cerrs, perrs = self._open_page(self.ops_server.url)
        try:
            self.assertIn("Byahe365", page.title())
            manifest_resp = page.request.get(f"{self.ops_server.url}/manifest.json")
            self.assertEqual(manifest_resp.status, 200)

            wait_for_text(page, "Merchant, admin and support portal")
            wait_for_text(page, "Apply as a merchant")
            wait_for_text(page, "Log in")
            wait_for_text(page, "First time as staff? Set up your account")

            shot = str(SCREENSHOT_DIR / "06_ops_welcome.png")
            page.screenshot(path=shot)

            # Open Staff Setup screen (/staff-setup).
            click_semantics(page, "First time as staff? Set up your account")
            wait_for_text(page, "Set up your staff account")

            # Return and test Sign-in staff email toggle.
            click_semantics(page, "Back", exact=True)
            wait_for_text(page, "Log in")
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Staff? Log in with email")
            click_semantics(page, "Staff? Log in with email")
            wait_for_text(page, "Staff email")
            wait_for_text(page, "Log in with mobile number")
            click_semantics(page, "Log in with mobile number")
            wait_for_text(page, "Staff? Log in with email")

            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "ops_welcome_staff_setup_and_email_toggle",
                "apps/web",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
                screenshot=shot,
            )
        finally:
            ctx.close()

    def test_05_ops_wrong_app_and_pending_merchant_waiting_room(self) -> None:
        # 1) Customer-only account opening Ops Web -> /wrong-app with "Apply as a merchant"
        ctx, page, backend, cerrs, perrs = self._open_page(self.ops_server.url)
        try:
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Log in to your Byahe365 account")
            fill_input_by_index(page, 0, "09171234567")
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Apply as a merchant")
            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "ops_wrong_app_multi_role_prompt",
                "apps/web",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
            )
        finally:
            ctx.close()

        # 2) Pending merchant -> /pending WaitingRoom with application docs & promo
        ctx2, page2, backend2, cerrs2, perrs2 = self._open_page(self.ops_server.url)
        try:
            click_semantics(page2, "Log in", exact=True)
            wait_for_text(page2, "Log in to your Byahe365 account")
            fill_input_by_index(page2, 0, "09173333333")
            fill_input_by_index(page2, 1, "TestPass123")
            click_semantics(page2, "Log in", exact=True)
            wait_for_text(page2, "We are checking your application")
            wait_for_text(page2, "BYAHE-M0002")
            wait_for_text(page2, "1 of 4 documents sent")
            wait_for_text(page2, "Calapan Partner Welcome Guide")
            wait_for_text(page2, "Send my documents")
            shot = str(SCREENSHOT_DIR / "07_ops_pending_waiting_room.png")
            page2.screenshot(path=shot)
            self._assert_clean(backend2, cerrs2, perrs2)
            self._record(
                "ops_pending_merchant_waiting_room",
                "apps/web",
                passed=True,
                console_errors=cerrs2,
                page_errors=perrs2,
                forbidden_calls=backend2.forbidden_calls,
                screenshot=shot,
            )
        finally:
            ctx2.close()

    def test_06_ops_merchant_portal_orders_history_menu_store(self) -> None:
        ctx, page, backend, cerrs, perrs = self._open_page(self.ops_server.url)
        try:
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Log in to your Byahe365 account")
            fill_input_by_index(page, 0, "09172222222")
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)

            # A live store opens in POS without asking (B365-064).
            wait_for_text(page, "Merchant · POS")
            assert "How will you use this device?" not in semantics_text(page)

            # The choice shows only from Change mode.
            click_semantics(page, "Change mode")
            wait_for_text(page, "How will you use this device?")
            wait_for_text(page, "Front of house")
            click_semantics(page, "Tablet or computer at the counter")

            # Lands on Merchant Live Orders board.
            wait_for_text(page, "Orders")
            wait_for_text(page, "History")
            wait_for_text(page, "Menu")
            wait_for_text(page, "Store")
            wait_for_text(page, "Live orders")
            wait_for_text(page, "BY-000123")
            shot_orders = str(SCREENSHOT_DIR / "08_merchant_live_orders.png")
            page.screenshot(path=shot_orders)

            # History tab (commit 206b692): Today / Last 7 days / Last 30 days earnings.
            click_semantics(page, "History", exact=True)
            wait_for_text(page, "Past orders and earnings")
            wait_for_text(page, "Today")
            wait_for_text(page, "Last 7 days")
            wait_for_text(page, "Last 30 days")
            wait_for_text(page, "BY-000120")
            shot_hist = str(SCREENSHOT_DIR / "09_merchant_history.png")
            page.screenshot(path=shot_hist)

            # Menu editor with category filter chips (commit 206b692).
            click_semantics(page, "Menu", exact=True)
            wait_for_text(page, "Rice Meals")
            wait_for_text(page, "Drinks")
            wait_for_text(page, "Chicken Inasal")
            wait_for_text(page, "Calamansi Juice")
            click_semantics(page, "Drinks")
            page.wait_for_timeout(300)
            wait_for_text(page, "Calamansi Juice")

            # Store settings.
            click_semantics(page, "Store", exact=True)
            wait_for_text(page, "Store details, address, open hours and deposit rule")
            wait_for_text(page, "Calapan Grill")

            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "ops_merchant_orders_history_menu_store",
                "apps/web",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
                screenshot=shot_hist,
            )
        finally:
            ctx.close()

    def test_07_ops_super_admin_portal_all_sections_and_responsive_drawer(self) -> None:
        # Tall window: the super admin menu has 20+ items and the footer
        # covers the bottom of the list on an 800 px screen.
        ctx, page, backend, cerrs, perrs = self._open_page(
            self.ops_server.url, viewport={"width": 1280, "height": 1400}
        )
        try:
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Staff? Log in with email")
            click_semantics(page, "Staff? Log in with email")
            fill_input_by_index(page, 0, "admin@byahe365.com")
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)

            # Dashboard
            wait_for_text(page, "Dashboard")
            wait_for_text(page, "Semaphore credit is low")
            wait_for_text(page, "Partners waiting")
            wait_for_text(page, "Delivered today")
            shot_dash = str(SCREENSHOT_DIR / "10_admin_dashboard.png")
            page.screenshot(path=shot_dash)

            # Navigate through key admin sections
            click_semantics(page, "Orders", exact=True)
            wait_for_text(page, "BY-000123")
            wait_for_text(page, "1 late order")

            click_semantics(page, "Reports", exact=True)
            wait_for_text(page, "Asked to pay outside the app")

            click_semantics(page, "Ads & infomercials", exact=True)
            wait_for_text(page, "Calapan Partner Welcome Guide")

            click_semantics(page, "Place suggestions", exact=True)
            wait_for_text(page, "New places people want in search")

            click_semantics(page, "Identity reviews", exact=True)
            # MfaGate must gate Identity reviews when session is aal1!
            wait_for_text(page, "authenticator")

            # The staff menu is long: scroll the sidebar so lower items show.
            page.mouse.move(120, 400)
            page.mouse.wheel(0, 300)
            page.wait_for_timeout(350)

            click_semantics(page, "Partners", exact=True)
            wait_for_text(page, "Pending Eatery")

            # B365-077: the list, and a number checked before it is banned.
            click_semantics(page, "Bans", exact=True)
            wait_for_text(page, "Rico Rider")
            page.screenshot(path=str(SCREENSHOT_DIR / "16_admin_bans.png"))
            click_semantics(page, "Ban a number", exact=True)
            fill_input_by_index(page, 0, "0917 000 0001")
            click_semantics(page, "Next", exact=True)
            wait_for_text(page, "Was banned 1 time before.")
            wait_for_text(page, "Account made 2 times, deleted 1 time.")
            click_semantics(page, "Rider", exact=True)
            wait_for_text(page, "the rider finishes it first")
            page.screenshot(path=str(SCREENSHOT_DIR / "17_admin_ban_dialog.png"))
            click_semantics(page, "Cancel", exact=True)

            click_semantics(page, "Stores", exact=True)
            wait_for_text(page, "Calapan Grill")

            click_semantics(page, "Deposit QR", exact=True)
            wait_for_text(page, "Check store payment QRs")

            click_semantics(page, "Store categories", exact=True)
            wait_for_text(page, "Rice Meals")

            page.mouse.move(120, 400)
            page.mouse.wheel(0, 300)
            page.wait_for_timeout(350)
            click_semantics(page, "Service areas", exact=True)
            wait_for_text(page, "Calapan City")

            click_semantics(page, "Homepage", exact=True)
            wait_for_text(page, "Calapan Food Week")

            page.mouse.move(120, 400)
            page.mouse.wheel(0, 600)
            page.wait_for_timeout(350)
            click_semantics(page, "User management", exact=True)
            wait_for_text(page, "Juan Dela Cruz")
            shot_users = str(SCREENSHOT_DIR / "11_admin_user_management.png")
            page.screenshot(path=shot_users)

            # Responsive narrow viewport (<900px) collapses sidebar into drawer.
            page.set_viewport_size({"width": 700, "height": 800})
            page.wait_for_timeout(400)
            wait_for_text(page, "Open navigation menu")

            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "ops_super_admin_all_13_sections_and_drawer",
                "apps/web",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
                screenshot=shot_dash,
            )
        finally:
            ctx.close()

    def test_09_ops_merchant_new_order_voice_and_preparation_time(self) -> None:
        """B365-072: the voice plays until Accept, and Accept needs a time."""
        ctx, page, backend, cerrs, perrs = self._open_page(self.ops_server.url)
        try:
            backend.order_changes = {"status": "placed"}
            page.evaluate(
                """() => {
                  window.__voice = [];
                  const start = AudioBufferSourceNode.prototype.start;
                  AudioBufferSourceNode.prototype.start = function (...a) {
                    window.__voice.push(this.buffer.duration);
                    return start.apply(this, a);
                  };
                }"""
            )
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Log in to your Byahe365 account")
            fill_input_by_index(page, 0, "09172222222")
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Ringing")
            page.wait_for_function("window.__voice.length >= 1", timeout=8000)
            page.wait_for_function("window.__voice.length >= 2", timeout=20000)
            voice = page.evaluate("window.__voice")
            assert all(2.5 < d < 3.5 for d in voice), f"not the new-order file: {voice}"

            click_semantics(page, "BY-000123")
            wait_for_text(page, "How long to prepare?")
            click_semantics(page, "20 min", exact=True)
            shot = str(SCREENSHOT_DIR / "14_merchant_preparation_time.png")
            page.screenshot(path=shot)
            click_semantics(page, "Accept", exact=True)
            wait_for_text(page, "Preparation: 20 minutes")
            assert not backend.order_moves, "accepted before the confirmation"
            page.screenshot(path=str(SCREENSHOT_DIR / "15_merchant_confirm_time.png"))
            click_semantics(page, "Accept order", exact=True)
            wait_for_text(page, "Ready in", timeout_s=20)
            assert [m.get("prep_minutes") for m in backend.order_moves] == [20]

            # Accepted: quiet.
            page.wait_for_timeout(1000)
            before = page.evaluate("window.__voice.length")
            page.wait_for_timeout(13000)
            assert page.evaluate("window.__voice.length") == before, "still rings after Accept"

            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "ops_merchant_new_order_voice_and_preparation_time",
                "apps/web",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
                screenshot=shot,
            )
        finally:
            ctx.close()

    def test_10_customer_pickup_checkout_and_merchant_handover(self) -> None:
        """B365-073: pick-up has no address and no rider, and costs 10 pesos."""
        ctx, page, backend, cerrs, perrs = self._open_page(
            self.customer_server.url, viewport={"width": 390, "height": 1700}
        )
        try:
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Log in to your Byahe365 account")
            fill_input_by_index(page, 0, "09171234567")
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Food. Local meals")
            click_semantics(page, "Food. Local meals")
            wait_for_text(page, "Calapan Grill")
            click_semantics(page, "Calapan Grill")
            wait_for_text(page, "Chicken Inasal")
            click_semantics(page, "Add Chicken Inasal")
            click_semantics(page, "View")
            wait_for_text(page, "How do you want to get it?")
            wait_for_text(page, "Delivery Address")
            click_semantics(page, "You collect it at")
            wait_for_text(page, "Convenience fee")
            wait_for_text(page, "Cash to pay at the store")
            assert "Delivery Address" not in semantics_text(page), "a pick-up asks for an address"
            page.wait_for_timeout(500)
            shot = str(SCREENSHOT_DIR / "16_customer_pickup_checkout.png")
            page.screenshot(path=shot)
            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "customer_pickup_checkout",
                "apps/customer",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
                screenshot=shot,
            )
        finally:
            ctx.close()

        ctx, page, backend, cerrs, perrs = self._open_page(self.ops_server.url)
        try:
            backend.order_changes = {
                "status": "ready", "fulfilment": "pickup", "delivery_fee_centavos": 0,
                "booking_fee_centavos": 500, "convenience_fee_centavos": 500, "cash_due_centavos": 34000,
            }
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Log in to your Byahe365 account")
            fill_input_by_index(page, 0, "09172222222")
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Customer pick-up")
            click_semantics(page, "BY-000123")
            wait_for_text(page, "Collected, cash received")
            wait_for_text(page, "Customer did not come")
            page.wait_for_timeout(500)
            page.screenshot(path=str(SCREENSHOT_DIR / "17_merchant_pickup_order.png"))
            self._assert_clean(backend, cerrs, perrs)
        finally:
            ctx.close()

    def test_11_customer_dish_search_and_typed_address(self) -> None:
        """B365-099 a dish finds its store; B365-101 a typed address finds a spot, no GPS."""
        ctx, page, backend, cerrs, perrs = self._open_page(
            self.customer_server.url, viewport={"width": 390, "height": 1100}
        )
        try:
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Log in to your Byahe365 account")
            fill_input_by_index(page, 0, "09171234567")
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)
            wait_for_text(page, "Food. Local meals")
            click_semantics(page, "Search food and pasalubong")
            wait_for_text(page, "Mindoro Delights")
            # The home page also names this store: let the search page settle first.
            page.wait_for_timeout(1000)
            fill_input_by_index(page, 0, "inasal")
            wait_for_text(page, "Has Chicken Inasal")
            page.wait_for_timeout(500)
            assert "Mindoro Delights" not in semantics_text(page), "a store without the dish shows"
            page.screenshot(path=str(SCREENSHOT_DIR / "18_customer_dish_search.png"))

            click_semantics(page, "Back", exact=True)
            click_semantics(page, "Profile")
            wait_for_text(page, "Addresses")
            click_semantics(page, "Manage", exact=True)
            wait_for_text(page, "Saved addresses")
            click_semantics(page, "Add address")
            wait_for_text(page, "Find this address on the map")
            click_semantics(page, "City / town")
            click_semantics(page, "City of Calapan")
            click_semantics(page, "Barangay", exact=True)
            click_semantics(page, "Balite", exact=True)
            page.wait_for_timeout(300)
            fill_input_by_index(page, 0, "45 Rizal St.")
            page.screenshot(path=str(SCREENSHOT_DIR / "19_customer_typed_address.png"))
            click_semantics(page, "Find this address on the map")
            wait_for_text(page, "Which one is nearest to you?")
            page.wait_for_timeout(400)
            page.screenshot(path=str(SCREENSHOT_DIR / "20_customer_address_choices.png"))
            click_semantics(page, "J.P. Rizal Street")
            wait_for_text(page, "The pin is on J.P. Rizal Street")
            page.wait_for_timeout(900)
            shot = str(SCREENSHOT_DIR / "21_customer_address_map.png")
            page.screenshot(path=shot)
            click_semantics(page, "Use this spot", exact=True)
            wait_for_text(page, "Pinned")
            asked = backend.address_searches[-1]
            assert asked["p_text"] == "45 Rizal St." and asked["p_barangay"] == "1705205002", asked
            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "customer_dish_search_and_typed_address",
                "apps/customer",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
                screenshot=shot,
            )
        finally:
            ctx.close()

    def test_08_ops_staff_first_password_forced_redirect(self) -> None:
        ctx, page, backend, cerrs, perrs = self._open_page(self.ops_server.url)
        try:
            click_semantics(page, "Log in", exact=True)
            click_semantics(page, "Staff? Log in with email")
            fill_input_by_index(page, 0, "newstaff@byahe365.com")
            fill_input_by_index(page, 1, "TestPass123")
            click_semantics(page, "Log in", exact=True)

            # Email-only staff with pw_changed: false must land on /new-password.
            wait_for_text(page, "Set a new password")
            wait_for_text(page, "Save password")
            self._assert_clean(backend, cerrs, perrs)
            self._record(
                "ops_staff_first_password_redirect",
                "apps/web",
                passed=True,
                console_errors=cerrs,
                page_errors=perrs,
                forbidden_calls=backend.forbidden_calls,
            )
        finally:
            ctx.close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
