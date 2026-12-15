import { useState, useEffect } from "react";
import { adminGetRiders, adminAssignRider, Rider, RiderStatus } from "../lib/riderApi";

const ORANGE = "#F7941D";
const GREEN = "#0F5C4D";

const STATUS_COLOR: Record<RiderStatus, string> = {
  online: "#16a34a",
  offline: "#94a3b8",
  busy: ORANGE,
};

function timeAgo(iso: string | null) {
  if (!iso) return "Never";
  const secs = Math.floor((Date.now() - new Date(iso).getTime()) / 1000);
  if (secs < 60) return `${secs}s ago`;
  const mins = Math.floor(secs / 60);
  if (mins < 60) return `${mins}m ago`;
  const hrs = Math.floor(mins / 60);
  if (hrs < 24) return `${hrs}h ago`;
  return `${Math.floor(hrs / 24)}d ago`;
}

function RatingStars({ rating }: { rating: number }) {
  return (
    <span style={{ fontSize: 11, color: "#f59e0b", fontWeight: 600 }}>
      {"★".repeat(Math.round(rating))}{"☆".repeat(5 - Math.round(rating))} {rating.toFixed(1)}
    </span>
  );
}

export default function AdminRidersPage() {
  const [riders, setRiders] = useState<Rider[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [statusFilter, setStatusFilter] = useState<"all" | RiderStatus>("all");
  const [selected, setSelected] = useState<Rider | null>(null);
  const [assigning, setAssigning] = useState(false);
  const [assignOrderId, setAssignOrderId] = useState("");
  const [assignNote, setAssignNote] = useState("");

  useEffect(() => {
    adminGetRiders({ limit: 100 })
      .then((r) => setRiders(r.riders))
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  async function handleAssign() {
    if (!selected || !assignOrderId.trim() || assigning) return;
    setAssigning(true);
    try {
      await adminAssignRider(assignOrderId.trim(), selected.byahe_id, assignNote || undefined);
      alert(`${selected.display_name} assigned to order ${assignOrderId}`);
      setSelected(null);
      setAssignOrderId("");
      setAssignNote("");
    } catch (e: any) {
      alert(e.message || "Assignment failed");
    } finally {
      setAssigning(false);
    }
  }

  const filtered = statusFilter === "all" ? riders : riders.filter((r) => r.status === statusFilter);
  const onlineCount = riders.filter((r) => r.status === "online").length;
  const busyCount = riders.filter((r) => r.status === "busy").length;
  const offlineCount = riders.filter((r) => r.status === "offline").length;

  return (
    <div style={{ padding: 28, fontFamily: "'Plus Jakarta Sans', sans-serif", maxWidth: 1100 }}>
      {/* Header */}
      <div style={{ marginBottom: 24 }}>
        <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a" }}>Rider Management</div>
        <div style={{ fontSize: 13, color: "#64748b", marginTop: 3 }}>
          {loading ? "Loading..." : `${riders.length} riders registered`}
        </div>
      </div>

      {/* Stats */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(4, 1fr)", gap: 12, marginBottom: 24 }}>
        {[
          { label: "Total Riders", value: riders.length, color: "#3b82f6", icon: "fa-users" },
          { label: "Online", value: onlineCount, color: "#16a34a", icon: "fa-circle-dot" },
          { label: "Busy", value: busyCount, color: ORANGE, icon: "fa-truck-fast" },
          { label: "Offline", value: offlineCount, color: "#94a3b8", icon: "fa-moon" },
        ].map(({ label, value, color, icon }) => (
          <div key={label} style={{ background: "#fff", borderRadius: 12, padding: "14px 16px", border: "1px solid #e2e8f0", boxShadow: "0 1px 3px rgba(15,23,42,0.04)" }}>
            <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
              <div style={{ width: 32, height: 32, borderRadius: 9, background: `${color}12`, display: "flex", alignItems: "center", justifyContent: "center" }}>
                <i className={`fa-solid ${icon}`} style={{ fontSize: 13, color }} />
              </div>
              <div>
                <div style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", lineHeight: 1 }}>{value}</div>
                <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2 }}>{label}</div>
              </div>
            </div>
          </div>
        ))}
      </div>

      {/* Filters */}
      <div style={{ display: "flex", gap: 8, marginBottom: 20 }}>
        {[
          { key: "all", label: "All" },
          { key: "online", label: "Online" },
          { key: "busy", label: "Busy" },
          { key: "offline", label: "Offline" },
        ].map(({ key, label }) => (
          <button
            key={key}
            onClick={() => setStatusFilter(key as typeof statusFilter)}
            style={{
              padding: "7px 16px",
              borderRadius: 8,
              border: `1px solid ${statusFilter === key ? GREEN : "#e2e8f0"}`,
              background: statusFilter === key ? `${GREEN}12` : "#fff",
              color: statusFilter === key ? GREEN : "#64748b",
              fontSize: 13,
              fontWeight: statusFilter === key ? 700 : 500,
              cursor: "pointer",
            }}
          >
            {label}
          </button>
        ))}
      </div>

      {error && (
        <div style={{ padding: "40px 16px", textAlign: "center", background: "#fff", borderRadius: 12, border: "1px solid #e2e8f0" }}>
          <i className="fa-solid fa-triangle-exclamation" style={{ fontSize: 32, color: "#fca5a5", marginBottom: 12 }} />
          <div style={{ fontSize: 14, fontWeight: 700, color: "#64748b", marginBottom: 4 }}>Unable to load riders</div>
          <div style={{ fontSize: 12, color: "#94a3b8" }}>{error}</div>
          <div style={{ marginTop: 10, fontSize: 11, color: "#cbd5e1" }}>Deploy the rider-list edge function to the food backend.</div>
        </div>
      )}

      {!error && !loading && filtered.length === 0 && (
        <div style={{ padding: "48px 24px", textAlign: "center", background: "#fff", borderRadius: 12, border: "1px solid #e2e8f0" }}>
          <i className="fa-solid fa-person-biking" style={{ fontSize: 32, color: "#cbd5e1", marginBottom: 12 }} />
          <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No riders found</div>
          <div style={{ fontSize: 13, color: "#94a3b8" }}>
            {statusFilter === "all" ? "No riders are registered yet." : `No ${statusFilter} riders right now.`}
          </div>
        </div>
      )}

      {filtered.length > 0 && (
        <div style={{ background: "#fff", borderRadius: 12, border: "1px solid #e2e8f0", overflow: "hidden" }}>
          <table style={{ width: "100%", borderCollapse: "collapse" }}>
            <thead>
              <tr style={{ background: "#f8fafc" }}>
                {["Rider", "Status", "Rating", "Active Orders", "Last Seen", "Actions"].map((h) => (
                  <th key={h} style={{ padding: "10px 16px", textAlign: "left", fontSize: 11, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.5, borderBottom: "1px solid #e2e8f0" }}>
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {filtered.map((rider) => (
                <tr key={rider.id} style={{ borderBottom: "1px solid #f1f5f9" }}>
                  <td style={{ padding: "12px 16px" }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
                      <div style={{ width: 34, height: 34, borderRadius: "50%", background: ORANGE, color: "#fff", fontWeight: 900, fontSize: 12, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
                        {rider.display_name.charAt(0).toUpperCase()}
                      </div>
                      <div>
                        <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{rider.display_name}</div>
                        <div style={{ fontSize: 11, color: "#94a3b8" }}>{rider.phone}</div>
                      </div>
                    </div>
                  </td>
                  <td style={{ padding: "12px 16px" }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                      <div style={{ width: 8, height: 8, borderRadius: "50%", background: STATUS_COLOR[rider.status] }} />
                      <span style={{ fontSize: 12, fontWeight: 600, color: STATUS_COLOR[rider.status], textTransform: "capitalize" }}>
                        {rider.status}
                      </span>
                    </div>
                  </td>
                  <td style={{ padding: "12px 16px" }}>
                    <RatingStars rating={rider.rating} />
                  </td>
                  <td style={{ padding: "12px 16px", fontSize: 13, color: "#0f172a", fontWeight: 600 }}>
                    {rider.active_order_count} / 3
                    <div style={{ width: 60, height: 4, background: "#f1f5f9", borderRadius: 2, marginTop: 4 }}>
                      <div style={{ width: `${(rider.active_order_count / 3) * 100}%`, height: "100%", background: rider.active_order_count >= 3 ? "#dc2626" : GREEN, borderRadius: 2, transition: "width 0.3s" }} />
                    </div>
                  </td>
                  <td style={{ padding: "12px 16px", fontSize: 12, color: "#64748b" }}>
                    {timeAgo(rider.last_seen_at)}
                  </td>
                  <td style={{ padding: "12px 16px" }}>
                    <button
                      onClick={() => setSelected(rider)}
                      style={{ padding: "6px 14px", borderRadius: 8, background: `${GREEN}12`, border: `1px solid ${GREEN}30`, color: GREEN, fontSize: 12, fontWeight: 700, cursor: "pointer" }}
                    >
                      Assign Order
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {/* Assign modal */}
      {selected && (
        <div
          style={{ position: "fixed", inset: 0, background: "rgba(15,23,42,0.5)", display: "flex", alignItems: "center", justifyContent: "center", zIndex: 100, padding: 24 }}
          onClick={(e) => { if (e.target === e.currentTarget) setSelected(null); }}
        >
          <div style={{ background: "#fff", borderRadius: 20, padding: 28, width: "100%", maxWidth: 420, boxShadow: "0 24px 64px rgba(15,23,42,0.25)" }}>
            <div style={{ fontSize: 17, fontWeight: 900, color: "#0f172a", marginBottom: 4 }}>
              Assign Order to Rider
            </div>
            <div style={{ fontSize: 13, color: "#64748b", marginBottom: 20 }}>
              Manually assign an order to <strong>{selected.display_name}</strong>
            </div>

            <div style={{ marginBottom: 14 }}>
              <label style={{ fontSize: 12, fontWeight: 700, color: "#475569", display: "block", marginBottom: 6 }}>Order ID</label>
              <input
                value={assignOrderId}
                onChange={(e) => setAssignOrderId(e.target.value)}
                placeholder="Paste order UUID..."
                style={{ width: "100%", padding: "10px 12px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 13, outline: "none", boxSizing: "border-box", fontFamily: "monospace" }}
              />
            </div>

            <div style={{ marginBottom: 20 }}>
              <label style={{ fontSize: 12, fontWeight: 700, color: "#475569", display: "block", marginBottom: 6 }}>Notes (optional)</label>
              <input
                value={assignNote}
                onChange={(e) => setAssignNote(e.target.value)}
                placeholder="e.g. Last available rider in area"
                style={{ width: "100%", padding: "10px 12px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 13, outline: "none", boxSizing: "border-box" }}
              />
            </div>

            <div style={{ display: "flex", gap: 10 }}>
              <button onClick={() => setSelected(null)} style={{ flex: 1, padding: "11px", borderRadius: 10, background: "#f1f5f9", border: "none", cursor: "pointer", fontSize: 13, fontWeight: 700, color: "#64748b" }}>
                Cancel
              </button>
              <button
                onClick={handleAssign}
                disabled={!assignOrderId.trim() || assigning}
                style={{ flex: 1, padding: "11px", borderRadius: 10, background: !assignOrderId.trim() || assigning ? "#f1f5f9" : GREEN, border: "none", cursor: !assignOrderId.trim() || assigning ? "not-allowed" : "pointer", fontSize: 13, fontWeight: 700, color: !assignOrderId.trim() || assigning ? "#94a3b8" : "#fff" }}
              >
                {assigning ? "Assigning..." : "Confirm Assign"}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
