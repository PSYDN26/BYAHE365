import { getToken, clearToken } from "./auth";
import { SESSION_INVALID_CODE } from "./api";

const BASE = import.meta.env.VITE_TICKETS_API as string;

async function req<T>(path: string, init: RequestInit = {}): Promise<T> {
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

export interface TicketEvent {
  id: string;
  slug: string;
  title: string;
  description: string;
  date: string;
  end_date: string | null;
  venue: string;
  region_psgc: string;
  province_psgc: string;
  city_psgc: string;
  barangay_psgc: string | null;
  latitude: number;
  longitude: number;
  category: string;
  cover_url: string | null;
  status: "draft" | "published" | "cancelled";
  sold_count?: number;
  total_sold?: number;
  total_revenue?: number;
  ticket_types?: TicketType[];
}

export interface TicketType {
  id: string;
  event_id: string;
  name: string;
  description: string;
  price: number;
  capacity: number;
  sold_count: number;
}

export interface Booking {
  id: string;
  customer_byahe_id: string;
  event_id: string;
  ticket_type_id: string;
  quantity: number;
  total: number;
  status: "confirmed" | "cancelled" | "used";
  qr_code: string;
  created_at: string;
  event?: Pick<TicketEvent, "id" | "title" | "date" | "venue" | "cover_url" | "city_psgc">;
  ticket_type?: Pick<TicketType, "id" | "name" | "price">;
}

export const getEvents = (p?: {
  q?: string;
  city_psgc?: string;
  category?: string;
  page?: number;
}) => {
  const qs = new URLSearchParams();
  if (p?.q) qs.set("q", p.q);
  if (p?.city_psgc) qs.set("city_psgc", p.city_psgc);
  if (p?.category) qs.set("category", p.category);
  if (p?.page) qs.set("page", String(p.page));
  return req<{ events: TicketEvent[]; total: number }>(
    `events-list${qs.toString() ? "?" + qs : ""}`
  );
};

export const getEvent = (slug: string) =>
  req<{ event: TicketEvent }>(`event-detail?slug=${encodeURIComponent(slug)}`);

export const bookTicket = (p: {
  event_id: string;
  ticket_type_id: string;
  quantity: number;
}) =>
  req<{ booking: Booking }>("ticket-book", {
    method: "POST",
    body: JSON.stringify(p),
  });

export const getMyTickets = () =>
  req<{ bookings: Booking[] }>("ticket-list");

export const getTicketDetail = (id: string) =>
  req<{ booking: Booking }>(`ticket-detail?id=${encodeURIComponent(id)}`);

export const getOrganizerEvents = () =>
  req<{ events: TicketEvent[]; total_revenue: number }>("organizer-events");

export const saveEvent = (p: Partial<TicketEvent> & { id?: string }) =>
  req<{ event: TicketEvent }>("organizer-event-save", {
    method: "POST",
    body: JSON.stringify(p),
  });

export const setEventStatus = (
  event_id: string,
  action: "publish" | "unpublish" | "cancel"
) =>
  req<{ event: TicketEvent }>("organizer-event-pub", {
    method: "POST",
    body: JSON.stringify({ event_id, action }),
  });

export const saveTicketType = (p: Partial<TicketType> & { event_id: string }) =>
  req<{ ticket_type: TicketType }>("ticket-type-save", {
    method: "POST",
    body: JSON.stringify(p),
  });

export const eventSoldCount = (e: TicketEvent): number =>
  e.sold_count ?? e.total_sold ?? (e.ticket_types?.reduce((s, t) => s + t.sold_count, 0) ?? 0);

export const eventRevenue = (e: TicketEvent): number =>
  e.total_revenue ?? (e.ticket_types?.reduce((s, t) => s + t.sold_count * t.price, 0) ?? 0);

export const validateTicket = (qr_code: string) =>
  req<{
    valid: boolean;
    reason?: string;
    customer_byahe_id?: string;
    quantity?: number;
    event_title?: string;
    ticket_type_name?: string;
  }>("ticket-validate", {
    method: "POST",
    body: JSON.stringify({ qr_code }),
  });
