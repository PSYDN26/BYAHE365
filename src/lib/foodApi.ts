import { getToken, clearToken } from "./auth";
import { SESSION_INVALID_CODE } from "./api";

const BASE = import.meta.env.VITE_FOOD_API as string;
const FOOD_ANON_KEY = import.meta.env.VITE_FOOD_ANON_KEY as string;

function makeReq(base: string, apiKey?: string) {
  return async function req<T>(path: string, init: RequestInit = {}): Promise<T> {
    if (!base) throw new Error("Service not configured");
    const token = getToken();
    const headers: Record<string, string> = {
      "Content-Type": "application/json",
      ...(init.headers as Record<string, string>),
    };
    if (token) headers["Authorization"] = `Bearer ${token}`;
    if (apiKey) headers["apikey"] = apiKey;
    const res = await fetch(`${base}/${path}`, { ...init, headers });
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
  };
}

const req = makeReq(BASE, FOOD_ANON_KEY);

export type OrderStatus =
  | "pending"
  | "accepted"
  | "preparing"
  | "ready"
  | "assigned"
  | "on_the_way"
  | "delivered"
  | "cancelled";

export interface Restaurant {
  id: string;
  slug: string;
  name: string;
  description: string;
  category: string;
  cuisine_tags: string[];
  cover_url: string | null;
  logo_url: string | null;
  region_psgc: string;
  province_psgc: string;
  city_psgc: string;
  barangay_psgc: string;
  street_address: string;
  latitude: number;
  longitude: number;
  operating_hours: Record<string, { open: string; close: string } | null>;
  status: "active" | "inactive" | "suspended";
  is_open?: boolean;
  menu?: MenuCategory[];
}

export interface MenuCategory {
  id: string;
  restaurant_id: string;
  name: string;
  sort_order: number;
  items?: MenuItem[];
}

export interface MenuItem {
  id: string;
  restaurant_id: string;
  category_id: string;
  name: string;
  description: string;
  price: number;
  image_url: string | null;
  is_available: boolean;
  sort_order: number;
}

export interface CartItem {
  menu_item_id: string;
  item_name: string;
  unit_price: number;
  quantity: number;
}

export interface Order {
  id: string;
  customer_byahe_id: string;
  restaurant_id: string;
  status: OrderStatus;
  items: CartItem[];
  subtotal: number;
  delivery_fee: number;
  total: number;
  delivery_address: {
    street: string;
    barangay_psgc: string;
    city_psgc: string;
    province_psgc: string;
    region_psgc: string;
    latitude: number;
    longitude: number;
    notes?: string;
  };
  special_instructions: string | null;
  est_prep_minutes: number | null;
  rider_name: string | null;
  rider_phone: string | null;
  created_at: string;
  accepted_at: string | null;
  ready_at: string | null;
  assigned_at: string | null;
  on_the_way_at: string | null;
  delivered_at: string | null;
  rider_byahe_id?: string | null;
  rider_lat?: number | null;
  rider_lng?: number | null;
  restaurant?: Pick<Restaurant, "id" | "name" | "cover_url" | "city_psgc" | "latitude" | "longitude">;
}

// ── Customer ──────────────────────────────────────────────────────────────────

export const getRestaurants = (p?: {
  q?: string;
  category?: string;
  city_psgc?: string;
  page?: number;
}) => {
  const qs = new URLSearchParams();
  if (p?.q) qs.set("q", p.q);
  if (p?.category) qs.set("category", p.category);
  if (p?.city_psgc) qs.set("city_psgc", p.city_psgc);
  if (p?.page) qs.set("page", String(p.page));
  return req<{ restaurants: Restaurant[]; total: number }>(
    `restaurant-list${qs.toString() ? "?" + qs : ""}`
  );
};

export const getRestaurant = (slug: string) =>
  req<{ restaurant: Restaurant }>(`restaurant-detail?slug=${encodeURIComponent(slug)}`);

export const createOrder = (p: {
  restaurant_id: string;
  items: CartItem[];
  delivery_address: Order["delivery_address"];
  special_instructions?: string;
}) => req<{ order: Order }>("order-create", { method: "POST", body: JSON.stringify(p) });

export const getMyOrders = () => req<{ orders: Order[] }>("order-list");

export const getOrderDetail = (id: string) =>
  req<{ order: Order }>(`order-detail?id=${encodeURIComponent(id)}`);

export const cancelOrder = (order_id: string) =>
  req<{ order: Order }>("order-cancel", { method: "POST", body: JSON.stringify({ order_id }) });

// ── Merchant ──────────────────────────────────────────────────────────────────

export const getMerchantRestaurant = () =>
  req<{ restaurant: Restaurant | null }>("merchant-restaurant");

export const saveMerchantRestaurant = (p: Partial<Restaurant>) =>
  req<{ restaurant: Restaurant }>("merchant-setup", { method: "POST", body: JSON.stringify(p) });

export const getMerchantOrders = (status?: "active" | "all") =>
  req<{ orders: Order[] }>(`merchant-orders${status ? "?status=" + status : ""}`);

export const getMerchantOrderDetail = (id: string) =>
  req<{ order: Order }>(`merchant-orders?id=${encodeURIComponent(id)}`);

export const setOrderStatus = (
  order_id: string,
  status: OrderStatus,
  extra?: { est_prep_minutes?: number; rider_name?: string; rider_phone?: string }
) =>
  req<{ order: Order }>("merchant-order-status", {
    method: "POST",
    body: JSON.stringify({ order_id, status, ...extra }),
  });

export const saveMenuCategory = (p: Partial<MenuCategory> & { restaurant_id: string }) =>
  req<{ category: MenuCategory }>("menu-category-save", {
    method: "POST",
    body: JSON.stringify(p),
  });

export const saveMenuItem = (p: Partial<MenuItem> & { restaurant_id: string; category_id: string }) =>
  req<{ item: MenuItem }>("menu-item-save", { method: "POST", body: JSON.stringify(p) });

export const toggleMenuItem = (menu_item_id: string, is_available: boolean) =>
  req<{ item: MenuItem }>("menu-item-toggle", {
    method: "POST",
    body: JSON.stringify({ menu_item_id, is_available }),
  });
