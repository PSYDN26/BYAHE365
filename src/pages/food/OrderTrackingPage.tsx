import { useState, useEffect, useRef } from "react";
import { useNavigate, useLocation } from "../../lib/router";
import { getOrderDetail, cancelOrder, Order, OrderStatus } from "../../lib/foodApi";
import { resolveCityName, resolveBarangayName } from "../../lib/addressApi";
import DeliveryMap from "../../components/DeliveryMap";

const TRACKING_STYLES = `
@keyframes orbitSweep {
  0%   { transform: rotate(0deg); }
  100% { transform: rotate(360deg); }
}
@keyframes iconPulse {
  0%, 100% { box-shadow: 0 0 0 0 rgba(247,148,29,0.5); transform: scale(1); }
  50%       { box-shadow: 0 0 0 8px rgba(247,148,29,0); transform: scale(1.08); }
}
.tracking-active-ring::before {
  content: "";
  position: absolute;
  inset: -3px;
  border-radius: 50%;
  border: 2px solid transparent;
  border-top-color: #F7941D;
  border-right-color: rgba(247,148,29,0.3);
  animation: orbitSweep 1.4s linear infinite;
}
.tracking-active-icon {
  animation: iconPulse 2s ease-in-out infinite;
}
`;

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const STATUS_STEPS: { status: OrderStatus | "placed"; label: string; icon: string }[] = [
  { status: "placed", label: "Order Placed", icon: "fa-receipt" },
  { status: "accepted", label: "Accepted by Restaurant", icon: "fa-circle-check" },
  { status: "preparing", label: "Preparing Your Order", icon: "fa-fire-burner" },
  { status: "ready", label: "Ready for Pickup", icon: "fa-box" },
  { status: "assigned", label: "Rider Assigned", icon: "fa-user-check" },
  { status: "on_the_way", label: "On the Way", icon: "fa-motorcycle" },
  { status: "delivered", label: "Delivered", icon: "fa-house-circle-check" },
];

const STATUS_ORDER: (OrderStatus | "placed")[] = ["placed", "accepted", "preparing", "ready", "assigned", "on_the_way", "delivered"];

function getStepIndex(status: OrderStatus): number {
  if (status === "cancelled") return -1;
  return STATUS_ORDER.indexOf(status);
}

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
  pending: "Waiting for restaurant",
  accepted: "Confirmed",
  preparing: "Preparing",
  ready: "Ready for pickup",
  assigned: "Rider assigned",
  on_the_way: "On the way",
  delivered: "Delivered",
  cancelled: "Cancelled",
};

export default function OrderTrackingPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const id = location.pathname.split("/")[3];
  const [order, setOrder] = useState<Order | null>(null);
  const [loading, setLoading] = useState(true);
  const [cancelling, setCancelling] = useState(false);
  const [addrDisplay, setAddrDisplay] = useState("");
  const pollingRef = useRef<ReturnType<typeof setInterval> | null>(null);

  useEffect(() => {
    load();
    pollingRef.current = setInterval(load, 8000);
    return () => { if (pollingRef.current) clearInterval(pollingRef.current); };
  }, [id]);

  async function load() {
    try {
      const res = await getOrderDetail(id);
      setOrder(res.order);
      const addr = res.order.delivery_address;
      const parts: string[] = [addr.street];
      if (addr.barangay_psgc) parts.push(await resolveBarangayName(addr.barangay_psgc));
      if (addr.city_psgc) parts.push(await resolveCityName(addr.city_psgc));
      setAddrDisplay(parts.filter(Boolean).join(", "));
      if (["delivered", "cancelled"].includes(res.order.status)) {
        if (pollingRef.current) clearInterval(pollingRef.current);
      }
    } catch {
      // silent — keep showing last state
    } finally {
      setLoading(false);
    }
  }

  async function handleCancel() {
    if (!window.confirm("Cancel this order?")) return;
    setCancelling(true);
    try {
      const res = await cancelOrder(id);
      setOrder(res.order);
    } catch (e: any) {
      alert(e.message);
    } finally {
      setCancelling(false);
    }
  }

  if (loading) return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", alignItems: "center", justifyContent: "center" }}>
      <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 28, color: GREEN }} />
    </div>
  );

  if (!order) return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", alignItems: "center", justifyContent: "center", flexDirection: "column", gap: 12 }}>
      <div style={{ fontSize: 15, color: "#64748b" }}>Order not found</div>
      <button onClick={() => navigate("/food/orders")} style={{ background: GREEN, color: "#fff", border: "none", borderRadius: 10, padding: "10px 20px", fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>My Orders</button>
    </div>
  );

  const currentIdx = order.status === "cancelled" ? -1 : getStepIndex(order.status as OrderStatus);
  const isCancelled = order.status === "cancelled";
  const isPending = order.status === "pending";
  const showMap = ["assigned", "on_the_way"].includes(order.status)
    && order.restaurant?.latitude != null
    && (order.delivery_address as any)?.latitude != null;

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 80 }}>
      <style>{TRACKING_STYLES}</style>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "16px 16px 14px", display: "flex", alignItems: "center", gap: 12 }}>
        <button onClick={() => navigate("/food/orders")} style={{ width: 36, height: 36, borderRadius: 10, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <i className="fa-solid fa-arrow-left" style={{ color: "#0f172a", fontSize: 14 }} />
        </button>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 16, fontWeight: 900, color: "#0f172a" }}>
            {order.restaurant?.name ?? "Order Tracking"}
          </div>
          <div style={{ fontSize: 12, color: "#64748b" }}>#{order.id.slice(0, 8).toUpperCase()}</div>
        </div>
        <div style={{ padding: "4px 12px", borderRadius: 20, background: `${STATUS_COLORS[order.status] || GREEN}15`, fontSize: 12, fontWeight: 800, color: STATUS_COLORS[order.status] || GREEN }}>
          {STATUS_LABELS[order.status]}
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {/* Est. prep time */}
        {order.est_prep_minutes && !isCancelled && order.status !== "delivered" && (
          <div style={{ background: "#fff7ed", borderRadius: 12, padding: "12px 16px", marginBottom: 12, display: "flex", alignItems: "center", gap: 10, border: "1px solid #fed7aa" }}>
            <i className="fa-solid fa-clock" style={{ color: ORANGE, fontSize: 16 }} />
            <div>
              <div style={{ fontSize: 12, fontWeight: 800, color: "#92400e" }}>Estimated Preparation Time</div>
              <div style={{ fontSize: 13, color: "#78350f" }}>{order.est_prep_minutes} minutes</div>
            </div>
          </div>
        )}

        {/* Rider info */}
        {order.rider_name && !isCancelled && (
          <div style={{ background: "#f0fdf4", borderRadius: 12, padding: "12px 16px", marginBottom: 12, display: "flex", alignItems: "center", gap: 10, border: "1px solid #bbf7d0" }}>
            <i className="fa-solid fa-motorcycle" style={{ color: GREEN, fontSize: 16 }} />
            <div>
              <div style={{ fontSize: 12, fontWeight: 800, color: "#14532d" }}>Your Rider</div>
              <div style={{ fontSize: 13, color: "#166534" }}>{order.rider_name}{order.rider_phone ? ` · ${order.rider_phone}` : ""}</div>
            </div>
          </div>
        )}

        {/* Cancelled banner */}
        {isCancelled && (
          <div style={{ background: "#fef2f2", borderRadius: 12, padding: "12px 16px", marginBottom: 12, border: "1px solid #fecaca", color: "#dc2626", fontSize: 13, fontWeight: 700 }}>
            <i className="fa-solid fa-ban" style={{ marginRight: 8 }} />
            This order has been cancelled.
          </div>
        )}

        {/* Status timeline */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 16 }}>Order Status</div>
          {isCancelled ? (
            <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
              <div style={{ width: 32, height: 32, borderRadius: "50%", background: "#fef2f2", display: "flex", alignItems: "center", justifyContent: "center" }}>
                <i className="fa-solid fa-ban" style={{ color: "#dc2626", fontSize: 14 }} />
              </div>
              <div style={{ fontSize: 14, fontWeight: 700, color: "#dc2626" }}>Order Cancelled</div>
            </div>
          ) : (
            STATUS_STEPS.map((step, idx) => {
              const isPlaced = step.status === "placed";
              const done = isPlaced || idx <= currentIdx;
              const active = idx === currentIdx + 1 || (currentIdx === -1 && idx === 0);
              // The "current" step is the latest completed one (the order is actively in this state)
              const isCurrent = !isPlaced && idx === currentIdx && order.status !== "delivered"
                || (isPending && idx === 0);
              return (
                <div key={step.status} style={{ display: "flex", gap: 12, marginBottom: idx < STATUS_STEPS.length - 1 ? 0 : 0 }}>
                  <div style={{ display: "flex", flexDirection: "column", alignItems: "center" }}>
                    <div
                      className={isCurrent ? "tracking-active-ring tracking-active-icon" : ""}
                      style={{
                        position: "relative",
                        width: 32, height: 32, borderRadius: "50%",
                        background: done ? GREEN : active ? `${GREEN}20` : "#f1f5f9",
                        display: "flex", alignItems: "center", justifyContent: "center",
                        flexShrink: 0, transition: "all 0.3s",
                      }}
                    >
                      <i className={`fa-solid ${step.icon}`} style={{ color: done ? "#fff" : active ? GREEN : "#94a3b8", fontSize: 12, position: "relative", zIndex: 1 }} />
                    </div>
                    {idx < STATUS_STEPS.length - 1 && (
                      <div style={{ width: 2, flex: 1, minHeight: 24, background: done ? GREEN : "#f1f5f9", margin: "4px 0" }} />
                    )}
                  </div>
                  <div style={{ flex: 1, paddingBottom: idx < STATUS_STEPS.length - 1 ? 16 : 0 }}>
                    <div style={{ fontSize: 13, fontWeight: done ? 800 : 600, color: done ? "#0f172a" : "#94a3b8", paddingTop: 6 }}>{step.label}</div>
                  </div>
                </div>
              );
            })
          )}
        </div>

        {/* Delivery map */}
        {showMap && (
          <div style={{ background: "#fff", borderRadius: 16, overflow: "hidden", marginBottom: 12, border: "1px solid #f1f5f9" }}>
            <DeliveryMap
              height={200}
              markers={[
                {
                  lat: order.restaurant!.latitude!,
                  lng: order.restaurant!.longitude!,
                  label: order.restaurant!.name ?? "Restaurant",
                  color: "green",
                },
                {
                  lat: (order.delivery_address as any).latitude,
                  lng: (order.delivery_address as any).longitude,
                  label: "Your Location",
                  color: "orange",
                },
              ]}
              riderLat={order.rider_lat ?? null}
              riderLng={order.rider_lng ?? null}
            />
            <div style={{ padding: "8px 16px", fontSize: 11, color: "#94a3b8", display: "flex", alignItems: "center", gap: 5 }}>
              <i className="fa-solid fa-map" style={{ fontSize: 10 }} />
              Map powered by OpenStreetMap
            </div>
          </div>
        )}

        {/* Order items */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 12 }}>Order Items</div>
          {order.items.map((item, i) => (
            <div key={i} style={{ display: "flex", justifyContent: "space-between", marginBottom: 8, fontSize: 13 }}>
              <span style={{ color: "#0f172a" }}>{item.item_name} × {item.quantity}</span>
              <span style={{ fontWeight: 700, color: GREEN }}>₱{(Number(item.unit_price) * item.quantity).toLocaleString()}</span>
            </div>
          ))}
          <div style={{ borderTop: "1px solid #f1f5f9", paddingTop: 10, marginTop: 4, display: "flex", justifyContent: "space-between", fontSize: 14, fontWeight: 900 }}>
            <span style={{ color: "#0f172a" }}>Total</span>
            <span style={{ color: GREEN }}>₱{Number(order.total).toLocaleString()}</span>
          </div>
        </div>

        {/* Delivery address */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 8 }}>
            <i className="fa-solid fa-location-dot" style={{ marginRight: 8, color: GREEN }} />
            Delivery Address
          </div>
          <div style={{ fontSize: 13, color: "#64748b", lineHeight: 1.5 }}>
            {addrDisplay || order.delivery_address.street}
            {order.delivery_address.notes && <><br />{order.delivery_address.notes}</>}
          </div>
        </div>

        {isPending && (
          <button
            onClick={handleCancel}
            disabled={cancelling}
            style={{ width: "100%", background: "#fef2f2", color: "#dc2626", border: "1.5px solid #fecaca", borderRadius: 14, padding: "14px", fontWeight: 700, fontSize: 14, cursor: "pointer", fontFamily: "inherit" }}
          >
            {cancelling ? "Cancelling..." : "Cancel Order"}
          </button>
        )}
      </div>
    </div>
  );
}
