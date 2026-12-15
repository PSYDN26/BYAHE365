import { useState, useEffect, useRef, useCallback } from "react";
import { getRiderActiveOrder, updateRiderLocation, updateRiderOrderStatus, RiderDelivery } from "../../lib/riderApi";
import DeliveryMap from "../../components/DeliveryMap";

const ORANGE = "#F7941D";
const GREEN = "#0F5C4D";

export default function RiderDeliveryPage() {
  const [delivery, setDelivery] = useState<RiderDelivery | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [updating, setUpdating] = useState(false);
  const [done, setDone] = useState(false);
  const [refreshing, setRefreshing] = useState(false);
  const [riderPos, setRiderPos] = useState<{ lat: number; lng: number } | null>(null);
  const watchRef = useRef<number | null>(null);

  const fetchActiveDelivery = useCallback(async (showRefreshing = false) => {
    if (showRefreshing) setRefreshing(true);
    try {
      const res = await getRiderActiveOrder();
      setDelivery(res.active_order);
      setError(null);
    } catch (e: any) {
      setError(e.message);
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, []);

  useEffect(() => {
    fetchActiveDelivery();

    // GPS pings update rider location independently — don't block the delivery view on them
    watchRef.current = navigator.geolocation.watchPosition(
      (pos) => {
        setRiderPos({ lat: pos.coords.latitude, lng: pos.coords.longitude });
        updateRiderLocation(pos.coords.latitude, pos.coords.longitude).catch(() => {});
      },
      () => {},
      { enableHighAccuracy: true, maximumAge: 15000, timeout: 10000 }
    );

    return () => {
      if (watchRef.current !== null) navigator.geolocation.clearWatch(watchRef.current);
    };
  }, [fetchActiveDelivery]);

  async function handleStatusUpdate() {
    if (!delivery || updating) return;
    const next = delivery.status === "assigned" ? "on_the_way" : "delivered";
    setUpdating(true);
    try {
      await updateRiderOrderStatus(delivery.order_id, next as "on_the_way" | "delivered");
      if (next === "delivered") {
        setDone(true);
        setDelivery(null);
      } else {
        setDelivery({ ...delivery, status: next });
      }
    } catch (e: any) {
      alert(e.message || "Failed to update status");
    } finally {
      setUpdating(false);
    }
  }

  if (loading) {
    return (
      <div style={{ padding: 24, display: "flex", flexDirection: "column", gap: 12, fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        {[1, 2, 3].map((i) => (
          <div key={i} style={{ height: 90, borderRadius: 16, background: "#f1f5f9" }} />
        ))}
      </div>
    );
  }

  if (done) {
    return (
      <div style={{ padding: "60px 24px", textAlign: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <div style={{ width: 72, height: 72, borderRadius: "50%", background: "#f0fdf4", display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 20px" }}>
          <i className="fa-solid fa-circle-check" style={{ fontSize: 36, color: "#16a34a" }} />
        </div>
        <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a", marginBottom: 8 }}>Delivery Complete!</div>
        <div style={{ fontSize: 14, color: "#64748b" }}>Great job! The order has been delivered.</div>
      </div>
    );
  }

  if (!delivery) {
    return (
      <div style={{ padding: "60px 24px", textAlign: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <div style={{
          width: 64, height: 64, borderRadius: "50%",
          background: `${GREEN}12`,
          display: "flex", alignItems: "center", justifyContent: "center",
          margin: "0 auto 16px",
        }}>
          <i className="fa-solid fa-truck-fast" style={{ fontSize: 28, color: GREEN }} />
        </div>
        <div style={{ fontSize: 16, fontWeight: 800, color: "#0f172a", marginBottom: 8 }}>No Active Delivery</div>
        <div style={{ fontSize: 13, color: "#94a3b8", lineHeight: 1.6, marginBottom: 20 }}>
          You don't have an active delivery right now. Check the order pool to grab one.
        </div>
        {error && (
          <div style={{ marginBottom: 16, fontSize: 11, color: "#dc2626", background: "#fef2f2", padding: "8px 14px", borderRadius: 8 }}>
            {error}
          </div>
        )}
        <button
          onClick={() => fetchActiveDelivery(true)}
          disabled={refreshing}
          style={{
            padding: "11px 24px",
            borderRadius: 12,
            border: "none",
            background: refreshing ? "#f1f5f9" : `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`,
            color: refreshing ? "#94a3b8" : "#fff",
            fontSize: 13,
            fontWeight: 700,
            cursor: refreshing ? "not-allowed" : "pointer",
            display: "inline-flex",
            alignItems: "center",
            gap: 7,
          }}
        >
          <i className={`fa-solid fa-rotate${refreshing ? " fa-spin" : ""}`} style={{ fontSize: 12 }} />
          {refreshing ? "Checking..." : "Check Again"}
        </button>
      </div>
    );
  }

  const isAssigned = delivery.status === "assigned";
  const isOnTheWay = delivery.status === "on_the_way";

  return (
    <div style={{ fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Status banner */}
      <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`, padding: "20px 16px 22px" }}>
        <div style={{ fontSize: 11, fontWeight: 600, color: "rgba(255,255,255,0.55)", textTransform: "uppercase", letterSpacing: 0.5, marginBottom: 4 }}>
          Active Delivery
        </div>
        <div style={{ fontSize: 18, fontWeight: 900, color: "#fff", marginBottom: 12 }}>
          {isAssigned ? "Head to Restaurant" : "En Route to Customer"}
        </div>
        {/* Progress dots */}
        <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
          {["Pickup", "Dropoff", "Done"].map((label, i) => {
            const active = (isAssigned && i === 0) || (isOnTheWay && i === 1);
            const completed = isOnTheWay && i === 0;
            return (
              <div key={label} style={{ display: "flex", alignItems: "center", gap: 6 }}>
                <div style={{
                  width: active ? 10 : 8,
                  height: active ? 10 : 8,
                  borderRadius: "50%",
                  background: active ? ORANGE : completed ? "#16a34a" : "rgba(255,255,255,0.3)",
                  transition: "all 0.3s",
                }} />
                {i < 2 && <div style={{ width: 24, height: 2, background: "rgba(255,255,255,0.2)", borderRadius: 1 }} />}
              </div>
            );
          })}
        </div>
      </div>

      {/* Map */}
      {delivery.restaurant_lat != null && delivery.delivery_lat != null && (
        <DeliveryMap
          height={200}
          markers={[
            { lat: delivery.restaurant_lat, lng: delivery.restaurant_lng!, label: delivery.restaurant_name, color: "green" },
            { lat: delivery.delivery_lat, lng: delivery.delivery_lng!, label: delivery.customer_name, color: "orange" },
          ]}
          riderLat={riderPos?.lat ?? null}
          riderLng={riderPos?.lng ?? null}
        />
      )}

      <div style={{ padding: "16px 16px 20px", display: "flex", flexDirection: "column", gap: 14 }}>
        {/* Pickup */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "14px 16px", border: "1px solid #f1f5f9", boxShadow: "0 1px 4px rgba(15,23,42,0.05)" }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8, marginBottom: 10 }}>
            <div style={{ width: 28, height: 28, borderRadius: 8, background: `${GREEN}15`, display: "flex", alignItems: "center", justifyContent: "center" }}>
              <i className="fa-solid fa-store" style={{ fontSize: 12, color: GREEN }} />
            </div>
            <div style={{ fontSize: 12, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.5 }}>Pickup</div>
          </div>
          <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>{delivery.restaurant_name}</div>
          <div style={{ fontSize: 12, color: "#64748b", marginTop: 2 }}>{delivery.restaurant_address}</div>
        </div>

        {/* Dropoff */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "14px 16px", border: "1px solid #f1f5f9", boxShadow: "0 1px 4px rgba(15,23,42,0.05)" }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8, marginBottom: 10 }}>
            <div style={{ width: 28, height: 28, borderRadius: 8, background: `${ORANGE}15`, display: "flex", alignItems: "center", justifyContent: "center" }}>
              <i className="fa-solid fa-location-dot" style={{ fontSize: 12, color: ORANGE }} />
            </div>
            <div style={{ fontSize: 12, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.5 }}>Dropoff</div>
          </div>
          <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>{delivery.customer_name}</div>
          <div style={{ fontSize: 12, color: "#64748b", marginTop: 2 }}>{delivery.delivery_address}</div>
          {delivery.customer_phone && (
            <a
              href={`tel:${delivery.customer_phone}`}
              style={{ display: "inline-flex", alignItems: "center", gap: 5, marginTop: 8, fontSize: 12, fontWeight: 700, color: GREEN, textDecoration: "none" }}
            >
              <i className="fa-solid fa-phone" style={{ fontSize: 10 }} />
              {delivery.customer_phone}
            </a>
          )}
        </div>

        {/* Order summary */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "14px 16px", border: "1px solid #f1f5f9", boxShadow: "0 1px 4px rgba(15,23,42,0.05)" }}>
          <div style={{ fontSize: 12, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.5, marginBottom: 8 }}>Order</div>
          <div style={{ fontSize: 13, color: "#475569", lineHeight: 1.5 }}>{delivery.items_summary}</div>
          <div style={{ display: "flex", gap: 12, marginTop: 10, flexWrap: "wrap", alignItems: "center" }}>
            {delivery.distance_km != null && (
              <div style={{ fontSize: 12, fontWeight: 600, color: "#3b82f6" }}>
                <i className="fa-solid fa-route" style={{ marginRight: 4 }} />
                {delivery.distance_km.toFixed(1)} km
              </div>
            )}
            {delivery.eta_minutes != null && (
              <div style={{ fontSize: 12, fontWeight: 600, color: "#f59e0b" }}>
                <i className="fa-solid fa-clock" style={{ marginRight: 4 }} />
                ~{delivery.eta_minutes}m
              </div>
            )}
            <div style={{ fontSize: 13, fontWeight: 800, color: ORANGE, marginLeft: "auto" }}>
              ₱{delivery.earning.toFixed(2)}
            </div>
          </div>
        </div>

        {/* Action button — one button, context-sensitive */}
        {isAssigned && (
          <button
            onClick={handleStatusUpdate}
            disabled={updating}
            style={{
              width: "100%", padding: "16px", borderRadius: 16, border: "none",
              background: updating ? "#f1f5f9" : `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`,
              color: updating ? "#94a3b8" : "#fff",
              cursor: updating ? "not-allowed" : "pointer",
              fontSize: 15, fontWeight: 800,
              boxShadow: updating ? "none" : `0 6px 18px ${GREEN}50`,
              display: "flex", alignItems: "center", justifyContent: "center", gap: 8,
              transition: "all 0.2s",
            }}
          >
            {updating
              ? <><i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 14 }} /> Updating...</>
              : <><i className="fa-solid fa-bag-shopping" style={{ fontSize: 14 }} /> Picked Up — On My Way</>
            }
          </button>
        )}
        {isOnTheWay && (
          <button
            onClick={handleStatusUpdate}
            disabled={updating}
            style={{
              width: "100%", padding: "16px", borderRadius: 16, border: "none",
              background: updating ? "#f1f5f9" : `linear-gradient(135deg, ${ORANGE} 0%, #ea580c 100%)`,
              color: updating ? "#94a3b8" : "#fff",
              cursor: updating ? "not-allowed" : "pointer",
              fontSize: 15, fontWeight: 800,
              boxShadow: updating ? "none" : `0 6px 18px ${ORANGE}50`,
              display: "flex", alignItems: "center", justifyContent: "center", gap: 8,
              transition: "all 0.2s",
            }}
          >
            {updating
              ? <><i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 14 }} /> Updating...</>
              : <><i className="fa-solid fa-circle-check" style={{ fontSize: 14 }} /> Mark Delivered</>
            }
          </button>
        )}
      </div>
    </div>
  );
}
