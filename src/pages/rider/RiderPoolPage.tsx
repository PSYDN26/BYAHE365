import { useState, useEffect, useCallback } from "react";
import { useNavigate } from "../../lib/router";
import { getOpenPool, grabOrder, getRiderProfile, PoolOrder } from "../../lib/riderApi";

const ORANGE = "#F7941D";
const GREEN = "#0F5C4D";

function timeAgo(iso: string) {
  const secs = Math.floor((Date.now() - new Date(iso).getTime()) / 1000);
  if (secs < 60) return `${secs}s ago`;
  const mins = Math.floor(secs / 60);
  if (mins < 60) return `${mins}m ago`;
  return `${Math.floor(mins / 60)}h ago`;
}

export default function RiderPoolPage() {
  const navigate = useNavigate();
  const [orders, setOrders] = useState<PoolOrder[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [grabbing, setGrabbing] = useState<string | null>(null);
  const [isOffline, setIsOffline] = useState(false);
  const [statusChecked, setStatusChecked] = useState(false);

  useEffect(() => {
    getRiderProfile()
      .then((r) => {
        if (r.rider.status === "offline") setIsOffline(true);
      })
      .catch(() => {})
      .finally(() => setStatusChecked(true));
  }, []);

  const load = useCallback(async () => {
    try {
      const res = await getOpenPool();
      setOrders(res.orders);
      setError(null);
    } catch (e: any) {
      setError(e.message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    if (!statusChecked || isOffline) return;
    load();
    const interval = setInterval(load, 5000);
    return () => clearInterval(interval);
  }, [load, statusChecked, isOffline]);

  async function handleGrab(orderId: string) {
    if (grabbing) return;
    setGrabbing(orderId);
    try {
      await grabOrder(orderId);
      navigate("/rider/delivery");
    } catch (e: any) {
      const raw = e?.message;
      const msg =
        typeof raw === "string" && raw
          ? raw
          : typeof e === "string" && e
          ? e
          : "Could not grab order. Please try again.";
      alert(msg);
      setGrabbing(null);
    }
  }

  if (!statusChecked) {
    return (
      <div style={{ fontFamily: "'Plus Jakarta Sans', sans-serif", minHeight: "100%" }}>
        <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`, padding: "20px 16px 18px" }}>
          <div style={{ fontSize: 18, fontWeight: 900, color: "#fff" }}>Available Offers</div>
          <div style={{ fontSize: 12, color: "rgba(255,255,255,0.6)", marginTop: 2 }}>Checking status...</div>
        </div>
        <div style={{ padding: "16px", display: "flex", flexDirection: "column", gap: 12 }}>
          {[1, 2, 3].map((i) => (
            <div key={i} style={{ height: 130, borderRadius: 16, background: "#f1f5f9" }} />
          ))}
        </div>
      </div>
    );
  }

  if (isOffline) {
    return (
      <div style={{ fontFamily: "'Plus Jakarta Sans', sans-serif", minHeight: "100%" }}>
        <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`, padding: "20px 16px 18px" }}>
          <div style={{ fontSize: 18, fontWeight: 900, color: "#fff" }}>Available Offers</div>
          <div style={{ fontSize: 12, color: "rgba(255,255,255,0.6)", marginTop: 2 }}>You are offline</div>
        </div>
        <div style={{ padding: "40px 24px", textAlign: "center" }}>
          <div style={{ width: 72, height: 72, borderRadius: "50%", background: "#f1f5f9", display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 20px" }}>
            <i className="fa-solid fa-toggle-off" style={{ fontSize: 30, color: "#94a3b8" }} />
          </div>
          <div style={{ fontSize: 16, fontWeight: 900, color: "#0f172a", marginBottom: 8 }}>You are offline</div>
          <div style={{ fontSize: 13, color: "#64748b", lineHeight: 1.6, marginBottom: 28 }}>
            Go online to see available delivery offers in your city.
          </div>
          <button
            onClick={() => navigate("/rider")}
            style={{
              padding: "13px 32px",
              borderRadius: 14,
              border: "none",
              background: `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`,
              color: "#fff",
              fontSize: 14,
              fontWeight: 800,
              cursor: "pointer",
              boxShadow: `0 4px 14px ${GREEN}40`,
            }}
          >
            Go to Home to Go Online
          </button>
        </div>
      </div>
    );
  }

  return (
    <div style={{ fontFamily: "'Plus Jakarta Sans', sans-serif", minHeight: "100%" }}>
      {/* Header */}
      <div
        style={{
          background: `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`,
          padding: "20px 16px 18px",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
          <div>
            <div style={{ fontSize: 18, fontWeight: 900, color: "#fff" }}>Available Offers</div>
            <div style={{ fontSize: 12, color: "rgba(255,255,255,0.6)", marginTop: 2 }}>
              {loading ? "Refreshing..." : `${orders.length} order${orders.length !== 1 ? "s" : ""} available`}
            </div>
          </div>
          <button
            onClick={() => { setLoading(true); load(); }}
            style={{ width: 36, height: 36, borderRadius: "50%", background: "rgba(255,255,255,0.15)", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
          >
            <i className={`fa-solid fa-rotate${loading ? " fa-spin" : ""}`} style={{ fontSize: 14, color: "#fff" }} />
          </button>
        </div>
      </div>

      <div style={{ padding: "16px 16px 8px" }}>
        {/* Auto-refresh indicator */}
        <div style={{ fontSize: 11, color: "#94a3b8", marginBottom: 12, display: "flex", alignItems: "center", gap: 5 }}>
          <div style={{ width: 6, height: 6, borderRadius: "50%", background: "#16a34a" }} />
          Auto-refreshes every 5 seconds
        </div>

        {error && (
          <div style={{ padding: 32, textAlign: "center" }}>
            <i className="fa-solid fa-triangle-exclamation" style={{ fontSize: 32, color: "#fca5a5", marginBottom: 12 }} />
            <div style={{ fontSize: 13, fontWeight: 700, color: "#64748b", marginBottom: 6 }}>Unable to load offers</div>
            <div style={{ fontSize: 11, color: "#94a3b8" }}>{error}</div>
          </div>
        )}

        {!error && !loading && orders.length === 0 && (
          <div style={{ padding: "40px 16px", textAlign: "center" }}>
            <div
              style={{
                width: 64,
                height: 64,
                borderRadius: "50%",
                background: `${ORANGE}12`,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                margin: "0 auto 16px",
              }}
            >
              <i className="fa-solid fa-box-open" style={{ fontSize: 26, color: ORANGE }} />
            </div>
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No offers right now</div>
            <div style={{ fontSize: 13, color: "#94a3b8" }}>
              New orders will appear here automatically when they become available.
            </div>
          </div>
        )}

        {!error && loading && orders.length === 0 && (
          <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
            {[1, 2, 3].map((i) => (
              <div key={i} style={{ height: 130, borderRadius: 16, background: "#f1f5f9" }} />
            ))}
          </div>
        )}

        <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
          {orders.map((order) => (
            <div
              key={order.id}
              style={{
                background: "#fff",
                borderRadius: 18,
                border: "1px solid #f1f5f9",
                overflow: "hidden",
                boxShadow: "0 2px 8px rgba(15,23,42,0.06)",
              }}
            >
              {/* Top stripe */}
              <div style={{ height: 3, background: `linear-gradient(90deg, ${ORANGE} 0%, #f97316 100%)` }} />

              <div style={{ padding: "14px 16px" }}>
                {/* Restaurant → Delivery */}
                <div style={{ display: "flex", alignItems: "flex-start", gap: 10, marginBottom: 12 }}>
                  <div
                    style={{
                      width: 36,
                      height: 36,
                      borderRadius: 10,
                      background: `${GREEN}12`,
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "center",
                      flexShrink: 0,
                      marginTop: 1,
                    }}
                  >
                    <i className="fa-solid fa-store" style={{ fontSize: 14, color: GREEN }} />
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {order.restaurant_name}
                    </div>
                    <div style={{ fontSize: 11, color: "#64748b", marginTop: 1, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {order.restaurant_address}
                    </div>
                    <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 4, display: "flex", alignItems: "center", gap: 4 }}>
                      <i className="fa-solid fa-arrow-down" style={{ fontSize: 9 }} />
                      {order.delivery_address_short}
                    </div>
                  </div>
                </div>

                {/* Stats row */}
                <div style={{ display: "flex", gap: 8, marginBottom: 14, flexWrap: "wrap" }}>
                  {[
                    { icon: "fa-route", label: order.distance_km ? `${order.distance_km.toFixed(1)} km` : "—", color: "#3b82f6" },
                    { icon: "fa-box", label: `${order.items_count} item${order.items_count !== 1 ? "s" : ""}`, color: "#64748b" },
                    { icon: "fa-clock", label: timeAgo(order.pool_since), color: "#f59e0b" },
                  ].map(({ icon, label, color }) => (
                    <div
                      key={icon}
                      style={{
                        display: "flex",
                        alignItems: "center",
                        gap: 5,
                        background: "#f8fafc",
                        borderRadius: 8,
                        padding: "4px 10px",
                        fontSize: 11,
                        fontWeight: 600,
                        color: "#475569",
                      }}
                    >
                      <i className={`fa-solid ${icon}`} style={{ fontSize: 10, color }} />
                      {label}
                    </div>
                  ))}
                </div>

                {/* Earnings + Grab */}
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
                  <div>
                    <div style={{ fontSize: 11, color: "#94a3b8", fontWeight: 500 }}>Your earning</div>
                    <div style={{ fontSize: 20, fontWeight: 900, color: ORANGE }}>
                      ₱{order.earning.toFixed(2)}
                    </div>
                  </div>
                  <button
                    onClick={() => handleGrab(order.id)}
                    disabled={grabbing === order.id}
                    style={{
                      padding: "11px 22px",
                      borderRadius: 12,
                      background: grabbing === order.id
                        ? "#f1f5f9"
                        : `linear-gradient(135deg, ${ORANGE} 0%, #ea580c 100%)`,
                      color: grabbing === order.id ? "#94a3b8" : "#fff",
                      border: "none",
                      cursor: grabbing === order.id ? "not-allowed" : "pointer",
                      fontSize: 13,
                      fontWeight: 800,
                      boxShadow: grabbing === order.id ? "none" : `0 4px 14px ${ORANGE}55`,
                      transition: "all 0.2s",
                    }}
                  >
                    {grabbing === order.id ? (
                      <span style={{ display: "flex", alignItems: "center", gap: 6 }}>
                        <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 12 }} />
                        Grabbing...
                      </span>
                    ) : "Grab Order"}
                  </button>
                </div>
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
