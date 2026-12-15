const BASE = `${import.meta.env.VITE_SUPABASE_URL}/functions/v1/psgc`;
const ADDR_BASE = `${import.meta.env.VITE_SUPABASE_URL}/functions/v1/user-addresses`;
const HEADERS = {
  Authorization: `Bearer ${import.meta.env.VITE_SUPABASE_ANON_KEY}`,
  "Content-Type": "application/json",
};

import { getToken } from "./auth";

function authHeaders() {
  const token = getToken();
  return {
    Authorization: `Bearer ${token ?? import.meta.env.VITE_SUPABASE_ANON_KEY}`,
    "Content-Type": "application/json",
  };
}

export interface Region {
  id: string;
  psgc_code: string;
  name: string;
}

export interface Province {
  id: string;
  psgc_code: string;
  name: string;
}

export interface City {
  id: string;
  psgc_code: string;
  name: string;
  is_city: boolean;
}

export interface Barangay {
  id: string;
  psgc_code: string;
  name: string;
  postcode: string | null;
  latitude: number;
  longitude: number;
}

export interface AddressDetail {
  level: "barangay" | "city" | "province" | "region";
  psgc_code: string;
  barangay: (Barangay & { postcode: string | null }) | null;
  city: City | null;
  province: Province | null;
  region: Region | null;
}

export interface SearchResult {
  type: "barangay" | "city" | "province" | "region";
  id: string;
  psgc_code: string;
  name: string;
  postcode?: string | null;
  latitude?: number;
  longitude?: number;
  is_city?: boolean;
  cities?: unknown;
  provinces?: unknown;
  regions?: unknown;
}

// Session-level cache to avoid redundant API calls
const cache = new Map<string, unknown>();

async function get<T>(path: string): Promise<T> {
  if (cache.has(path)) return cache.get(path) as T;
  const res = await fetch(`${BASE}${path}`, { headers: HEADERS });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error((body as { error?: string }).error ?? `Request failed (${res.status})`);
  }
  const data: T = await res.json();
  cache.set(path, data);
  return data;
}

export async function getRegions(): Promise<Region[]> {
  return get<Region[]>("/regions");
}

export async function getProvinces(regionId: string): Promise<Province[]> {
  return get<Province[]>(`/provinces?region_id=${encodeURIComponent(regionId)}`);
}

export async function getCities(provinceId: string): Promise<City[]> {
  return get<City[]>(`/cities?province_id=${encodeURIComponent(provinceId)}`);
}

export async function getBarangays(cityId: string): Promise<Barangay[]> {
  return get<Barangay[]>(`/barangays?city_id=${encodeURIComponent(cityId)}`);
}

export async function searchAddress(keyword: string, type?: string): Promise<SearchResult[]> {
  const params = new URLSearchParams({ q: keyword });
  if (type) params.set("type", type);
  // search results are not cached since keyword is dynamic
  const res = await fetch(`${BASE}/address-search?${params}`, { headers: HEADERS });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error((body as { error?: string }).error ?? `Request failed (${res.status})`);
  }
  return res.json();
}

export async function getAddressDetail(psgcCode: string): Promise<AddressDetail> {
  return get<AddressDetail>(`/address-detail?psgc_code=${encodeURIComponent(psgcCode)}`);
}

export async function resolveCityName(cityPsgc: string): Promise<string> {
  if (!cityPsgc) return "";
  try {
    const detail = await getAddressDetail(cityPsgc);
    return detail.city?.name ?? detail.province?.name ?? detail.region?.name ?? cityPsgc;
  } catch {
    return cityPsgc;
  }
}

export async function resolveBarangayName(barangayPsgc: string): Promise<string> {
  if (!barangayPsgc) return "";
  try {
    const detail = await getAddressDetail(barangayPsgc);
    return detail.barangay?.name ?? barangayPsgc;
  } catch {
    return barangayPsgc;
  }
}

// ── Saved Addresses ───────────────────────────────────────────────────────────

export interface SavedAddress {
  id: string;
  user_id: string;
  label: string;
  street: string;
  region_psgc: string;
  province_psgc: string;
  city_psgc: string;
  barangay_psgc: string;
  latitude: number | null;
  longitude: number | null;
  notes: string | null;
  is_default: boolean;
  created_at: string;
  updated_at: string;
}

export interface HomeAddress {
  label: "Home";
  street: string;
  region_psgc: string | null;
  province_psgc: string | null;
  city_psgc: string | null;
  barangay_psgc: string | null;
  latitude: null;
  longitude: null;
  notes: null;
  can_autofill: boolean;
}

export interface RecentAddress {
  order_id: string;
  used_at: string;
  street: string;
  region_psgc: string;
  province_psgc: string;
  city_psgc: string;
  barangay_psgc: string;
  latitude: number;
  longitude: number;
  notes?: string;
}

export interface UserAddresses {
  home: HomeAddress | null;
  saved: SavedAddress[];
  recent: RecentAddress[];
}

async function addrReq<T>(init: RequestInit): Promise<T> {
  const res = await fetch(ADDR_BASE, { ...init, headers: { ...authHeaders(), ...(init.headers as Record<string, string>) } });
  const data = await res.json();
  if (!res.ok) throw new Error(data.error || `Request failed (${res.status})`);
  return data as T;
}

export function getUserAddresses(): Promise<UserAddresses> {
  return addrReq<UserAddresses>({ method: "GET" });
}

export function createSavedAddress(p: {
  label: string;
  street: string;
  region_psgc: string;
  province_psgc: string;
  city_psgc: string;
  barangay_psgc: string;
  latitude?: number | null;
  longitude?: number | null;
  notes?: string;
  is_default?: boolean;
}): Promise<{ address: SavedAddress }> {
  return addrReq<{ address: SavedAddress }>({ method: "POST", body: JSON.stringify(p) });
}

export function updateSavedAddress(p: { id: string } & Partial<Omit<SavedAddress, "id" | "user_id" | "created_at" | "updated_at">>): Promise<{ address: SavedAddress }> {
  return addrReq<{ address: SavedAddress }>({ method: "PUT", body: JSON.stringify(p) });
}

export function deleteSavedAddress(id: string): Promise<{ success: boolean }> {
  return addrReq<{ success: boolean }>({ method: "DELETE", body: JSON.stringify({ id }) });
}
