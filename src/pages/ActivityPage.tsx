import { useState, useEffect, useMemo } from "react";
import { useNavigate } from "../lib/router";
import { getMyOrders, Order } from "../lib/foodApi";
import { getMyTickets, Booking } from "../lib/ticketsApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

// ── Unified activity item ──────────────────────────────────────────────────────

type ActivityType = "food" | "tickets";

interface ActivityItem {
  id: string;
  type: ActivityType;
  title: string;
  subtitle: string;
  amount: number;
  status: string;
  statusColor: string;
  date: string; // ISO
  href: string;
  raw: Order | Booking;
}

// ── Status mappings ────────────────────────────────────────────────────────────

const FOOD_STATUS_COLOR: Record<string, string> = {
  pending: ORANGE,
  accepted: "#2563eb",
  preparing: "#d97706",
  ready: GREEN,
  assigned: "#7c3aed",
  on_the_way: "#0891b2",
  delivered: GREEN,
  cancelled: "#dc2626",
};

const FOOD_STATUS_LABEL: Record<string, string> = {
  pending: "Waiting",
  accepted: "Accepted",
  preparing: "Preparing",
  ready: "Ready",
  assigned: "Rider assigned",
  on_the_way: "On the way",
  delivered: "Delivered",
  cancelled: "Cancelled",
};

const TICKET_STATUS_COLOR: Record<string, string> = {
  confirmed: GREEN,
  cancelled: "#dc2626",
  used: "#64748b",
};

const TICKET_STATUS_LABEL: Record<string, string> = {
  confirmed: "Confirmed",
  cancelled: "Cancelled",
  used: "Used",
};

// ── Filters ────────────────────────────────────────────────────────────────────

type FilterType = "all" | "food" | "tickets";
type FilterStatus = "all" | "active" | "completed" | "cancelled";

const TYPE_FILTERS: { key: FilterType; label: string; icon: string }[] = [
  { key: "all", label: "All", icon: "fa-list" },
  { key: "food", label: "Food", icon: "fa-bowl-food" },
  { key: "tickets", label: "Tickets", icon: "fa-ticket" },
];

const STATUS_FILTERS: { key: FilterStatus; label: string }[] = [
  { key: "all", label: "All" },
  { key: "active", label: "Active" },
  { key: "completed", label: "Done" },
  { key: "cancelled", label: "Cancelled" },
];

const FOOD_ACTIVE = new Set(["pending", "accepted", "preparing", "ready", "assigned", "on_the_way"]);
const FOOD_COMPLETED = new Set(["delivered"]);
const FOOD_CANCELLED = new Set(["cancelled"]);

const TICKET_ACTIVE = new Set(["confirmed"]);
const TICKET_COMPLETED = new Set(["used"]);
const TICKET_CANCELLED = new Set(["cancelled"]);

function matchStatusFilter(item: ActivityItem, filter: FilterStatus): boolean {
  if (filter === "all") return true;
  if (item.type === "food") {
    if (filter === "active") return FOOD_ACTIVE.has(item.status);
    if (filter === "completed") return FOOD_COMPLETED.has(item.status);
    if (filter === "cancelled") return FOOD_CANCELLED.has(item.status);
  } else {
    if (filter === "active") return TICKET_ACTIVE.has(item.status);
    if (filter === "completed") return TICKET_COMPLETED.has(item.status);
    if (filter === "cancelled") return TICKET_CANCELLED.has(item.status);
  }
  return true;
}

// ── Converters ─────────────────────────────────────────────────────────────────

function orderToActivity(o: Order): ActivityItem {
  return {
    id: o.id,
    type: "food",
    title: o.restaurant?.name ?? "Food Order",
    subtitle: `${o.items.length} item${o.items.length !== 1 ? "s" : ""} · ${o.items.slice(0, 2).map((i) => i.item_name).join(", ")}${o.items.length > 2 ? "..." : ""}`,
    amount: Number(o.total),
    status: o.status,
    statusColor: FOOD_STATUS_COLOR[o.status] ?? GREEN,
    date: o.created_at,
    href: `/food/order/${o.id}`,
    raw: o,
  };
}

function bookingToActivity(b: Booking): ActivityItem {
  return {
    id: b.id,
    type: "tickets",
    title: b.event?.title ?? "Event Ticket",
    subtitle: `${b.ticket_type?.name ?? "Ticket"} · ${b.quantity > 1 ? `${b.quantity} seats` : "1 seat"}`,
    amount: Number(b.total),
    status: b.status,
    statusColor: TICKET_STATUS_COLOR[b.status] ?? GREEN,
    date: b.created_at,
    href: `/tickets/booking/${b.id}/qr`,
    raw: b,
  };
}

// ── Helpers ────────────────────────────────────────────────────────────────────

function formatRelative(iso: string): string {
  const now = Date.now();
  const then = new Date(iso).getTime();
  const diff = Math.floor((now - then) / 1000);
  if (diff < 60) return "Just now";
  if (diff < 3600) return `${Math.floor(diff / 60)}m ago`;
  if (diff < 86400) return `${Math.floor(diff / 3600)}h ago`;
  if (diff < 604800) return `${Math.floor(diff / 86400)}d ago`;
  return new Date(iso).toLocaleDateString("en-PH", { month: "short", day: "numeric", year: "numeric" });
}

function groupByDate(items: ActivityItem[]): { label: string; items: ActivityItem[] }[] {
  const groups: Map<string, ActivityItem[]> = new Map();
  const now = new Date();
  const todayStr = now.toDateString();
  const yesterday = new Date(now);
  yesterday.setDate(yesterday.getDate() - 1);
  const yesterdayStr = yesterday.toDateString();

  for (const item of items) {
    const d = new Date(item.date);
    const ds = d.toDateString();
    let label: string;
    if (ds === todayStr) label = "Today";
    else if (ds === yesterdayStr) label = "Yesterday";
    else label = d.toLocaleDateString("en-PH", { weekday: "long", month: "long", day: "numeric" });

    if (!groups.has(label)) groups.set(label, []);
    groups.get(label)!.push(item);
  }
  return Array.from(groups.entries()).map(([label, items]) => ({ label, items }));
}

// ── Activity Card ──────────────────────────────────────────────────────────────

function ActivityCard({ item, onClick }: { item: ActivityItem; onClick: () => void }) {
  const isFood = item.type === "food";

  return (
    <button
      onClick={onClick}
      style={{
        width: "100%", display: "flex", alignItems: "center", gap: 13,
        padding: "13px 16px", background: "#fff", border: "1.5px solid #f1f5f9",
        borderRadius: 14, cursor: "pointer", fontFamily: "inherit", textAlign: "left",
        marginBottom: 8, transition: "box-shadow 0.15s",
      }}
    >
      {/* Icon */}
      <div style={{
        width: 44, height: 44, borderRadius: 12, flexShrink: 0,
        background: isFood ? `${GREEN}12` : `${ORANGE}12`,
        display: "flex", alignItems: "center", justifyContent: "center",
      }}>
        <i
          className={`fa-solid ${isFood ? "fa-bowl-food" : "fa-ticket"}`}
          style={{ fontSize: 18, color: isFood ? GREEN : ORANGE }}
        />
      </div>

      {/* Details */}
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 2, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          {item.title}
        </div>
        <div style={{ fontSize: 11, color: "#64748b", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          {item.subtitle}
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 6, marginTop: 4 }}>
          <span style={{
            fontSize: 9, fontWeight: 800, padding: "2px 7px", borderRadius: 5,
            background: item.statusColor + "18", color: item.statusColor,
            textTransform: "uppercase", letterSpacing: 0.4,
          }}>
            {isFood ? (FOOD_STATUS_LABEL[item.status] ?? item.status) : (TICKET_STATUS_LABEL[item.status] ?? item.status)}
          </span>
          <span style={{ fontSize: 10, color: "#94a3b8" }}>{formatRelative(item.date)}</span>
        </div>
      </div>

      {/* Amount + chevron */}
      <div style={{ flexShrink: 0, textAlign: "right" }}>
        <div style={{ fontSize: 14, fontWeight: 900, color: "#0f172a" }}>
          &#x20B1;{item.amount.toLocaleString()}
        </div>
        <i className="fa-solid fa-chevron-right" style={{ fontSize: 10, color: "#cbd5e1", marginTop: 4, display: "block" }} />
      </div>
    </button>
  );
}

// ── Main page ──────────────────────────────────────────────────────────────────

export default function ActivityPage() {
  const navigate = useNavigate();
  const [orders, setOrders] = useState<Order[]>([]);
  const [bookings, setBookings] = useState<Booking[]>([]);
  const [loadingFood, setLoadingFood] = useState(true);
  const [loadingTickets, setLoadingTickets] = useState(true);
  const [typeFilter, setTypeFilter] = useState<FilterType>("all");
  const [statusFilter, setStatusFilter] = useState<FilterStatus>("all");
  const [search, setSearch] = useState("");

  const loading = loadingFood || loadingTickets;

  useEffect(() => {
    getMyOrders()
      .then((r) => setOrders(r.orders))
      .catch(() => {})
      .finally(() => setLoadingFood(false));

    getMyTickets()
      .then((r) => setBookings(r.bookings))
      .catch(() => {})
      .finally(() => setLoadingTickets(false));
  }, []);

  const allItems = useMemo<ActivityItem[]>(() => {
    const foodItems = orders.map(orderToActivity);
    const ticketItems = bookings.map(bookingToActivity);
    return [...foodItems, ...ticketItems].sort(
      (a, b) => new Date(b.date).getTime() - new Date(a.date).getTime()
    );
  }, [orders, bookings]);

  const filtered = useMemo(() => {
    let items = allItems;
    if (typeFilter !== "all") items = items.filter((i) => i.type === typeFilter);
    items = items.filter((i) => matchStatusFilter(i, statusFilter));
    if (search.trim()) {
      const q = search.trim().toLowerCase();
      items = items.filter(
        (i) => i.title.toLowerCase().includes(q) || i.subtitle.toLowerCase().includes(q)
      );
    }
    return items;
  }, [allItems, typeFilter, statusFilter, search]);

  const groups = useMemo(() => groupByDate(filtered), [filtered]);

  const activeCount = allItems.filter((i) =>
    i.type === "food" ? FOOD_ACTIVE.has(i.status) : TICKET_ACTIVE.has(i.status)
  ).length;

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 16 }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "20px 16px 14px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 14 }}>
          <div>
            <h1 style={{ fontSize: 20, fontWeight: 900, color: "#0f172a", margin: 0 }}>Activity</h1>
            <div style={{ fontSize: 12, color: "#64748b", marginTop: 2 }}>
              {allItems.length} transaction{allItems.length !== 1 ? "s" : ""}
              {activeCount > 0 && (
                <span style={{ marginLeft: 8, fontSize: 10, fontWeight: 800, padding: "2px 7px", borderRadius: 5, background: `${GREEN}15`, color: GREEN, textTransform: "uppercase", letterSpacing: 0.4 }}>
                  {activeCount} active
                </span>
              )}
            </div>
          </div>
        </div>

        {/* Search */}
        <div style={{ position: "relative", marginBottom: 12 }}>
          <i className="fa-solid fa-magnifying-glass" style={{ position: "absolute", left: 12, top: "50%", transform: "translateY(-50%)", fontSize: 13, color: "#94a3b8" }} />
          <input
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Search orders, events..."
            style={{ width: "100%", padding: "9px 12px 9px 36px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 13, fontFamily: "inherit", outline: "none", boxSizing: "border-box", background: "#f8fafc" }}
          />
          {search && (
            <button
              onClick={() => setSearch("")}
              style={{ position: "absolute", right: 10, top: "50%", transform: "translateY(-50%)", background: "none", border: "none", cursor: "pointer", padding: 4 }}
            >
              <i className="fa-solid fa-xmark" style={{ fontSize: 12, color: "#94a3b8" }} />
            </button>
          )}
        </div>

        {/* Type filter chips */}
        <div style={{ display: "flex", gap: 6, marginBottom: 8 }}>
          {TYPE_FILTERS.map((f) => (
            <button
              key={f.key}
              onClick={() => setTypeFilter(f.key)}
              style={{
                display: "flex", alignItems: "center", gap: 5,
                padding: "6px 12px", borderRadius: 20, border: "none",
                fontFamily: "inherit", fontSize: 12, fontWeight: 700, cursor: "pointer",
                background: typeFilter === f.key ? GREEN : "#f1f5f9",
                color: typeFilter === f.key ? "#fff" : "#64748b",
                transition: "all 0.15s",
              }}
            >
              <i className={`fa-solid ${f.icon}`} style={{ fontSize: 11 }} />
              {f.label}
            </button>
          ))}
        </div>

        {/* Status filter pills */}
        <div style={{ display: "flex", gap: 6, overflowX: "auto", paddingBottom: 2 }}>
          {STATUS_FILTERS.map((f) => (
            <button
              key={f.key}
              onClick={() => setStatusFilter(f.key)}
              style={{
                flexShrink: 0, padding: "5px 12px", borderRadius: 20,
                border: `1.5px solid ${statusFilter === f.key ? GREEN : "#e2e8f0"}`,
                fontFamily: "inherit", fontSize: 11, fontWeight: 700, cursor: "pointer",
                background: statusFilter === f.key ? `${GREEN}10` : "#fff",
                color: statusFilter === f.key ? GREEN : "#64748b",
                transition: "all 0.15s",
                whiteSpace: "nowrap",
              }}
            >
              {f.label}
            </button>
          ))}
        </div>
      </div>

      {/* Content */}
      <div style={{ padding: "12px 16px" }}>
        {loading && (
          <div style={{ display: "flex", alignItems: "center", justifyContent: "center", height: 140, color: "#94a3b8", fontSize: 13, gap: 8 }}>
            <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 16 }} />
            Loading activity...
          </div>
        )}

        {!loading && filtered.length === 0 && (
          <div style={{ display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", height: 200, gap: 12, color: "#94a3b8" }}>
            <i className="fa-solid fa-clock-rotate-left" style={{ fontSize: 40, color: "#e2e8f0" }} />
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>No activity found</div>
            <div style={{ fontSize: 13, textAlign: "center", maxWidth: 220 }}>
              {search ? "Try a different search term" : "Your orders and bookings will appear here"}
            </div>
          </div>
        )}

        {!loading && groups.map(({ label, items }) => (
          <div key={label} style={{ marginBottom: 8 }}>
            <div style={{ fontSize: 10, fontWeight: 800, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1, marginBottom: 8, marginTop: 4 }}>
              {label}
            </div>
            {items.map((item) => (
              <ActivityCard
                key={`${item.type}-${item.id}`}
                item={item}
                onClick={() => navigate(item.href)}
              />
            ))}
          </div>
        ))}
      </div>
    </div>
  );
}
