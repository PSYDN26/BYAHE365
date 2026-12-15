import { useState, useEffect, useRef } from "react";
import { useNavigate, useLocation } from "../lib/router";
import { getMerchantOrderDetail, setOrderStatus, Order, OrderStatus } from "../lib/foodApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const PREP_TIMES = [5, 10, 15, 20, 25, 30];

const STATUS_LABELS: Record<string, string> = {
  pending: "Waiting for Confirmation",
  accepted: "Accepted",
  preparing: "Preparing",
  ready: "Ready for Pickup",
  assigned: "Rider Assigned",
  on_the_way: "On the Way",
  delivered: "Delivered",
  cancelled: "Cancelled",
};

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

export default function MerchantOrderDetailPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const id = location.pathname.replace("/merchant/orders/", "");

  const [order, setOrder] = useState<Order | null>(null);
  const [loading, setLoading] = useState(true);
  const [updating, setUpdating] = useState(false);
  const [showPrepModal, setShowPrepModal] = useState(false);
  const [selectedPrep, setSelectedPrep] = useState(15);
  const [error, setError] = useState("");

  const pollRef = useRef<ReturnType<typeof setInterval> | null>(null);

  function stopPolling() {
    if (pollRef.current) {
      clearInterval(pollRef.current);
      pollRef.current = null;
    }
  }

  useEffect(() => {
    getMerchantOrderDetail(id).then((r) => setOrder(r.order)).finally(() => setLoading(false));
    return () => stopPolling();
  }, [id]);

  // Poll order status while waiting for a rider to accept
  useEffect(() => {
    if (!order) return;
    const needsPoll = order.status === "ready";
    if (needsPoll && !pollRef.current) {
      pollRef.current = setInterval(async () => {
        try {
          const r = await getMerchantOrderDetail(id);
          setOrder(r.order);
          if (r.order.status !== "ready") stopPolling();
        } catch {}
      }, 4000);
    } else if (!needsPoll) {
      stopPolling();
    }
  }, [order?.status]);

  async function advance(status: OrderStatus, extra?: { est_prep_minutes?: number }) {
    if (!order) return;
    setUpdating(true);
    setError("");
    try {
      const res = await setOrderStatus(order.id, status, extra);
      setOrder(res.order);
    } catch (e: any) {
      setError(e.message);
    } finally {
      setUpdating(false);
    }
  }

  async function handleAccept() {
    setShowPrepModal(false);
    await advance("accepted", { est_prep_minutes: selectedPrep });
  }

  if (loading) return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", alignItems: "center", justifyContent: "center" }}>
      <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 28, color: GREEN }} />
    </div>
  );

  if (!order) return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", alignItems: "center", justifyContent: "center" }}>
      <div style={{ fontSize: 15, color: "#64748b" }}>Order not found</div>
    </div>
  );

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 100 }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "16px 16px 14px", display: "flex", alignItems: "center", gap: 12 }}>
        <button onClick={() => navigate("/merchant/orders")} style={{ width: 36, height: 36, borderRadius: 10, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <i className="fa-solid fa-arrow-left" style={{ color: "#0f172a", fontSize: 14 }} />
        </button>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 16, fontWeight: 900, color: "#0f172a" }}>Order #{order.id.slice(0, 8).toUpperCase()}</div>
          <div style={{ fontSize: 12, color: "#64748b" }}>{new Date(order.created_at).toLocaleString("en-PH")}</div>
        </div>
        <div style={{ padding: "4px 12px", borderRadius: 20, background: `${STATUS_COLORS[order.status] || GREEN}15`, fontSize: 12, fontWeight: 800, color: STATUS_COLORS[order.status] || GREEN }}>
          {STATUS_LABELS[order.status]}
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {error && <div style={{ background: "#fef2f2", border: "1px solid #fecaca", borderRadius: 10, padding: "10px 14px", marginBottom: 12, color: "#dc2626", fontSize: 13 }}>{error}</div>}

        {/* Items */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 12 }}>Order Items</div>
          {order.items.map((item, i) => (
            <div key={i} style={{ display: "flex", justifyContent: "space-between", marginBottom: 8, fontSize: 13 }}>
              <span style={{ color: "#0f172a" }}>{item.item_name} × {item.quantity}</span>
              <span style={{ fontWeight: 700, color: GREEN }}>₱{(Number(item.unit_price) * item.quantity).toLocaleString()}</span>
            </div>
          ))}
          <div style={{ borderTop: "1px solid #f1f5f9", paddingTop: 10, marginTop: 4, display: "flex", justifyContent: "space-between" }}>
            <span style={{ fontSize: 14, fontWeight: 900, color: "#0f172a" }}>Total</span>
            <span style={{ fontSize: 14, fontWeight: 900, color: GREEN }}>₱{Number(order.total).toLocaleString()}</span>
          </div>
        </div>

        {/* Delivery */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 8 }}>Delivery Address</div>
          <div style={{ fontSize: 13, color: "#64748b", lineHeight: 1.5 }}>
            {order.delivery_address.street}
            {order.delivery_address.notes && <><br /><em>{order.delivery_address.notes}</em></>}
          </div>
          {order.special_instructions && (
            <>
              <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", margin: "12px 0 6px" }}>Special Instructions</div>
              <div style={{ fontSize: 13, color: "#64748b" }}>{order.special_instructions}</div>
            </>
          )}
        </div>

        {/* Prep time */}
        {order.est_prep_minutes && (
          <div style={{ background: "#fff7ed", borderRadius: 14, padding: "12px 16px", marginBottom: 12, border: "1px solid #fed7aa", display: "flex", alignItems: "center", gap: 10 }}>
            <i className="fa-solid fa-clock" style={{ color: ORANGE }} />
            <div style={{ fontSize: 13, color: "#92400e" }}>Prep time: <strong>{order.est_prep_minutes} min</strong></div>
          </div>
        )}

        {/* Auto-assignment status banner (shown while status = ready) */}
        {order.status === "ready" && (
          <div style={{ background: "#f0f9ff", borderRadius: 14, padding: "14px 16px", marginBottom: 12, border: "1px solid #bae6fd", display: "flex", alignItems: "center", gap: 12 }}>
            <div style={{ width: 36, height: 36, borderRadius: "50%", background: "#0ea5e910", display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
              <i className="fa-solid fa-motorcycle" style={{ color: "#0ea5e9", fontSize: 16 }} />
            </div>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 13, fontWeight: 800, color: "#0c4a6e", marginBottom: 2, display: "flex", alignItems: "center", gap: 6 }}>
                Finding a nearby rider
                <span style={{ display: "inline-flex", gap: 3 }}>
                  {[0, 1, 2].map((i) => (
                    <span key={i} style={{ width: 5, height: 5, borderRadius: "50%", background: "#0ea5e9", display: "inline-block", animation: `pulse 1.2s ease-in-out ${i * 0.2}s infinite` }} />
                  ))}
                </span>
              </div>
              <div style={{ fontSize: 12, color: "#0369a1" }}>Nearby riders are being notified automatically. This usually takes under a minute.</div>
            </div>
          </div>
        )}

        {/* Rider info once assigned */}
        {order.rider_name && (
          <div style={{ background: "#f0fdf4", borderRadius: 14, padding: "14px 16px", marginBottom: 12, border: "1px solid #bbf7d0", display: "flex", alignItems: "center", gap: 12 }}>
            <div style={{ width: 36, height: 36, borderRadius: "50%", background: `${GREEN}15`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
              <i className="fa-solid fa-user-check" style={{ color: GREEN, fontSize: 15 }} />
            </div>
            <div>
              <div style={{ fontSize: 13, fontWeight: 800, color: "#14532d", marginBottom: 2 }}>Rider Assigned</div>
              <div style={{ fontSize: 13, color: "#166534" }}>{order.rider_name}</div>
              {order.rider_phone && <div style={{ fontSize: 12, color: "#166534" }}>{order.rider_phone}</div>}
            </div>
          </div>
        )}

        {/* Action buttons */}
        {order.status === "pending" && (
          <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
            <button onClick={() => setShowPrepModal(true)} disabled={updating} style={{ width: "100%", background: GREEN, color: "#fff", border: "none", borderRadius: 14, padding: "15px", fontWeight: 800, fontSize: 15, cursor: "pointer", fontFamily: "inherit" }}>
              <i className="fa-solid fa-circle-check" style={{ marginRight: 8 }} />
              Accept Order
            </button>
            <button onClick={() => advance("cancelled")} disabled={updating} style={{ width: "100%", background: "#fef2f2", color: "#dc2626", border: "1.5px solid #fecaca", borderRadius: 14, padding: "14px", fontWeight: 700, fontSize: 14, cursor: "pointer", fontFamily: "inherit" }}>
              Decline Order
            </button>
          </div>
        )}

        {order.status === "accepted" && (
          <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
            <button onClick={() => advance("preparing")} disabled={updating} style={{ width: "100%", background: "#d97706", color: "#fff", border: "none", borderRadius: 14, padding: "15px", fontWeight: 800, fontSize: 15, cursor: "pointer", fontFamily: "inherit" }}>
              <i className="fa-solid fa-fire-burner" style={{ marginRight: 8 }} />
              Start Preparing
            </button>
            <button onClick={() => advance("cancelled")} disabled={updating} style={{ width: "100%", background: "#fef2f2", color: "#dc2626", border: "1.5px solid #fecaca", borderRadius: 14, padding: "14px", fontWeight: 700, fontSize: 14, cursor: "pointer", fontFamily: "inherit" }}>
              Cancel Order
            </button>
          </div>
        )}

        {order.status === "preparing" && (
          <button onClick={() => advance("ready")} disabled={updating} style={{ width: "100%", background: GREEN, color: "#fff", border: "none", borderRadius: 14, padding: "15px", fontWeight: 800, fontSize: 15, cursor: "pointer", fontFamily: "inherit", opacity: updating ? 0.7 : 1 }}>
            {updating
              ? <><i className="fa-solid fa-spinner fa-spin" style={{ marginRight: 8 }} />Notifying Riders...</>
              : <><i className="fa-solid fa-box" style={{ marginRight: 8 }} />Mark as Ready</>
            }
          </button>
        )}

        {/* No action needed for "ready" — auto-assignment is running */}

        {order.status === "assigned" && (
          <button onClick={() => advance("on_the_way")} disabled={updating} style={{ width: "100%", background: "#0891b2", color: "#fff", border: "none", borderRadius: 14, padding: "15px", fontWeight: 800, fontSize: 15, cursor: "pointer", fontFamily: "inherit" }}>
            <i className="fa-solid fa-motorcycle" style={{ marginRight: 8 }} />
            Rider Picked Up — On the Way
          </button>
        )}

        {order.status === "on_the_way" && (
          <button onClick={() => advance("delivered")} disabled={updating} style={{ width: "100%", background: GREEN, color: "#fff", border: "none", borderRadius: 14, padding: "15px", fontWeight: 800, fontSize: 15, cursor: "pointer", fontFamily: "inherit" }}>
            <i className="fa-solid fa-house-circle-check" style={{ marginRight: 8 }} />
            Mark as Delivered
          </button>
        )}
      </div>

      {/* Prep time modal */}
      {showPrepModal && (
        <div style={{ position: "fixed", inset: 0, background: "rgba(0,0,0,0.5)", display: "flex", alignItems: "flex-end", zIndex: 100 }}>
          <div style={{ background: "#fff", borderRadius: "20px 20px 0 0", padding: 24, width: "100%", boxSizing: "border-box" }}>
            <h3 style={{ margin: "0 0 6px", fontSize: 17, fontWeight: 900, color: "#0f172a" }}>Estimated Prep Time</h3>
            <p style={{ margin: "0 0 20px", fontSize: 13, color: "#64748b" }}>How long will this order take to prepare?</p>
            <div style={{ display: "grid", gridTemplateColumns: "repeat(3, 1fr)", gap: 10, marginBottom: 20 }}>
              {PREP_TIMES.map((t) => (
                <button
                  key={t}
                  onClick={() => setSelectedPrep(t)}
                  style={{ padding: "14px 0", borderRadius: 12, border: `2px solid ${selectedPrep === t ? GREEN : "#e2e8f0"}`, background: selectedPrep === t ? `${GREEN}10` : "#fff", color: selectedPrep === t ? GREEN : "#0f172a", fontWeight: 800, fontSize: 15, cursor: "pointer", fontFamily: "inherit" }}
                >
                  {t} min
                </button>
              ))}
            </div>
            <div style={{ display: "flex", gap: 10 }}>
              <button onClick={() => setShowPrepModal(false)} style={{ flex: 1, padding: 14, border: "1.5px solid #e2e8f0", borderRadius: 12, background: "#fff", fontSize: 14, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", color: "#64748b" }}>Cancel</button>
              <button onClick={handleAccept} style={{ flex: 2, padding: 14, border: "none", borderRadius: 12, background: GREEN, color: "#fff", fontSize: 14, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>
                Confirm ({selectedPrep} min)
              </button>
            </div>
          </div>
        </div>
      )}

      <style>{`
        @keyframes pulse {
          0%, 100% { opacity: 0.3; transform: scale(0.8); }
          50% { opacity: 1; transform: scale(1.2); }
        }
      `}</style>
    </div>
  );
}
