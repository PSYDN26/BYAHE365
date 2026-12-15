import { useState, useEffect } from "react";
import { adminGetAssignments, AssignmentRecord } from "../lib/riderApi";

const ORANGE = "#F7941D";
const GREEN = "#0F5C4D";

const OUTCOME_COLORS: Record<string, string> = {
  accepted: "#16a34a",
  manual_grab: "#16a34a",
  admin_assigned: "#16a34a",
  declined: "#dc2626",
  timeout: "#f59e0b",
  cancelled: "#94a3b8",
  pending: "#3b82f6",
};

const TIER_LABELS: Record<string, string> = {
  auto_assign: "Auto",
  open_pool: "Pool",
  admin_manual: "Admin",
};

const TIER_COLORS: Record<string, string> = {
  auto_assign: "#3b82f6",
  open_pool: ORANGE,
  admin_manual: "#7c3aed",
};

function formatTime(iso: string) {
  return new Date(iso).toLocaleTimeString("en-PH", { hour: "2-digit", minute: "2-digit", second: "2-digit" });
}

function formatDate(iso: string) {
  return new Date(iso).toLocaleDateString("en-PH", { month: "short", day: "numeric" });
}

function responseSeconds(a: AssignmentRecord) {
  if (!a.responded_at) return null;
  return Math.round((new Date(a.responded_at).getTime() - new Date(a.offered_at).getTime()) / 1000);
}

export default function AdminAssignmentsPage() {
  const [assignments, setAssignments] = useState<AssignmentRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [outcomeFilter, setOutcomeFilter] = useState<"all" | "accepted" | "declined" | "timeout">("all");

  useEffect(() => {
    adminGetAssignments({ limit: 200 })
      .then((r) => setAssignments(r.assignments))
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  const filtered = outcomeFilter === "all"
    ? assignments
    : assignments.filter((a) => {
        if (outcomeFilter === "accepted") return ["accepted", "manual_grab", "admin_assigned"].includes(a.outcome);
        return a.outcome === outcomeFilter;
      });

  const total = assignments.length;
  const autoSuccess = assignments.filter((a) => a.tier === "auto_assign" && a.outcome === "accepted").length;
  const poolGrabs = assignments.filter((a) => a.outcome === "manual_grab").length;
  const adminManual = assignments.filter((a) => a.outcome === "admin_assigned").length;
  const autoAttempts = assignments.filter((a) => a.tier === "auto_assign").length;
  const autoRate = autoAttempts > 0 ? Math.round((autoSuccess / autoAttempts) * 100) : 0;

  const acceptedWithTime = assignments.filter((a) =>
    ["accepted", "manual_grab"].includes(a.outcome) && a.responded_at
  );
  const avgResponseSec = acceptedWithTime.length > 0
    ? Math.round(acceptedWithTime.reduce((s, a) => s + (responseSeconds(a) ?? 0), 0) / acceptedWithTime.length)
    : null;

  return (
    <div style={{ padding: 28, fontFamily: "'Plus Jakarta Sans', sans-serif", maxWidth: 1100 }}>
      {/* Header */}
      <div style={{ marginBottom: 24 }}>
        <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a" }}>Assignment History</div>
        <div style={{ fontSize: 13, color: "#64748b", marginTop: 3 }}>
          {loading ? "Loading..." : `${total} assignment records`}
        </div>
      </div>

      {/* Analytics cards */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(4, 1fr)", gap: 12, marginBottom: 24 }}>
        {[
          { label: "Auto-Assign Rate", value: `${autoRate}%`, sub: `${autoSuccess} of ${autoAttempts}`, color: "#3b82f6", icon: "fa-bolt" },
          { label: "Pool Grabs", value: poolGrabs, sub: "rider self-assigned", color: ORANGE, icon: "fa-hand-pointer" },
          { label: "Admin Assigned", value: adminManual, sub: "manual last-mile", color: "#8b5cf6", icon: "fa-user-shield" },
          { label: "Avg Response", value: avgResponseSec != null ? `${avgResponseSec}s` : "—", sub: "time to accept", color: GREEN, icon: "fa-stopwatch" },
        ].map(({ label, value, sub, color, icon }) => (
          <div key={label} style={{ background: "#fff", borderRadius: 12, padding: "14px 16px", border: "1px solid #e2e8f0", boxShadow: "0 1px 3px rgba(15,23,42,0.04)" }}>
            <div style={{ display: "flex", alignItems: "center", gap: 8, marginBottom: 8 }}>
              <div style={{ width: 28, height: 28, borderRadius: 8, background: `${color}12`, display: "flex", alignItems: "center", justifyContent: "center" }}>
                <i className={`fa-solid ${icon}`} style={{ fontSize: 12, color }} />
              </div>
            </div>
            <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a", lineHeight: 1 }}>{value}</div>
            <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 3 }}>{label}</div>
            <div style={{ fontSize: 10, color: "#cbd5e1", marginTop: 1 }}>{sub}</div>
          </div>
        ))}
      </div>

      {/* Tier breakdown */}
      {!loading && !error && assignments.length > 0 && (
        <div style={{ background: "#fff", borderRadius: 12, padding: "16px 20px", border: "1px solid #e2e8f0", marginBottom: 24, display: "flex", gap: 24, flexWrap: "wrap", alignItems: "center" }}>
          <div style={{ fontSize: 12, fontWeight: 700, color: "#64748b" }}>Assignment Tiers:</div>
          {[
            { key: "auto_assign", label: "Auto-Assign" },
            { key: "open_pool", label: "Open Pool" },
            { key: "admin_manual", label: "Admin Manual" },
          ].map(({ key, label }) => {
            const count = assignments.filter((a) => a.tier === key).length;
            const pct = total > 0 ? Math.round((count / total) * 100) : 0;
            return (
              <div key={key} style={{ display: "flex", alignItems: "center", gap: 8 }}>
                <div style={{ width: 10, height: 10, borderRadius: "50%", background: TIER_COLORS[key] }} />
                <span style={{ fontSize: 12, fontWeight: 600, color: "#475569" }}>{label}</span>
                <span style={{ fontSize: 12, fontWeight: 900, color: "#0f172a" }}>{pct}%</span>
                <span style={{ fontSize: 11, color: "#94a3b8" }}>({count})</span>
              </div>
            );
          })}
        </div>
      )}

      {/* Filters */}
      <div style={{ display: "flex", gap: 8, marginBottom: 20 }}>
        {[
          { key: "all", label: "All" },
          { key: "accepted", label: "Accepted" },
          { key: "declined", label: "Declined" },
          { key: "timeout", label: "Timed Out" },
        ].map(({ key, label }) => (
          <button
            key={key}
            onClick={() => setOutcomeFilter(key as typeof outcomeFilter)}
            style={{ padding: "7px 16px", borderRadius: 8, border: `1px solid ${outcomeFilter === key ? GREEN : "#e2e8f0"}`, background: outcomeFilter === key ? `${GREEN}12` : "#fff", color: outcomeFilter === key ? GREEN : "#64748b", fontSize: 13, fontWeight: outcomeFilter === key ? 700 : 500, cursor: "pointer" }}
          >
            {label}
          </button>
        ))}
      </div>

      {error && (
        <div style={{ padding: "40px 16px", textAlign: "center", background: "#fff", borderRadius: 12, border: "1px solid #e2e8f0" }}>
          <i className="fa-solid fa-triangle-exclamation" style={{ fontSize: 32, color: "#fca5a5", marginBottom: 12 }} />
          <div style={{ fontSize: 14, fontWeight: 700, color: "#64748b", marginBottom: 4 }}>Unable to load assignments</div>
          <div style={{ fontSize: 12, color: "#94a3b8" }}>{error}</div>
          <div style={{ marginTop: 10, fontSize: 11, color: "#cbd5e1" }}>Deploy the rider-assignments edge function to the food backend.</div>
        </div>
      )}

      {!error && !loading && filtered.length === 0 && (
        <div style={{ padding: "48px 24px", textAlign: "center", background: "#fff", borderRadius: 12, border: "1px solid #e2e8f0" }}>
          <i className="fa-solid fa-person-biking" style={{ fontSize: 32, color: "#cbd5e1", marginBottom: 12 }} />
          <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No assignment records</div>
          <div style={{ fontSize: 13, color: "#94a3b8" }}>Assignment records will appear here once the rider system is active.</div>
        </div>
      )}

      {filtered.length > 0 && (
        <div style={{ background: "#fff", borderRadius: 12, border: "1px solid #e2e8f0", overflow: "hidden" }}>
          <table style={{ width: "100%", borderCollapse: "collapse" }}>
            <thead>
              <tr style={{ background: "#f8fafc" }}>
                {["Date", "Order ID", "Rider", "Tier", "Rank", "Score", "Distance", "Response", "Outcome"].map((h) => (
                  <th key={h} style={{ padding: "10px 14px", textAlign: "left", fontSize: 11, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.5, borderBottom: "1px solid #e2e8f0" }}>
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {filtered.map((a) => {
                const respSecs = responseSeconds(a);
                return (
                  <tr key={a.id} style={{ borderBottom: "1px solid #f1f5f9" }}>
                    <td style={{ padding: "11px 14px", fontSize: 11, color: "#64748b" }}>
                      {formatDate(a.offered_at)}<br />
                      <span style={{ color: "#94a3b8" }}>{formatTime(a.offered_at)}</span>
                    </td>
                    <td style={{ padding: "11px 14px", fontFamily: "monospace", fontSize: 11, color: "#475569" }}>
                      #{a.order_id.slice(-8).toUpperCase()}
                    </td>
                    <td style={{ padding: "11px 14px", fontSize: 12, fontWeight: 600, color: "#0f172a" }}>
                      {a.rider_name ?? a.rider_byahe_id.slice(0, 10)}
                    </td>
                    <td style={{ padding: "11px 14px" }}>
                      <span style={{ fontSize: 11, fontWeight: 700, color: TIER_COLORS[a.tier], background: `${TIER_COLORS[a.tier]}15`, padding: "2px 8px", borderRadius: 20 }}>
                        {TIER_LABELS[a.tier]}
                      </span>
                    </td>
                    <td style={{ padding: "11px 14px", fontSize: 12, color: "#64748b" }}>
                      {a.rank ?? "—"}
                    </td>
                    <td style={{ padding: "11px 14px", fontSize: 12, fontWeight: 600, color: "#0f172a" }}>
                      {a.score != null ? a.score.toFixed(1) : "—"}
                    </td>
                    <td style={{ padding: "11px 14px", fontSize: 12, color: "#64748b" }}>
                      {a.distance_km != null ? `${a.distance_km.toFixed(1)} km` : "—"}
                    </td>
                    <td style={{ padding: "11px 14px", fontSize: 12, color: respSecs != null && respSecs < 15 ? "#16a34a" : "#64748b", fontWeight: respSecs != null ? 600 : 400 }}>
                      {respSecs != null ? `${respSecs}s` : "—"}
                    </td>
                    <td style={{ padding: "11px 14px" }}>
                      <span style={{ fontSize: 11, fontWeight: 700, color: OUTCOME_COLORS[a.outcome] ?? "#64748b", background: `${OUTCOME_COLORS[a.outcome] ?? "#64748b"}12`, padding: "3px 9px", borderRadius: 20, textTransform: "capitalize", whiteSpace: "nowrap" }}>
                        {a.outcome.replace("_", " ")}
                      </span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
