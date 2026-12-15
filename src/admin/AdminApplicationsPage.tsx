import { useEffect, useState, useCallback } from "react";
import { getAdminApplications, reviewApplication, AdminApplication } from "../lib/api";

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

const TABS = [
  { key: "all", label: "All" },
  { key: "pending", label: "Pending" },
  { key: "approved", label: "Approved" },
  { key: "rejected", label: "Rejected" },
];

function statusBadge(status: string) {
  const map: Record<string, { bg: string; color: string }> = {
    pending: { bg: "#fef3c7", color: "#92400e" },
    approved: { bg: "#dcfce7", color: "#166534" },
    rejected: { bg: "#fee2e2", color: "#991b1b" },
  };
  const s = map[status] || { bg: "#f1f5f9", color: "#475569" };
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
      {status}
    </span>
  );
}

function FormDataDrawer({
  app,
  onClose,
  onReview,
}: {
  app: AdminApplication;
  onClose: () => void;
  onReview: (action: "approve" | "reject", note: string) => Promise<void>;
}) {
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState("");

  async function handle(action: "approve" | "reject") {
    setBusy(true);
    setErr("");
    try {
      await onReview(action, note);
      onClose();
    } catch (e: unknown) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      {/* Backdrop */}
      <div
        onClick={onClose}
        style={{
          position: "fixed",
          inset: 0,
          background: "rgba(15,23,42,0.4)",
          zIndex: 100,
          backdropFilter: "blur(2px)",
        }}
      />
      {/* Drawer */}
      <div
        style={{
          position: "fixed",
          top: 0,
          right: 0,
          bottom: 0,
          width: 420,
          background: "#fff",
          zIndex: 101,
          display: "flex",
          flexDirection: "column",
          boxShadow: "-8px 0 40px rgba(15,23,42,0.12)",
          fontFamily: "'Plus Jakarta Sans', sans-serif",
        }}
      >
        {/* Header */}
        <div
          style={{
            padding: "20px 24px",
            borderBottom: "1px solid #f1f5f9",
            display: "flex",
            alignItems: "flex-start",
            justifyContent: "space-between",
          }}
        >
          <div>
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>
              {app.user.display_name || app.user.email}
            </div>
            <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 3 }}>
              {app.user.byahe_id} · {app.user.email}
            </div>
            <div style={{ marginTop: 8, display: "flex", alignItems: "center", gap: 8 }}>
              <span
                style={{
                  fontSize: 11,
                  fontWeight: 700,
                  color: "#334155",
                  background: "#f1f5f9",
                  padding: "3px 9px",
                  borderRadius: 6,
                }}
              >
                {ROLE_LABELS[app.role_name] || app.role_name}
              </span>
              {statusBadge(app.status)}
            </div>
          </div>
          <button
            onClick={onClose}
            style={{ background: "transparent", border: "none", cursor: "pointer", color: "#94a3b8", padding: 4, fontSize: 16 }}
          >
            <i className="fa-solid fa-xmark" />
          </button>
        </div>

        {/* Form data */}
        <div style={{ flex: 1, overflowY: "auto", padding: "20px 24px" }}>
          <div style={{ fontSize: 11, fontWeight: 700, letterSpacing: 1, color: "#94a3b8", textTransform: "uppercase", marginBottom: 14 }}>
            Application Details
          </div>
          <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
            {Object.entries(app.form_data).map(([k, v]) => (
              <div
                key={k}
                style={{
                  background: "#f8fafc",
                  border: "1px solid #e2e8f0",
                  borderRadius: 10,
                  padding: "12px 14px",
                }}
              >
                <div style={{ fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8, marginBottom: 4 }}>
                  {k.replace(/_/g, " ")}
                </div>
                <div style={{ fontSize: 13, fontWeight: 600, color: "#0f172a" }}>{v}</div>
              </div>
            ))}
          </div>

          <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 18 }}>
            Submitted {new Date(app.submitted_at).toLocaleString("en-PH")}
          </div>

          {app.reviewer_note && (
            <div
              style={{
                marginTop: 16,
                background: "#fffbeb",
                border: "1px solid #fde68a",
                borderRadius: 10,
                padding: "12px 14px",
              }}
            >
              <div style={{ fontSize: 10, fontWeight: 700, color: "#92400e", textTransform: "uppercase", letterSpacing: 0.8, marginBottom: 4 }}>
                Reviewer Note
              </div>
              <div style={{ fontSize: 13, color: "#78350f" }}>{app.reviewer_note}</div>
            </div>
          )}
        </div>

        {/* Actions — only for pending */}
        {app.status === "pending" && (
          <div
            style={{
              padding: "16px 24px 24px",
              borderTop: "1px solid #f1f5f9",
              display: "flex",
              flexDirection: "column",
              gap: 10,
            }}
          >
            {err && (
              <div style={{ background: "#fee2e2", color: "#991b1b", padding: "8px 12px", borderRadius: 8, fontSize: 12 }}>
                {err}
              </div>
            )}
            <textarea
              value={note}
              onChange={(e) => setNote(e.target.value)}
              placeholder="Reviewer note (optional)"
              rows={2}
              style={{
                width: "100%",
                border: "1px solid #e2e8f0",
                borderRadius: 10,
                padding: "10px 12px",
                fontSize: 13,
                fontFamily: "'Plus Jakarta Sans', sans-serif",
                resize: "none",
                outline: "none",
                color: "#0f172a",
                boxSizing: "border-box",
              }}
            />
            <div style={{ display: "flex", gap: 10 }}>
              <button
                onClick={() => handle("reject")}
                disabled={busy}
                style={{
                  flex: 1,
                  padding: "11px 0",
                  borderRadius: 10,
                  border: "1.5px solid #fca5a5",
                  background: "#fff",
                  color: "#dc2626",
                  fontWeight: 700,
                  fontSize: 13,
                  cursor: busy ? "not-allowed" : "pointer",
                  opacity: busy ? 0.6 : 1,
                  fontFamily: "'Plus Jakarta Sans', sans-serif",
                }}
              >
                <i className="fa-solid fa-xmark" style={{ marginRight: 6 }} />
                Reject
              </button>
              <button
                onClick={() => handle("approve")}
                disabled={busy}
                style={{
                  flex: 1,
                  padding: "11px 0",
                  borderRadius: 10,
                  border: "none",
                  background: GREEN,
                  color: "#fff",
                  fontWeight: 700,
                  fontSize: 13,
                  cursor: busy ? "not-allowed" : "pointer",
                  opacity: busy ? 0.6 : 1,
                  fontFamily: "'Plus Jakarta Sans', sans-serif",
                }}
              >
                {busy ? (
                  <i className="fa-solid fa-spinner fa-spin" />
                ) : (
                  <>
                    <i className="fa-solid fa-check" style={{ marginRight: 6 }} />
                    Approve
                  </>
                )}
              </button>
            </div>
          </div>
        )}
      </div>
    </>
  );
}

export default function AdminApplicationsPage() {
  const [tab, setTab] = useState("pending");
  const [apps, setApps] = useState<AdminApplication[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [selected, setSelected] = useState<AdminApplication | null>(null);
  const LIMIT = 20;

  const load = useCallback(() => {
    setLoading(true);
    setError("");
    getAdminApplications({ status: tab, page, limit: LIMIT })
      .then((res) => {
        setApps(res.applications);
        setTotal(res.total);
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, [tab, page]);

  useEffect(() => {
    setPage(1);
  }, [tab]);

  useEffect(() => {
    load();
  }, [load]);

  async function handleReview(action: "approve" | "reject", note: string) {
    if (!selected) return;
    await reviewApplication({ application_id: selected.id, action, reviewer_note: note });
    load();
  }

  const totalPages = Math.ceil(total / LIMIT);

  return (
    <div style={{ padding: "28px 32px" }}>
      {/* Header */}
      <div style={{ marginBottom: 24 }}>
        <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a" }}>Partner Applications</div>
        <div style={{ fontSize: 12, color: "#94a3b8", marginTop: 4 }}>
          Review and manage all incoming partner role applications
        </div>
      </div>

      {/* Tabs */}
      <div
        style={{
          display: "flex",
          gap: 2,
          background: "#f1f5f9",
          borderRadius: 10,
          padding: 4,
          width: "fit-content",
          marginBottom: 20,
        }}
      >
        {TABS.map((t) => (
          <button
            key={t.key}
            onClick={() => setTab(t.key)}
            style={{
              padding: "7px 18px",
              borderRadius: 8,
              border: "none",
              cursor: "pointer",
              fontSize: 12,
              fontWeight: 700,
              fontFamily: "'Plus Jakarta Sans', sans-serif",
              background: tab === t.key ? "#fff" : "transparent",
              color: tab === t.key ? "#0f172a" : "#94a3b8",
              boxShadow: tab === t.key ? "0 1px 4px rgba(15,23,42,0.08)" : "none",
              transition: "all 0.15s",
            }}
          >
            {t.label}
          </button>
        ))}
      </div>

      {error && (
        <div style={{ background: "#fee2e2", color: "#991b1b", padding: "10px 16px", borderRadius: 10, marginBottom: 16, fontSize: 13 }}>
          {error}
        </div>
      )}

      {/* Table */}
      <div
        style={{
          background: "#fff",
          borderRadius: 14,
          border: "1px solid #e2e8f0",
          overflow: "hidden",
        }}
      >
        {loading ? (
          <div style={{ display: "flex", alignItems: "center", justifyContent: "center", height: 200 }}>
            <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 20, color: "#cbd5e1" }} />
          </div>
        ) : apps.length === 0 ? (
          <div style={{ padding: "60px 24px", textAlign: "center", color: "#94a3b8", fontSize: 13 }}>
            No {tab === "all" ? "" : tab} applications found
          </div>
        ) : (
          <>
            <table style={{ width: "100%", borderCollapse: "collapse" }}>
              <thead>
                <tr style={{ background: "#f8fafc" }}>
                  {["Applicant", "Role", "Status", "Submitted", "Action"].map((h) => (
                    <th
                      key={h}
                      style={{
                        padding: "10px 20px",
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
                {apps.map((app, i) => (
                  <tr
                    key={app.id}
                    style={{
                      borderBottom: i < apps.length - 1 ? "1px solid #f1f5f9" : "none",
                      cursor: "pointer",
                      transition: "background 0.1s",
                    }}
                    onClick={() => setSelected(app)}
                    onMouseEnter={(e) => (e.currentTarget.style.background = "#fafafa")}
                    onMouseLeave={(e) => (e.currentTarget.style.background = "transparent")}
                  >
                    <td style={{ padding: "14px 20px" }}>
                      <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>
                        {app.user.display_name || app.user.email}
                      </div>
                      <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2 }}>
                        {app.user.byahe_id} · {app.user.email}
                      </div>
                    </td>
                    <td style={{ padding: "14px 20px" }}>
                      <span
                        style={{
                          fontSize: 11,
                          fontWeight: 700,
                          color: "#334155",
                          background: "#f1f5f9",
                          padding: "3px 9px",
                          borderRadius: 6,
                        }}
                      >
                        {ROLE_LABELS[app.role_name] || app.role_name}
                      </span>
                    </td>
                    <td style={{ padding: "14px 20px" }}>{statusBadge(app.status)}</td>
                    <td style={{ padding: "14px 20px", fontSize: 12, color: "#64748b" }}>
                      {new Date(app.submitted_at).toLocaleDateString("en-PH", { dateStyle: "medium" })}
                    </td>
                    <td style={{ padding: "14px 20px" }} onClick={(e) => e.stopPropagation()}>
                      {app.status === "pending" ? (
                        <div style={{ display: "flex", gap: 6 }}>
                          <button
                            onClick={() => setSelected(app)}
                            style={{
                              background: GREEN,
                              color: "#fff",
                              border: "none",
                              borderRadius: 7,
                              padding: "5px 12px",
                              fontSize: 11,
                              fontWeight: 700,
                              cursor: "pointer",
                              fontFamily: "'Plus Jakarta Sans', sans-serif",
                            }}
                          >
                            Review
                          </button>
                        </div>
                      ) : (
                        <button
                          onClick={() => setSelected(app)}
                          style={{
                            background: "#f8fafc",
                            color: "#64748b",
                            border: "1px solid #e2e8f0",
                            borderRadius: 7,
                            padding: "5px 12px",
                            fontSize: 11,
                            fontWeight: 700,
                            cursor: "pointer",
                            fontFamily: "'Plus Jakarta Sans', sans-serif",
                          }}
                        >
                          Details
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>

            {/* Pagination */}
            {totalPages > 1 && (
              <div
                style={{
                  padding: "14px 20px",
                  borderTop: "1px solid #f1f5f9",
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "space-between",
                  fontSize: 12,
                  color: "#64748b",
                }}
              >
                <span>
                  Showing {(page - 1) * LIMIT + 1}–{Math.min(page * LIMIT, total)} of {total}
                </span>
                <div style={{ display: "flex", gap: 6 }}>
                  <button
                    onClick={() => setPage((p) => Math.max(1, p - 1))}
                    disabled={page === 1}
                    style={{
                      padding: "5px 12px",
                      border: "1px solid #e2e8f0",
                      borderRadius: 7,
                      background: "#fff",
                      cursor: page === 1 ? "not-allowed" : "pointer",
                      opacity: page === 1 ? 0.4 : 1,
                      fontSize: 12,
                      fontWeight: 600,
                      color: "#475569",
                    }}
                  >
                    Prev
                  </button>
                  <button
                    onClick={() => setPage((p) => Math.min(totalPages, p + 1))}
                    disabled={page === totalPages}
                    style={{
                      padding: "5px 12px",
                      border: "1px solid #e2e8f0",
                      borderRadius: 7,
                      background: "#fff",
                      cursor: page === totalPages ? "not-allowed" : "pointer",
                      opacity: page === totalPages ? 0.4 : 1,
                      fontSize: 12,
                      fontWeight: 600,
                      color: "#475569",
                    }}
                  >
                    Next
                  </button>
                </div>
              </div>
            )}
          </>
        )}
      </div>

      {/* Detail drawer */}
      {selected && (
        <FormDataDrawer
          app={selected}
          onClose={() => setSelected(null)}
          onReview={handleReview}
        />
      )}
    </div>
  );
}
