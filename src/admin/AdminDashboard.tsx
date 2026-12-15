import { useEffect, useState } from "react";
import { useNavigate } from "../lib/router";
import {
  getAdminStats,
  getAdminApplications,
  AdminApplication,
} from "../lib/api";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const ROLE_LABELS: Record<string, string> = {
  merchant: "Merchant",
  delivery_rider: "Delivery Rider",
  tnvs_driver: "TNVS Driver",
  errand_runner: "Errand Runner",
  car_rental_provider: "Car Rental",
  event_organizer: "Event Organizer",
  tour_operator: "Tour Operator",
  activity_provider: "Activity Provider",
  lgu_partner: "LGU Partner",
};

function StatCard({
  icon, label, value, color, sub,
}: {
  icon: string; label: string; value: number | null; color: string; sub?: string;
}) {
  return (
    <div
      style={{
        background: "#fff",
        borderRadius: 14,
        padding: "22px 24px",
        border: "1px solid #e2e8f0",
        display: "flex",
        flexDirection: "column",
        gap: 12,
      }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
        <div
          style={{
            width: 42,
            height: 42,
            borderRadius: 11,
            background: `${color}18`,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          <i className={`fa-solid ${icon}`} style={{ fontSize: 17, color }} />
        </div>
        {sub && (
          <span style={{ fontSize: 11, color: "#94a3b8", fontWeight: 500 }}>{sub}</span>
        )}
      </div>
      <div>
        <div style={{ fontSize: 28, fontWeight: 900, color: "#0f172a", lineHeight: 1 }}>
          {value === null ? (
            <span style={{ fontSize: 20, color: "#cbd5e1" }}>—</span>
          ) : (
            value.toLocaleString()
          )}
        </div>
        <div style={{ fontSize: 12, color: "#64748b", fontWeight: 600, marginTop: 4 }}>
          {label}
        </div>
      </div>
    </div>
  );
}

function statusBadge(status: string) {
  const map: Record<string, { bg: string; color: string; label: string }> = {
    pending: { bg: "#fef3c7", color: "#92400e", label: "Pending" },
    approved: { bg: "#dcfce7", color: "#166534", label: "Approved" },
    rejected: { bg: "#fee2e2", color: "#991b1b", label: "Rejected" },
  };
  const s = map[status] || { bg: "#f1f5f9", color: "#475569", label: status };
  return (
    <span
      style={{
        background: s.bg,
        color: s.color,
        fontSize: 10,
        fontWeight: 700,
        padding: "3px 8px",
        borderRadius: 6,
        textTransform: "uppercase",
        letterSpacing: 0.5,
      }}
    >
      {s.label}
    </span>
  );
}

export default function AdminDashboard() {
  const navigate = useNavigate();
  const [stats, setStats] = useState<{
    total_users: number;
    pending_applications: number;
    active_partners: number;
    applications_this_week: number;
  } | null>(null);
  const [recent, setRecent] = useState<AdminApplication[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  useEffect(() => {
    Promise.all([getAdminStats(), getAdminApplications({ limit: 8 })])
      .then(([s, a]) => {
        setStats(s);
        setRecent(a.applications);
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  if (loading) {
    return (
      <div style={{ display: "flex", alignItems: "center", justifyContent: "center", height: 300 }}>
        <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 22, color: "#cbd5e1" }} />
      </div>
    );
  }

  return (
    <div style={{ padding: "28px 32px", maxWidth: 1200 }}>
      {error && (
        <div style={{ background: "#fee2e2", color: "#991b1b", padding: "10px 16px", borderRadius: 10, marginBottom: 20, fontSize: 13 }}>
          {error}
        </div>
      )}

      {/* Stats */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(4, 1fr)", gap: 16, marginBottom: 32 }}>
        <StatCard icon="fa-users" label="Total Users" value={stats?.total_users ?? null} color="#3b82f6" />
        <StatCard icon="fa-clock" label="Pending Applications" value={stats?.pending_applications ?? null} color={ORANGE} />
        <StatCard icon="fa-handshake" label="Active Partners" value={stats?.active_partners ?? null} color={GREEN} />
        <StatCard icon="fa-calendar-week" label="Applications This Week" value={stats?.applications_this_week ?? null} color="#8b5cf6" sub="7 days" />
      </div>

      {/* Recent Applications */}
      <div
        style={{
          background: "#fff",
          borderRadius: 14,
          border: "1px solid #e2e8f0",
          overflow: "hidden",
        }}
      >
        <div
          style={{
            padding: "18px 24px",
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            borderBottom: "1px solid #f1f5f9",
          }}
        >
          <div>
            <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>Recent Applications</div>
            <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2 }}>Latest partner applications across all roles</div>
          </div>
          <button
            onClick={() => navigate("/admin/applications")}
            style={{
              background: "#f8fafc",
              border: "1px solid #e2e8f0",
              borderRadius: 8,
              padding: "6px 14px",
              fontSize: 12,
              fontWeight: 700,
              color: "#475569",
              cursor: "pointer",
            }}
          >
            View all
          </button>
        </div>

        {recent.length === 0 ? (
          <div style={{ padding: "48px 24px", textAlign: "center", color: "#94a3b8", fontSize: 13 }}>
            No applications yet
          </div>
        ) : (
          <table style={{ width: "100%", borderCollapse: "collapse" }}>
            <thead>
              <tr style={{ background: "#f8fafc" }}>
                {["Applicant", "Role", "Status", "Submitted", ""].map((h) => (
                  <th
                    key={h}
                    style={{
                      padding: "10px 24px",
                      textAlign: "left",
                      fontSize: 10,
                      fontWeight: 700,
                      color: "#94a3b8",
                      textTransform: "uppercase",
                      letterSpacing: 0.8,
                      borderBottom: "1px solid #f1f5f9",
                    }}
                  >
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {recent.map((app, i) => (
                <tr
                  key={app.id}
                  style={{
                    borderBottom: i < recent.length - 1 ? "1px solid #f1f5f9" : "none",
                    transition: "background 0.1s",
                  }}
                  onMouseEnter={(e) => (e.currentTarget.style.background = "#fafafa")}
                  onMouseLeave={(e) => (e.currentTarget.style.background = "transparent")}
                >
                  <td style={{ padding: "14px 24px" }}>
                    <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>
                      {app.user.display_name || app.user.email}
                    </div>
                    <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2 }}>
                      {app.user.byahe_id}
                    </div>
                  </td>
                  <td style={{ padding: "14px 24px" }}>
                    <span
                      style={{
                        fontSize: 12,
                        fontWeight: 600,
                        color: "#334155",
                        background: "#f1f5f9",
                        padding: "3px 9px",
                        borderRadius: 6,
                      }}
                    >
                      {ROLE_LABELS[app.role_name] || app.role_name}
                    </span>
                  </td>
                  <td style={{ padding: "14px 24px" }}>{statusBadge(app.status)}</td>
                  <td style={{ padding: "14px 24px", fontSize: 12, color: "#64748b" }}>
                    {new Date(app.submitted_at).toLocaleDateString("en-PH", { dateStyle: "medium" })}
                  </td>
                  <td style={{ padding: "14px 24px" }}>
                    {app.status === "pending" && (
                      <button
                        onClick={() => navigate("/admin/applications")}
                        style={{
                          background: GREEN,
                          color: "#fff",
                          border: "none",
                          borderRadius: 7,
                          padding: "5px 12px",
                          fontSize: 11,
                          fontWeight: 700,
                          cursor: "pointer",
                        }}
                      >
                        Review
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
