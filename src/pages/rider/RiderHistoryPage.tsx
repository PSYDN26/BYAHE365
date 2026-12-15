import { useState, useEffect } from "react";
import { getRiderHistory, RiderDelivery } from "../../lib/riderApi";

const ORANGE = "#F7941D";
const GREEN = "#0F5C4D";

function formatDate(iso: string) {
  return new Date(iso).toLocaleDateString("en-PH", { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" });
}

export default function RiderHistoryPage() {
  const [deliveries, setDeliveries] = useState<RiderDelivery[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    getRiderHistory()
      .then((r) => setDeliveries(r.deliveries))
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  const totalEarnings = deliveries.reduce((sum, d) => sum + d.earning, 0);
  const totalDeliveries = deliveries.length;

  return (
    <div style={{ fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`, padding: "20px 16px 22px" }}>
        <div style={{ fontSize: 18, fontWeight: 900, color: "#fff", marginBottom: 14 }}>Delivery History</div>
        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
          {[
            { label: "Total Deliveries", value: totalDeliveries, icon: "fa-truck-fast" },
            { label: "Total Earned", value: `₱${totalEarnings.toFixed(2)}`, icon: "fa-peso-sign" },
          ].map(({ label, value, icon }) => (
            <div key={label} style={{ background: "rgba(255,255,255,0.12)", borderRadius: 14, padding: "12px 14px" }}>
              <i className={`fa-solid ${icon}`} style={{ fontSize: 14, color: "rgba(255,255,255,0.6)", marginBottom: 6 }} />
              <div style={{ fontSize: 18, fontWeight: 900, color: "#fff" }}>{value}</div>
              <div style={{ fontSize: 11, color: "rgba(255,255,255,0.55)", marginTop: 2 }}>{label}</div>
            </div>
          ))}
        </div>
      </div>

      <div style={{ padding: "16px 16px 20px" }}>
        {loading && (
          <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
            {[1, 2, 3, 4].map((i) => (
              <div key={i} style={{ height: 88, borderRadius: 14, background: "#f1f5f9" }} />
            ))}
          </div>
        )}

        {error && !loading && (
          <div style={{ padding: "40px 16px", textAlign: "center" }}>
            <i className="fa-solid fa-triangle-exclamation" style={{ fontSize: 32, color: "#fca5a5", marginBottom: 12 }} />
            <div style={{ fontSize: 13, fontWeight: 700, color: "#64748b", marginBottom: 4 }}>Could not load history</div>
            <div style={{ fontSize: 11, color: "#94a3b8" }}>{error}</div>
          </div>
        )}

        {!loading && !error && deliveries.length === 0 && (
          <div style={{ padding: "48px 24px", textAlign: "center" }}>
            <div style={{ width: 60, height: 60, borderRadius: "50%", background: `${ORANGE}12`, display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 16px" }}>
              <i className="fa-solid fa-clock-rotate-left" style={{ fontSize: 24, color: ORANGE }} />
            </div>
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No deliveries yet</div>
            <div style={{ fontSize: 13, color: "#94a3b8" }}>Your completed deliveries will appear here.</div>
          </div>
        )}

        {deliveries.map((d) => (
          <div
            key={d.order_id}
            style={{
              background: "#fff",
              borderRadius: 16,
              padding: "14px 16px",
              border: "1px solid #f1f5f9",
              boxShadow: "0 1px 4px rgba(15,23,42,0.04)",
              marginBottom: 10,
            }}
          >
            <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 10 }}>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {d.restaurant_name}
                </div>
                <div style={{ fontSize: 12, color: "#64748b", marginTop: 2, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {d.delivery_address}
                </div>
                <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 4, display: "flex", alignItems: "center", gap: 10 }}>
                  <span>
                    <i className="fa-solid fa-clock" style={{ marginRight: 3, fontSize: 9 }} />
                    {formatDate(d.assigned_at)}
                  </span>
                  {d.distance_km && (
                    <span>
                      <i className="fa-solid fa-route" style={{ marginRight: 3, fontSize: 9 }} />
                      {d.distance_km.toFixed(1)} km
                    </span>
                  )}
                </div>
              </div>
              <div style={{ textAlign: "right", flexShrink: 0 }}>
                <div style={{ fontSize: 16, fontWeight: 900, color: ORANGE }}>₱{d.earning.toFixed(2)}</div>
                <div
                  style={{
                    marginTop: 4,
                    fontSize: 10,
                    fontWeight: 700,
                    color: d.status === "delivered" ? "#16a34a" : "#64748b",
                    background: d.status === "delivered" ? "#f0fdf4" : "#f8fafc",
                    padding: "2px 8px",
                    borderRadius: 20,
                    textTransform: "uppercase",
                    letterSpacing: 0.3,
                  }}
                >
                  {d.status}
                </div>
              </div>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
