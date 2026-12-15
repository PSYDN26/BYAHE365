import { useState, useEffect, useRef } from "react";
import { useNavigate } from "../lib/router";
import { getMerchantOrders, Order, OrderStatus } from "../lib/foodApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const TABS: { key: string; label: string; statuses: OrderStatus[] }[] = [
  { key: "new", label: "New", statuses: ["pending"] },
  { key: "active", label: "In Progress", statuses: ["accepted", "preparing", "ready", "assigned", "on_the_way"] },
  { key: "done", label: "Done", statuses: ["delivered", "cancelled"] },
];

const STATUS_COLORS: Record<string, string> = {
  pending: ORANGE,
  accepted: "#2563eb",
  preparing: "#d97706",
  ready: GREEN,
  assigned: "#7c3aed",
  on_the_way: "#0891b2",
  delivered: GREEN,
  cancelled: "#dc2626",
};

export default function MerchantOrdersPage() {
  const navigate = useNavigate();
  const [orders, setOrders] = useState<Order[]>([]);
  const [tab, setTab] = useState("new");
  const [loading, setLoading] = useState(true);
  const pollingRef = useRef<ReturnType<typeof setInterval> | null>(null);

  useEffect(() => {
    load();
    pollingRef.current = setInterval(load, 10000);
    return () => { if (pollingRef.current) clearInterval(pollingRef.current); };
  }, []);

  async function load() {
    try {
      const res = await getMerchantOrders();
      setOrders(res.orders);
    } finally {
      setLoading(false);
    }
  }

  const currentTab = TABS.find((t) => t.key === tab)!;
  const filtered = orders.filter((o) => currentTab.statuses.includes(o.status as OrderStatus));
  const newCount = orders.filter((o) => o.status === "pending").length;

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 80 }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "20px 16px 0" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 14 }}>
          <h1 style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", margin: 0 }}>Orders</h1>
          <button onClick={load} style={{ width: 36, height: 36, borderRadius: 10, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
            <i className="fa-solid fa-arrows-rotate" style={{ fontSize: 14, color: GREEN }} />
          </button>
        </div>
        <div style={{ display: "flex", gap: 0 }}>
          {TABS.map((t) => (
            <button
              key={t.key}
              onClick={() => setTab(t.key)}
              style={{ flex: 1, padding: "10px 0", border: "none", background: "none", fontWeight: tab === t.key ? 800 : 600, fontSize: 13, color: tab === t.key ? GREEN : "#64748b", cursor: "pointer", fontFamily: "inherit", borderBottom: tab === t.key ? `2px solid ${GREEN}` : "2px solid transparent", position: "relative" }}
            >
              {t.label}
              {t.key === "new" && newCount > 0 && (
                <span style={{ marginLeft: 6, background: ORANGE, color: "#fff", fontSize: 10, fontWeight: 900, padding: "2px 6px", borderRadius: 10 }}>{newCount}</span>
              )}
            </button>
          ))}
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {loading && (
          <div style={{ textAlign: "center", padding: "48px 0" }}>
            <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 24, color: GREEN }} />
          </div>
        )}

        {!loading && filtered.length === 0 && (
          <div style={{ textAlign: "center", padding: "48px 0", color: "#94a3b8", fontSize: 14 }}>
            No {tab === "new" ? "new" : tab === "done" ? "completed" : "in-progress"} orders
          </div>
        )}

        {filtered.map((order) => (
          <div
            key={order.id}
            onClick={() => navigate(`/merchant/orders/${order.id}`)}
            style={{ background: "#fff", borderRadius: 14, padding: "14px 16px", marginBottom: 10, cursor: "pointer", boxShadow: "0 1px 4px rgba(0,0,0,0.06)" }}
          >
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", marginBottom: 8 }}>
              <div>
                <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>#{order.id.slice(0, 8).toUpperCase()}</div>
                <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2 }}>
                  {new Date(order.created_at).toLocaleTimeString("en-PH", { hour: "2-digit", minute: "2-digit" })}
                  {" · "}
                  {order.items.length} item{order.items.length !== 1 ? "s" : ""}
                </div>
              </div>
              <div style={{ padding: "4px 10px", borderRadius: 20, background: `${STATUS_COLORS[order.status] || GREEN}15`, fontSize: 11, fontWeight: 800, color: STATUS_COLORS[order.status] || GREEN, textTransform: "capitalize" }}>
                {order.status.replace("_", " ")}
              </div>
            </div>
            <div style={{ fontSize: 12, color: "#64748b", marginBottom: 8 }}>
              {order.items.map((i) => `${i.item_name} ×${i.quantity}`).join(", ")}
            </div>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
              <div style={{ fontSize: 13, fontWeight: 800, color: GREEN }}>₱{Number(order.total).toLocaleString()}</div>
              <i className="fa-solid fa-chevron-right" style={{ color: "#cbd5e1", fontSize: 12 }} />
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
