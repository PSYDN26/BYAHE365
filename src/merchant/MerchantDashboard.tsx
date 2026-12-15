import { useState, useEffect } from "react";
import { useNavigate } from "../lib/router";
import { getMerchantOrders, getMerchantRestaurant, Order, Restaurant } from "../lib/foodApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

export default function MerchantDashboard() {
  const navigate = useNavigate();
  const [restaurant, setRestaurant] = useState<Restaurant | null>(null);
  const [orders, setOrders] = useState<Order[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    Promise.all([
      getMerchantRestaurant().then((r) => setRestaurant(r.restaurant)),
      getMerchantOrders("active").then((r) => setOrders(r.orders)),
    ]).finally(() => setLoading(false));
  }, []);

  const todayOrders = orders.filter((o) => {
    const d = new Date(o.created_at);
    const now = new Date();
    return d.toDateString() === now.toDateString();
  });

  const todayRevenue = todayOrders.reduce((sum, o) => sum + Number(o.total), 0);
  const activeOrders = orders.filter((o) => ["pending", "accepted", "preparing", "ready", "assigned", "on_the_way"].includes(o.status));

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 80 }}>
      {/* Header */}
      <div style={{ background: GREEN, padding: "24px 16px 20px" }}>
        <div style={{ fontSize: 13, color: "rgba(255,255,255,0.7)", marginBottom: 2 }}>Merchant Dashboard</div>
        <h1 style={{ fontSize: 20, fontWeight: 900, color: "#fff", margin: "0 0 2px" }}>
          {restaurant?.name ?? "My Restaurant"}
        </h1>
        {restaurant && (
          <div style={{ fontSize: 12, color: "rgba(255,255,255,0.7)", display: "flex", alignItems: "center", gap: 6 }}>
            <span style={{ padding: "2px 8px", borderRadius: 8, background: restaurant.status === "active" ? "rgba(255,255,255,0.2)" : "rgba(220,38,38,0.3)", fontSize: 11, fontWeight: 800 }}>
              {restaurant.status.toUpperCase()}
            </span>
            {restaurant.municipality}
          </div>
        )}
      </div>

      <div style={{ padding: "16px" }}>
        {!loading && !restaurant && (
          <div style={{ background: "#fff7ed", border: "1px solid #fed7aa", borderRadius: 14, padding: "16px", marginBottom: 16 }}>
            <div style={{ fontSize: 14, fontWeight: 800, color: "#92400e", marginBottom: 6 }}>Set up your restaurant</div>
            <div style={{ fontSize: 13, color: "#78350f", marginBottom: 12 }}>You haven't created your restaurant profile yet.</div>
            <button onClick={() => navigate("/merchant/restaurant")} style={{ background: ORANGE, color: "#fff", border: "none", borderRadius: 10, padding: "10px 20px", fontWeight: 700, fontSize: 13, cursor: "pointer", fontFamily: "inherit" }}>
              Set Up Restaurant
            </button>
          </div>
        )}

        {/* Stats */}
        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr 1fr", gap: 10, marginBottom: 16 }}>
          {[
            { label: "Active Orders", value: activeOrders.length, icon: "fa-fire", color: ORANGE },
            { label: "Today's Orders", value: todayOrders.length, icon: "fa-receipt", color: "#2563eb" },
            { label: "Today's Revenue", value: `₱${todayRevenue.toLocaleString()}`, icon: "fa-peso-sign", color: GREEN },
          ].map((stat) => (
            <div key={stat.label} style={{ background: "#fff", borderRadius: 14, padding: "14px 12px", textAlign: "center", boxShadow: "0 1px 4px rgba(0,0,0,0.06)" }}>
              <i className={`fa-solid ${stat.icon}`} style={{ fontSize: 20, color: stat.color, marginBottom: 6, display: "block" }} />
              <div style={{ fontSize: 16, fontWeight: 900, color: "#0f172a", marginBottom: 2 }}>{stat.value}</div>
              <div style={{ fontSize: 10, color: "#94a3b8", fontWeight: 700, lineHeight: 1.2 }}>{stat.label}</div>
            </div>
          ))}
        </div>

        {/* Quick actions */}
        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10, marginBottom: 16 }}>
          {[
            { icon: "fa-bag-shopping", label: "Live Orders", sub: `${activeOrders.length} active`, path: "/merchant/orders", color: ORANGE },
            { icon: "fa-utensils", label: "Manage Menu", sub: "Add & edit items", path: "/merchant/menu", color: "#2563eb" },
            { icon: "fa-store", label: "Restaurant", sub: "Edit profile", path: "/merchant/restaurant", color: GREEN },
            { icon: "fa-clock", label: "Hours", sub: "Set schedule", path: "/merchant/restaurant", color: "#7c3aed" },
          ].map((a) => (
            <button
              key={a.label}
              onClick={() => navigate(a.path)}
              style={{ background: "#fff", borderRadius: 14, padding: "16px 14px", border: "none", cursor: "pointer", textAlign: "left", fontFamily: "inherit", boxShadow: "0 1px 4px rgba(0,0,0,0.06)" }}
            >
              <div style={{ width: 40, height: 40, borderRadius: 12, background: `${a.color}15`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 10 }}>
                <i className={`fa-solid ${a.icon}`} style={{ fontSize: 18, color: a.color }} />
              </div>
              <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 2 }}>{a.label}</div>
              <div style={{ fontSize: 11, color: "#94a3b8" }}>{a.sub}</div>
            </button>
          ))}
        </div>

        {/* Recent active orders */}
        {activeOrders.length > 0 && (
          <div>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 10 }}>
              <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a" }}>Active Orders</div>
              <button onClick={() => navigate("/merchant/orders")} style={{ background: "none", border: "none", color: GREEN, fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>See all</button>
            </div>
            {activeOrders.slice(0, 3).map((order) => (
              <div
                key={order.id}
                onClick={() => navigate(`/merchant/orders/${order.id}`)}
                style={{ background: "#fff", borderRadius: 12, padding: "12px 14px", marginBottom: 8, cursor: "pointer", display: "flex", justifyContent: "space-between", alignItems: "center" }}
              >
                <div>
                  <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a" }}>#{order.id.slice(0, 8).toUpperCase()}</div>
                  <div style={{ fontSize: 11, color: "#64748b" }}>{order.items.length} item{order.items.length !== 1 ? "s" : ""} · ₱{Number(order.total).toLocaleString()}</div>
                </div>
                <div style={{ padding: "4px 10px", borderRadius: 20, background: `${ORANGE}15`, fontSize: 11, fontWeight: 800, color: ORANGE, textTransform: "capitalize" }}>
                  {order.status}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
