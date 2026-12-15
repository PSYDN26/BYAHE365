import { getToken, clearToken } from "./auth";
import { SESSION_INVALID_CODE } from "./api";

const BASE = import.meta.env.VITE_FOOD_API as string;
const FOOD_ANON_KEY = import.meta.env.VITE_FOOD_ANON_KEY as string;

async function req<T>(path: string, init: RequestInit = {}): Promise<T> {
  if (!BASE) throw new Error("Service not configured");
  const token = getToken();
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    ...(init.headers as Record<string, string>),
  };
  if (token) headers["Authorization"] = `Bearer ${token}`;
  if (FOOD_ANON_KEY) headers["apikey"] = FOOD_ANON_KEY;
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
  if (!res.ok) {
    const errMsg = typeof data.error === "string" ? data.error
      : data.error != null ? JSON.stringify(data.error)
      : data.message ?? `${res.status}`;
    throw new Error(errMsg);
  }
  return data as T;
}

export type RiderStatus = "online" | "offline" | "busy";

export interface Rider {
  id: string;
  byahe_id: string;
  display_name: string;
  phone: string;
  avatar_url: string | null;
  rating: number;
  total_deliveries: number;
  status: RiderStatus;
  last_lat: number | null;
  last_lng: number | null;
  last_seen_at: string | null;
  active_order_count: number;
  city_psgc: string;
}

export interface PoolOrder {
  id: string;
  restaurant_name: string;
  restaurant_address: string;
  delivery_address_short: string;
  distance_km: number | null;
  earning: number;
  items_count: number;
  pool_since: string;
}

export interface PendingOffer {
  assignment_id: string;
  order_id: string;
  restaurant_name: string;
  restaurant_address: string;
  delivery_address_short: string;
  items_count: number;
  earning: number;
  distance_km: number | null;
  offered_at: string;
  accept_deadline: string;
}

export interface RiderDelivery {
  order_id: string;
  status: "assigned" | "on_the_way" | "delivered";
  restaurant_name: string;
  restaurant_address: string;
  restaurant_lat: number | null;
  restaurant_lng: number | null;
  customer_name: string;
  customer_phone: string;
  delivery_address: string;
  delivery_lat: number | null;
  delivery_lng: number | null;
  items_summary: string;
  earning: number;
  distance_km: number | null;
  eta_minutes: number | null;
  assigned_at: string;
}

export interface SlaPhase {
  started_at: string | null;
  deadline_at: string | null;
  completed_at: string | null;
  sla_minutes: number | null;
  breached: boolean;
}

export interface SlaLog {
  phases: {
    merchant_acceptance?: SlaPhase;
    preparation?: SlaPhase;
    rider_assignment?: SlaPhase;
    delivery?: SlaPhase;
  };
  total_eta_minutes: number | null;
  cycle_started_at: string | null;
  cycle_completed_at: string | null;
  total_cycle_minutes: number | null;
}

export interface AssignmentRecord {
  id: string;
  order_id: string;
  rider_byahe_id: string;
  rider_name?: string;
  offered_at: string;
  accept_deadline: string;
  responded_at: string | null;
  outcome: "pending" | "accepted" | "declined" | "timeout" | "manual_grab" | "admin_assigned" | "cancelled";
  tier: "auto_assign" | "open_pool" | "admin_manual";
  rank: number | null;
  score: number | null;
  distance_km: number | null;
}

export interface LiveOrder {
  id: string;
  status: string;
  customer_byahe_id: string;
  restaurant_name: string;
  created_at: string;
  sla_log: SlaLog | null;
  assignment_state: string | null;
  rider_name: string | null;
  total: number;
  delivery_address: { street: string; city_psgc: string };
}

// ── Rider app ─────────────────────────────────────────────────────────────────

export const updateRiderLocation = (lat: number, lng: number, status?: RiderStatus) =>
  req<{ success: boolean; active_order: RiderDelivery | null }>("rider-location-update", {
    method: "POST",
    body: JSON.stringify({ latitude: lat, longitude: lng, status }),
  });

export const getRiderActiveOrder = () =>
  req<{ active_order: RiderDelivery | null }>("rider-active-order", { method: "GET" });

export const getRiderProfile = () => req<{ rider: Rider }>("rider-profile");

export const getOpenPool = () => req<{ orders: PoolOrder[] }>("rider-open-pool");

export const grabOrder = (order_id: string) =>
  req<{ success: boolean; message: string }>("rider-grab-order", {
    method: "POST",
    body: JSON.stringify({ order_id }),
  });

export const updateRiderOrderStatus = (order_id: string, status: "on_the_way" | "delivered") =>
  req<{ success: boolean }>("rider-order-update", {
    method: "POST",
    body: JSON.stringify({ order_id, status }),
  });

export const getRiderHistory = () => req<{ deliveries: RiderDelivery[] }>("rider-history");

export const getPendingOffers = () =>
  req<{ offers: PendingOffer[] }>("rider-pending-offers", { method: "GET" });

export const respondToOffer = (assignment_id: string, response: "accept" | "decline") =>
  req<{ success: boolean; action_taken: string; order_id?: string }>("rider-respond", {
    method: "POST",
    body: JSON.stringify({ assignment_id, response }),
  });

// ── Admin ─────────────────────────────────────────────────────────────────────

export const adminGetRiders = (params?: { city_psgc?: string; status?: string; limit?: number }) => {
  const qs = new URLSearchParams();
  if (params?.city_psgc) qs.set("city_psgc", params.city_psgc);
  if (params?.status) qs.set("status", params.status);
  if (params?.limit) qs.set("limit", String(params.limit));
  return req<{ riders: Rider[]; total_count: number }>(`rider-list${qs.toString() ? "?" + qs : ""}`);
};

export const adminAssignRider = (order_id: string, rider_byahe_id: string, notes?: string) =>
  req<{ success: boolean; message: string }>("admin-assign-rider", {
    method: "POST",
    body: JSON.stringify({ order_id, rider_byahe_id, notes }),
  });

export const adminGetLiveOrders = () => req<{ orders: LiveOrder[] }>("admin-live-orders");

export const adminGetAssignments = (params?: { limit?: number; offset?: number }) => {
  const qs = new URLSearchParams();
  if (params?.limit) qs.set("limit", String(params.limit));
  if (params?.offset) qs.set("offset", String(params.offset));
  return req<{ assignments: AssignmentRecord[]; total_count: number }>(
    `rider-assignments${qs.toString() ? "?" + qs : ""}`
  );
};

export const adminRetryAssignment = (order_id: string) =>
  req<{ action: string; order_id: string; candidates?: number }>("rider-assignment-trigger", {
    method: "POST",
    body: JSON.stringify({ order_id }),
  });
