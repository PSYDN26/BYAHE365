import { useState, useEffect, useCallback } from "react";
import { getNotifications, markNotificationsRead, Notification } from "../lib/api";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const TYPE_FILTERS = [
  { key: "all",     label: "All",      icon: "fa-bell" },
  { key: "booking", label: "Bookings", icon: "fa-ticket" },
  { key: "order",   label: "Orders",   icon: "fa-bag-shopping" },
  { key: "kyc",     label: "KYC",      icon: "fa-shield-halved" },
  { key: "payment", label: "Payments", icon: "fa-peso-sign" },
  { key: "system",  label: "System",   icon: "fa-circle-info" },
];

const TYPE_META: Record<string, { icon: string; color: string; bg: string }> = {
  booking: { icon: "fa-ticket",          color: ORANGE,    bg: `${ORANGE}15` },
  order:   { icon: "fa-bag-shopping",    color: "#2563eb", bg: "#eff6ff" },
  kyc:     { icon: "fa-shield-halved",   color: GREEN,     bg: `${GREEN}12` },
  payment: { icon: "fa-peso-sign",       color: "#16a34a", bg: "#dcfce7" },
  system:  { icon: "fa-circle-info",     color: "#64748b", bg: "#f1f5f9" },
};

function getTypeMeta(type: string) {
  return TYPE_META[type] ?? TYPE_META.system;
}

function timeAgo(iso: string): string {
  const diff = Date.now() - new Date(iso).getTime();
  const m = Math.floor(diff / 60000);
  if (m < 1)  return "Just now";
  if (m < 60) return `${m}m ago`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h}h ago`;
  const d = Math.floor(h / 24);
  if (d === 1) return "Yesterday";
  if (d < 7)  return `${d}d ago`;
  return new Date(iso).toLocaleDateString("en-PH", { month: "short", day: "numeric" });
}

function groupByDate(notifications: Notification[]): { label: string; items: Notification[] }[] {
  const today = new Date(); today.setHours(0, 0, 0, 0);
  const yesterday = new Date(today); yesterday.setDate(yesterday.getDate() - 1);

  const groups: Record<string, Notification[]> = { Today: [], Yesterday: [], Earlier: [] };
  for (const n of notifications) {
    const d = new Date(n.created_at); d.setHours(0, 0, 0, 0);
    if (d.getTime() === today.getTime()) groups.Today.push(n);
    else if (d.getTime() === yesterday.getTime()) groups.Yesterday.push(n);
    else groups.Earlier.push(n);
  }
  return Object.entries(groups)
    .filter(([, items]) => items.length > 0)
    .map(([label, items]) => ({ label, items }));
}

export default function NotificationsPage() {
  const [notifications, setNotifications] = useState<Notification[]>([]);
  const [loading, setLoading] = useState(true);
  const [filter, setFilter] = useState("all");
  const [markingAll, setMarkingAll] = useState(false);

  const load = useCallback(() => {
    setLoading(true);
    getNotifications({ limit: 50 })
      .then((r) => setNotifications(r.notifications))
      .catch(() => {})
      .finally(() => setLoading(false));
  }, []);

  useEffect(() => { load(); }, [load]);

  const filtered = filter === "all"
    ? notifications
    : notifications.filter((n) => n.type === filter);

  const unread = notifications.filter((n) => !n.read_at).length;

  async function handleMarkAll() {
    setMarkingAll(true);
    try {
      await markNotificationsRead("all");
      setNotifications((prev) => prev.map((n) => ({ ...n, read_at: n.read_at ?? new Date().toISOString() })));
    } catch { /* swallow */ } finally {
      setMarkingAll(false);
    }
  }

  async function handleMarkOne(id: string) {
    try {
      await markNotificationsRead(id);
      setNotifications((prev) =>
        prev.map((n) => n.id === id ? { ...n, read_at: new Date().toISOString() } : n)
      );
    } catch { /* swallow */ }
  }

  const groups = groupByDate(filtered);

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>

      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #e2e8f0", padding: "24px 20px 16px" }}>
        <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between" }}>
          <div>
            <h1 style={{ fontSize: 22, fontWeight: 900, color: "#0f172a", margin: "0 0 2px" }}>Notifications</h1>
            <p style={{ fontSize: 13, color: "#64748b", margin: 0 }}>
              {unread > 0 ? `${unread} unread` : "All caught up"}
            </p>
          </div>
          {unread > 0 && (
            <button
              onClick={handleMarkAll}
              disabled={markingAll}
              style={{
                background: "transparent", border: `1.5px solid ${GREEN}40`,
                borderRadius: 10, padding: "7px 13px", fontSize: 12, fontWeight: 700,
                color: GREEN, cursor: markingAll ? "not-allowed" : "pointer",
                opacity: markingAll ? 0.6 : 1, fontFamily: "inherit",
              }}
            >
              {markingAll ? "Marking…" : "Mark all read"}
            </button>
          )}
        </div>

        {/* Type filter pills */}
        <div style={{ display: "flex", gap: 8, marginTop: 14, overflowX: "auto", scrollbarWidth: "none" }}>
          {TYPE_FILTERS.map((f) => {
            const active = filter === f.key;
            return (
              <button
                key={f.key}
                onClick={() => setFilter(f.key)}
                style={{
                  flexShrink: 0, display: "flex", alignItems: "center", gap: 5,
                  padding: "7px 13px", borderRadius: 10, border: active ? "none" : "1.5px solid #e2e8f0",
                  background: active ? GREEN : "#fff", color: active ? "#fff" : "#64748b",
                  fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit",
                  transition: "all 0.15s",
                }}
              >
                <i className={`fa-solid ${f.icon}`} style={{ fontSize: 10 }} />
                {f.label}
              </button>
            );
          })}
        </div>
      </div>

      {/* Loading */}
      {loading && (
        <div style={{ display: "flex", justifyContent: "center", padding: "60px 0" }}>
          <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 24, color: GREEN }} />
        </div>
      )}

      {/* Empty state */}
      {!loading && filtered.length === 0 && (
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center", padding: "72px 32px", textAlign: "center" }}>
          <div style={{ width: 80, height: 80, borderRadius: 24, background: `${GREEN}10`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 20 }}>
            <i className="fa-regular fa-bell" style={{ fontSize: 32, color: `${GREEN}60` }} />
          </div>
          <div style={{ fontSize: 17, fontWeight: 800, color: "#0f172a", marginBottom: 8 }}>
            {filter === "all" ? "All caught up" : "No notifications here"}
          </div>
          <div style={{ fontSize: 13, color: "#64748b", lineHeight: 1.6, maxWidth: 260 }}>
            {filter === "all"
              ? "You'll see booking confirmations, event reminders, and account updates here."
              : `No ${filter} notifications yet.`}
          </div>
        </div>
      )}

      {/* Notification groups */}
      {!loading && groups.length > 0 && (
        <div style={{ padding: "16px 16px 0" }}>
          {groups.map(({ label, items }) => (
            <div key={label} style={{ marginBottom: 20 }}>
              <div style={{ fontSize: 11, fontWeight: 800, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8, marginBottom: 10, paddingLeft: 4 }}>
                {label}
              </div>
              <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
                {items.map((n) => {
                  const meta = getTypeMeta(n.type);
                  const isUnread = !n.read_at;
                  return (
                    <div
                      key={n.id}
                      onClick={() => isUnread && handleMarkOne(n.id)}
                      style={{
                        background: isUnread ? "#fff" : "#f8fafc",
                        borderRadius: 16,
                        padding: "14px 16px",
                        display: "flex",
                        gap: 14,
                        alignItems: "flex-start",
                        boxShadow: isUnread ? "0 2px 12px rgba(0,0,0,0.07)" : "none",
                        border: isUnread ? "1.5px solid rgba(15,92,77,0.08)" : "1px solid #e8edf2",
                        cursor: isUnread ? "pointer" : "default",
                        transition: "box-shadow 0.15s",
                      }}
                    >
                      {/* Icon */}
                      <div style={{ width: 42, height: 42, borderRadius: 13, background: meta.bg, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
                        <i className={`fa-solid ${meta.icon}`} style={{ fontSize: 16, color: meta.color }} />
                      </div>

                      {/* Content */}
                      <div style={{ flex: 1, minWidth: 0 }}>
                        <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 8 }}>
                          <div style={{ fontSize: 13, fontWeight: isUnread ? 800 : 600, color: "#0f172a", lineHeight: 1.3 }}>{n.title}</div>
                          <div style={{ display: "flex", alignItems: "center", gap: 5, flexShrink: 0 }}>
                            <span style={{ fontSize: 11, color: "#94a3b8", whiteSpace: "nowrap" }}>{timeAgo(n.created_at)}</span>
                            {isUnread && <div style={{ width: 7, height: 7, borderRadius: "50%", background: GREEN, flexShrink: 0 }} />}
                          </div>
                        </div>
                        <div style={{ fontSize: 12, color: "#64748b", marginTop: 3, lineHeight: 1.5 }}>{n.body}</div>
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
