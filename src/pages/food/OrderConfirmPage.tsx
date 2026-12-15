import { useEffect, useState } from "react";
import { useNavigate, useLocation } from "../../lib/router";
import { getOrderDetail, Order } from "../../lib/foodApi";

const GREEN = "#0F5C4D";

export default function OrderConfirmPage() {
  const navigate = useNavigate();
  const location = useLocation();
  // path: /food/order/:id/confirm
  const id = location.pathname.split("/")[3];
  const [order, setOrder] = useState<Order | null>(null);

  useEffect(() => {
    getOrderDetail(id).then((r) => setOrder(r.order)).catch(() => {});
  }, [id]);

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", padding: "32px 24px", textAlign: "center" }}>
      <div style={{ width: 90, height: 90, borderRadius: "50%", background: `${GREEN}15`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 20 }}>
        <i className="fa-solid fa-circle-check" style={{ fontSize: 48, color: GREEN }} />
      </div>
      <h1 style={{ fontSize: 22, fontWeight: 900, color: "#0f172a", margin: "0 0 8px" }}>Order Placed!</h1>
      <p style={{ fontSize: 14, color: "#64748b", margin: "0 0 24px", lineHeight: 1.6, maxWidth: 280 }}>
        {order?.restaurant?.name
          ? `Your order from ${order.restaurant.name} is being confirmed by the restaurant.`
          : "Your order has been placed. Waiting for the restaurant to confirm."}
      </p>
      {order && (
        <div style={{ background: "#fff", borderRadius: 14, padding: "14px 20px", marginBottom: 24, width: "100%", maxWidth: 320, boxSizing: "border-box", border: "1px solid #f1f5f9" }}>
          <div style={{ fontSize: 12, color: "#94a3b8", marginBottom: 4 }}>Order ID</div>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", fontFamily: "monospace" }}>{order.id.slice(0, 8).toUpperCase()}</div>
          <div style={{ marginTop: 10, display: "flex", justifyContent: "space-between", fontSize: 13 }}>
            <span style={{ color: "#64748b" }}>Total</span>
            <span style={{ fontWeight: 800, color: GREEN }}>₱{Number(order.total).toLocaleString()}</span>
          </div>
        </div>
      )}
      <button
        onClick={() => navigate(`/food/order/${id}`)}
        style={{ width: "100%", maxWidth: 320, background: GREEN, color: "#fff", border: "none", borderRadius: 14, padding: "14px", fontWeight: 800, fontSize: 15, cursor: "pointer", fontFamily: "inherit", marginBottom: 12 }}
      >
        Track Order
      </button>
      <button
        onClick={() => navigate("/food")}
        style={{ width: "100%", maxWidth: 320, background: "transparent", color: "#64748b", border: "1.5px solid #e2e8f0", borderRadius: 14, padding: "14px", fontWeight: 700, fontSize: 14, cursor: "pointer", fontFamily: "inherit" }}
      >
        Back to Food
      </button>
    </div>
  );
}
