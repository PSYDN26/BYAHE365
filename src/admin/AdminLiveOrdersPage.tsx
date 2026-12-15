import { useState, useEffect, useCallback } from "react";
import { adminGetLiveOrders, adminRetryAssignment, LiveOrder, SlaLog, SlaPhase } from "../lib/riderApi";
import SlaTimeline from "../components/SlaTimeline";

const ORANGE = "#F7941D";
const GREEN = "#0F5C4D";

function slaHealth(slaLog: SlaLog | null): "green" | "yellow" | "red" | "none" {
  if (!slaLog?.phases) return "none";
  let hasAtRisk = false;
  const now = new Date();
  for (const phase of Object.values(slaLog.phases) as SlaPhase[]) {
    if (!phase?.started_at || phase.completed_at) continue;
    if (phase.breached) return "red";
    if (phase.deadline_at) {
      const minsLeft = (new Date(phase.deadline_at).getTime() - now.getTime()) / 60000;
      if (minsLeft < 3) hasAtRisk = true;
    }
  }
  return hasAtRisk ? "yellow" : "green";
}

const STATUS_LABELS: Record<string, string> = {
  pending: "Pending",
  accepted: "Accepted",
  preparing: "Preparing",
  ready: "Ready",
  assigned: "Assigned",
  on_the_way: "On the Way",
  delivered: "Delivered",
  cancelled: "Cancelled",
};

const STATUS_COLOR: Record<string, string> = {
  pending: "#f59e0b",
  accepted: "#3b82f6",
  preparing: ORANGE,
  ready: "#8b5cf6",
  assigned: "#06b6d4",
  on_the_way: GREEN,
  delivered: "#16a34a",
  cancelled: "#94a3b8",
};

function timeAgo(iso: string) {
  const secs = Math.floor((Date.now() - new Date(iso).getTime()) / 1000);
  if (secs < 60) return `${secs}s ago`;
  const mins = Math.floor(secs / 60);
  if (mins < 60) return `${mins}m ago`;
  return `${Math.floor(mins / 60)}h ago`;
}

export default function AdminLiveOrdersPage() {
  const [orders, setOrders] = useState<LiveOrder[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [filter, setFilter] = useState<"all" | "at_risk" | "breached" | "stuck">("all");
  const [expandedId, setExpandedId] = useState<string | null>(null);
  const [retrying, setRetrying] = useState<string | null>(null);
  const [retryResult, setRetryResult] = useState<Record<string, string>>({});

  const load = useCallback(async () => {
    try {
      const res = await adminGetLiveOrders();
      setOrders(res.orders);
      setError(null);
    } catch (e: any) {
      setError(e.message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
    const interval = setInterval(load, 15000);
    return () => clearInterval(interval);
  }, [load]);

  const handleRetry = async (orderId: string, e: React.MouseEvent) => {
    e.stopPropagation();
    setRetrying(orderId);
    try {
      const res = await adminRetryAssignment(orderId);
      const msg = res.action === "offered"
        ? `Offered to ${res.candidates ?? 0} rider(s)`
        : res.action === "escalated_to_open_pool"
        ? "No riders found — moved to open pool"
        : res.action === "already_processed"
        ? "Order already processed"
        : res.action;
      setRetryResult((prev) => ({ ...prev, [orderId]: msg }));
      setTimeout(() => {
        setRetryResult((prev) => { const n = { ...prev }; delete n[orderId]; return n; });
        load();
      }, 4000);
    } catch (err: any) {
      setRetryResult((prev) => ({ ...prev, [orderId]: `Error: ${err.message}` }));
      setTimeout(() => setRetryResult((prev) => { const n = { ...prev }; delete n[orderId]; return n; }), 4000);
    } finally {
      setRetrying(null);
    }
  };

  const isStuck = (o: LiveOrder) =>
    o.status === "ready" && (o.assignment_state === null || o.assignment_state === "auto_assign") && !o.rider_name;

  const filtered = orders.filter((o) => {
    if (filter === "stuck") return isStuck(o);
    if (filter === "all") return true;
    const h = slaHealth(o.sla_log);
    if (filter === "breached") return h === "red";
    if (filter === "at_risk") return h === "yellow" || h === "red";
    return true;
  });

  const breachCount = orders.filter((o) => slaHealth(o.sla_log) === "red").length;
  const atRiskCount = orders.filter((o) => slaHealth(o.sla_log) === "yellow").length;
  const stuckCount = orders.filter(isStuck).length;

  return (
    <div style={{ padding: 28, fontFamily: "'Plus Jakarta Sans', sans-serif", maxWidth: 1100 }}>
      {/* Header */}
      <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", marginBottom: 24, flexWrap: "wrap", gap: 12 }}>
        <div>
          <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a" }}>Live Orders</div>
          <div style={{ fontSize: 13, color: "#64748b", marginTop: 3 }}>
            {loading ? "Loading..." : `${orders.length} active orders · refreshes every 15s`}
          </div>
        </div>
        <button
          onClick={() => { setLoading(true); load(); }}
          style={{ display: "flex", alignItems: "center", gap: 6, padding: "8px 16px", borderRadius: 10, background: "#f1f5f9", border: "1px solid #e2e8f0", cursor: "pointer", fontSize: 13, fontWeight: 600, color: "#475569" }}
        >
          <i className="fa-solid fa-rotate" style={{ fontSize: 12 }} />
          Refresh
        </button>
      </div>

      {/* Stats bar */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(5, 1fr)", gap: 12, marginBottom: 24 }}>
        {[
          { label: "Active Orders", value: orders.length, color: "#3b82f6", icon: "fa-list" },
          { label: "SLA Breached", value: breachCount, color: "#dc2626", icon: "fa-triangle-exclamation" },
          { label: "At Risk", value: atRiskCount, color: ORANGE, icon: "fa-clock" },
          { label: "On Track", value: orders.length - breachCount - atRiskCount - stuckCount, color: "#16a34a", icon: "fa-circle-check" },
          { label: "Stuck (No Rider)", value: stuckCount, color: "#7c3aed", icon: "fa-motorcycle" },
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
          { key: "all", label: "All Active" },
          { key: "stuck", label: `Stuck (${stuckCount})` },
          { key: "at_risk", label: "At Risk" },
          { key: "breached", label: "Breached" },
        ].map(({ key, label }) => (
          <button
            key={key}
            onClick={() => setFilter(key as typeof filter)}
            style={{
              padding: "7px 16px",
              borderRadius: 8,
              border: `1px solid ${filter === key ? (key === "stuck" ? "#7c3aed" : GREEN) : "#e2e8f0"}`,
              background: filter === key ? `${key === "stuck" ? "#7c3aed" : GREEN}12` : "#fff",
              color: filter === key ? (key === "stuck" ? "#7c3aed" : GREEN) : "#64748b",
              fontSize: 13,
              fontWeight: filter === key ? 700 : 500,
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
          <div style={{ fontSize: 14, fontWeight: 700, color: "#64748b", marginBottom: 4 }}>Unable to load orders</div>
          <div style={{ fontSize: 12, color: "#94a3b8" }}>{error}</div>
          <div style={{ marginTop: 10, fontSize: 11, color: "#cbd5e1" }}>Deploy the admin-live-orders edge function to the food backend.</div>
        </div>
      )}

      {!error && !loading && filtered.length === 0 && (
        <div style={{ padding: "48px 24px", textAlign: "center", background: "#fff", borderRadius: 12, border: "1px solid #e2e8f0" }}>
          <div style={{ width: 56, height: 56, borderRadius: "50%", background: "#f0fdf4", display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 14px" }}>
            <i className="fa-solid fa-circle-check" style={{ fontSize: 24, color: "#16a34a" }} />
          </div>
          <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>
            {filter === "all" ? "No active orders" : filter === "stuck" ? "No stuck orders" : "No orders in this category"}
          </div>
          <div style={{ fontSize: 13, color: "#94a3b8" }}>
            {filter === "all" ? "All orders have been completed or cancelled." : filter === "stuck" ? "All ready orders have riders assigned." : "Everything is on track!"}
          </div>
        </div>
      )}

      {/* Orders table */}
      {filtered.length > 0 && (
        <div style={{ background: "#fff", borderRadius: 12, border: "1px solid #e2e8f0", overflow: "hidden" }}>
          <table style={{ width: "100%", borderCollapse: "collapse" }}>
            <thead>
              <tr style={{ background: "#f8fafc" }}>
                {["Health", "Order ID", "Restaurant", "Status", "Assignment", "Rider", "Created", ""].map((h) => (
                  <th key={h} style={{ padding: "10px 16px", textAlign: "left", fontSize: 11, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.5, borderBottom: "1px solid #e2e8f0" }}>
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {filtered.map((order) => {
                const health = slaHealth(order.sla_log);
                const healthColor = health === "red" ? "#dc2626" : health === "yellow" ? ORANGE : health === "green" ? "#16a34a" : "#cbd5e1";
                const isExpanded = expandedId === order.id;
                const stuck = isStuck(order);

                return (
                  <>
                    <tr
                      key={order.id}
                      onClick={() => setExpandedId(isExpanded ? null : order.id)}
                      style={{
                        borderBottom: "1px solid #f1f5f9",
                        cursor: "pointer",
                        background: stuck ? "#faf5ff" : isExpanded ? "#fafafa" : "#fff",
                        transition: "background 0.15s",
                      }}
                    >
                      <td style={{ padding: "12px 16px" }}>
                        <div style={{ width: 10, height: 10, borderRadius: "50%", background: healthColor, boxShadow: `0 0 6px ${healthColor}80` }} />
                      </td>
                      <td style={{ padding: "12px 16px", fontFamily: "monospace", fontSize: 12, color: "#475569" }}>
                        #{order.id.slice(-8).toUpperCase()}
                      </td>
                      <td style={{ padding: "12px 16px", fontSize: 13, fontWeight: 600, color: "#0f172a" }}>
                        {order.restaurant_name}
                      </td>
                      <td style={{ padding: "12px 16px" }}>
                        <span style={{ fontSize: 11, fontWeight: 700, color: STATUS_COLOR[order.status] ?? "#64748b", background: `${STATUS_COLOR[order.status] ?? "#64748b"}12`, padding: "3px 9px", borderRadius: 20 }}>
                          {STATUS_LABELS[order.status] ?? order.status}
                        </span>
                      </td>
                      <td style={{ padding: "12px 16px" }}>
                        {order.assignment_state ? (
                          <span style={{ fontSize: 11, fontWeight: 600, color: order.assignment_state === "open_pool" ? ORANGE : "#64748b", background: order.assignment_state === "open_pool" ? `${ORANGE}15` : "#f1f5f9", padding: "3px 9px", borderRadius: 20 }}>
                            {order.assignment_state === "auto_assign" ? "Auto" : order.assignment_state === "open_pool" ? "Open Pool" : order.assignment_state}
                          </span>
                        ) : (
                          <span style={{ fontSize: 11, color: stuck ? "#7c3aed" : "#94a3b8" }}>{stuck ? "Not triggered" : "—"}</span>
                        )}
                      </td>
                      <td style={{ padding: "12px 16px", fontSize: 12, color: order.rider_name ? "#0f172a" : "#94a3b8" }}>
                        {order.rider_name ?? "—"}
                      </td>
                      <td style={{ padding: "12px 16px", fontSize: 12, color: "#64748b" }}>
                        {timeAgo(order.created_at)}
                      </td>
                      <td style={{ padding: "12px 16px" }}>
                        {stuck ? (
                          <button
                            onClick={(e) => handleRetry(order.id, e)}
                            disabled={retrying === order.id}
                            style={{
                              padding: "5px 12px",
                              borderRadius: 8,
                              border: "1px solid #7c3aed",
                              background: retrying === order.id ? "#f3f4f6" : "#7c3aed",
                              color: retrying === order.id ? "#94a3b8" : "#fff",
                              fontSize: 11,
                              fontWeight: 700,
                              cursor: retrying === order.id ? "not-allowed" : "pointer",
                              whiteSpace: "nowrap",
                            }}
                          >
                            {retrying === order.id ? "..." : "Retry"}
                          </button>
                        ) : (
                          <i className={`fa-solid fa-chevron-${isExpanded ? "up" : "down"}`} style={{ fontSize: 10, color: "#cbd5e1" }} />
                        )}
                      </td>
                    </tr>
                    {retryResult[order.id] && (
                      <tr key={`${order.id}-retry`}>
                        <td colSpan={8} style={{ padding: "8px 24px", background: "#f5f3ff", borderBottom: "1px solid #ede9fe" }}>
                          <span style={{ fontSize: 12, color: "#7c3aed", fontWeight: 600 }}>
                            <i className="fa-solid fa-circle-info" style={{ marginRight: 6 }} />
                            {retryResult[order.id]}
                          </span>
                        </td>
                      </tr>
                    )}
                    {isExpanded && (
                      <tr key={`${order.id}-detail`}>
                        <td colSpan={8} style={{ padding: "16px 24px 20px", background: "#f8fafc", borderBottom: "1px solid #e2e8f0" }}>
                          <div style={{ maxWidth: 560 }}>
                            <div style={{ marginBottom: 14, padding: "10px 14px", background: "#fff", borderRadius: 10, border: "1px solid #e2e8f0" }}>
                              <div style={{ fontSize: 11, fontWeight: 700, color: "#64748b", marginBottom: 4, textTransform: "uppercase", letterSpacing: 0.5 }}>Full Order UUID</div>
                              <code style={{ fontSize: 12, color: "#0f172a", fontFamily: "monospace", userSelect: "all", letterSpacing: 0.3 }}>{order.id}</code>
                            </div>
                            <div style={{ fontSize: 12, fontWeight: 700, color: "#64748b", marginBottom: 12, textTransform: "uppercase", letterSpacing: 0.5 }}>SLA Timeline</div>
                            <SlaTimeline slaLog={order.sla_log} />
                          </div>
                        </td>
                      </tr>
                    )}
                  </>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
