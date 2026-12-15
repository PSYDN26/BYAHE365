import { useState, useEffect } from "react";
import { useNavigate } from "../../lib/router";
import { getMyOrders, Order, OrderStatus } from "../../lib/foodApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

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

const STATUS_LABELS: Record<string, string> = {
  pending: "Waiting",
  accepted: "Confirmed",
  preparing: "Preparing",
  ready: "Ready",
  assigned: "Rider Assigned",
  on_the_way: "On the Way",
  delivered: "Delivered",
  cancelled: "Cancelled",
};

const ACTIVE_STATUSES: OrderStatus[] = ["pending", "accepted", "preparing", "ready", "assigned", "on_the_way"];

export default function MyOrdersPage() {
  const navigate = useNavigate();
  const [orders, setOrders] = useState<Order[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  useEffect(() => {
    getMyOrders()
      .then((r) => setOrders(r.orders))
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  const active = orders.filter((o) => ACTIVE_STATUSES.includes(o.status as OrderStatus));
  const past = orders.filter((o) => !ACTIVE_STATUSES.includes(o.status as OrderStatus));

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 80 }}>
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "20px 16px 16px", display: "flex", alignItems: "center", gap: 12 }}>
        <button onClick={() => navigate("/food")} style={{ width: 36, height: 36, borderRadius: 10, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <i className="fa-solid fa-arrow-left" style={{ color: "#0f172a", fontSize: 14 }} />
        </button>
        <h1 style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", margin: 0 }}>My Orders</h1>
      </div>

      <div style={{ padding: "16px" }}>
        {loading && (
          <div style={{ textAlign: "center", padding: "48px 0" }}>
            <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 24, color: GREEN }} />
          </div>
        )}

        {error && (
          <div style={{ background: "#fef2f2", border: "1px solid #fecaca", borderRadius: 12, padding: "12px 16px", color: "#dc2626", fontSize: 13 }}>{error}</div>
        )}

        {!loading && !error && orders.length === 0 && (
          <div style={{ textAlign: "center", padding: "60px 32px" }}>
            <div style={{ width: 72, height: 72, borderRadius: 20, background: `${GREEN}12`, display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 16px" }}>
              <i className="fa-solid fa-bag-shopping" style={{ fontSize: 28, color: `${GREEN}80` }} />
            </div>
            <div style={{ fontSize: 16, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No orders yet</div>
            <div style={{ fontSize: 13, color: "#64748b", marginBottom: 20 }}>Order from a restaurant to get started</div>
            <button onClick={() => navigate("/food")} style={{ background: GREEN, color: "#fff", border: "none", borderRadius: 12, padding: "12px 24px", fontWeight: 700, fontSize: 14, cursor: "pointer", fontFamily: "inherit" }}>Browse Restaurants</button>
          </div>
        )}

        {active.length > 0 && (
          <div style={{ marginBottom: 20 }}>
            <div style={{ fontSize: 12, fontWeight: 800, color: "#94a3b8", textTransform: "uppercase", letterSpacing: "0.05em", marginBottom: 10 }}>Active Orders</div>
            {active.map((order) => <OrderCard key={order.id} order={order} onClick={() => navigate(`/food/order/${order.id}`)} />)}
          </div>
        )}

        {past.length > 0 && (
          <div>
            <div style={{ fontSize: 12, fontWeight: 800, color: "#94a3b8", textTransform: "uppercase", letterSpacing: "0.05em", marginBottom: 10 }}>Past Orders</div>
            {past.map((order) => <OrderCard key={order.id} order={order} onClick={() => navigate(`/food/order/${order.id}`)} />)}
          </div>
        )}
      </div>
    </div>
  );
}

function OrderCard({ order, onClick }: { order: Order; onClick: () => void }) {
  const [hovered, setHovered] = useState(false);
  return (
    <div
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => setHovered(false)}
      onClick={onClick}
      style={{ background: "#fff", borderRadius: 14, padding: "14px 16px", marginBottom: 10, cursor: "pointer", boxShadow: hovered ? "0 4px 16px rgba(0,0,0,0.08)" : "0 1px 4px rgba(0,0,0,0.06)", transition: "all 0.2s" }}
    >
      <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", marginBottom: 8 }}>
        <div>
          <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>{order.restaurant?.name ?? "Restaurant"}</div>
          <div style={{ fontSize: 12, color: "#94a3b8", marginTop: 2 }}>#{order.id.slice(0, 8).toUpperCase()}</div>
        </div>
        <div style={{ padding: "4px 10px", borderRadius: 20, background: `${STATUS_COLORS[order.status] || GREEN}15`, fontSize: 11, fontWeight: 800, color: STATUS_COLORS[order.status] || GREEN }}>
          {STATUS_LABELS[order.status]}
        </div>
      </div>
      <div style={{ fontSize: 12, color: "#64748b", marginBottom: 8 }}>
        {order.items.map((i) => `${i.item_name} ×${i.quantity}`).join(", ")}
      </div>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <div style={{ fontSize: 13, fontWeight: 800, color: GREEN }}>₱{Number(order.total).toLocaleString()}</div>
        <div style={{ fontSize: 11, color: "#94a3b8" }}>{new Date(order.created_at).toLocaleDateString("en-PH", { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" })}</div>
      </div>
    </div>
  );
}
