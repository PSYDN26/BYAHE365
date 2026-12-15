import { useEffect, useState, useCallback } from "react";
import { getAdminAuditLog, AuditEntry } from "../lib/api";

const ACTION_META: Record<string, { label: string; bg: string; color: string; icon: string }> = {
  "user.register":       { label: "Registration",           bg: "#eff6ff", color: "#1d4ed8", icon: "fa-user-plus" },
  "role.assign":         { label: "Role Assigned",          bg: "#f5f3ff", color: "#6d28d9", icon: "fa-shield-halved" },
  "application.approve": { label: "Application Approved",   bg: "#dcfce7", color: "#15803d", icon: "fa-circle-check" },
  "application.reject":  { label: "Application Rejected",   bg: "#fee2e2", color: "#b91c1c", icon: "fa-circle-xmark" },
  "kyc.approve":         { label: "KYC Approved",           bg: "#dcfce7", color: "#15803d", icon: "fa-id-card" },
  "kyc.reject":          { label: "KYC Rejected",           bg: "#fee2e2", color: "#b91c1c", icon: "fa-id-card" },
  "org.create":          { label: "Org Created",            bg: "#f0fdf4", color: "#166534", icon: "fa-building" },
  "org.update":          { label: "Org Updated",            bg: "#eff6ff", color: "#1d4ed8", icon: "fa-building" },
  "org.delete":          { label: "Org Deleted",            bg: "#fee2e2", color: "#b91c1c", icon: "fa-building" },
  "org.member_add":      { label: "Member Added",           bg: "#f0fdf4", color: "#166534", icon: "fa-user-plus" },
  "org.member_remove":   { label: "Member Removed",         bg: "#fff7ed", color: "#c2410c", icon: "fa-user-minus" },
  "permission.grant":    { label: "Permission Granted",     bg: "#f0fdf4", color: "#166534", icon: "fa-lock-open" },
  "permission.revoke":   { label: "Permission Revoked",     bg: "#fff7ed", color: "#c2410c", icon: "fa-lock" },
};

const ALL_ACTIONS = Object.keys(ACTION_META);

const GREEN = "#0F5C4D";

function ActionBadge({ action }: { action: string }) {
  const m = ACTION_META[action] || { label: action, bg: "#f1f5f9", color: "#475569", icon: "fa-circle" };
  return (
    <span style={{ display: "inline-flex", alignItems: "center", gap: 5, background: m.bg, color: m.color, fontSize: 11, fontWeight: 700, padding: "3px 9px", borderRadius: 6, whiteSpace: "nowrap" }}>
      <i className={`fa-solid ${m.icon}`} style={{ fontSize: 10 }} />
      {m.label}
    </span>
  );
}

function DetailSummary({ action, details }: { action: string; details: Record<string, unknown> | null }) {
  if (!details) return <span style={{ color: "#cbd5e1", fontSize: 12 }}>—</span>;

  if (action === "user.register") {
    return <span style={{ fontSize: 12, color: "#475569" }}>{String(details.email ?? "")}</span>;
  }
  if (action === "role.assign") {
    const role = String(details.role_name ?? "");
    return <span style={{ fontSize: 11, fontWeight: 700, background: "#f5f3ff", color: "#6d28d9", padding: "2px 7px", borderRadius: 5 }}>{role.replace(/_/g, " ")}</span>;
  }
  if (action.startsWith("application.")) {
    const role = String(details.role_name ?? "");
    const note = details.reviewer_note ? String(details.reviewer_note) : null;
    return (
      <span style={{ fontSize: 12, color: "#475569" }}>
        <span style={{ fontWeight: 700 }}>{role.replace(/_/g, " ")}</span>
        {note && <span style={{ color: "#94a3b8" }}> — {note.length > 40 ? note.slice(0, 40) + "…" : note}</span>}
      </span>
    );
  }
  if (action.startsWith("kyc.")) {
    const note = details.reviewer_note ? String(details.reviewer_note) : null;
    if (!note) return <span style={{ fontSize: 12, color: "#94a3b8" }}>No note</span>;
    return <span style={{ fontSize: 12, color: "#475569" }}>{note.length > 50 ? note.slice(0, 50) + "…" : note}</span>;
  }
  return <span style={{ fontSize: 12, color: "#94a3b8" }}>—</span>;
}

function ActorCell({ entry }: { entry: AuditEntry }) {
  if (entry.action === "user.register") {
    return (
      <div>
        <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>{entry.actor_name || "—"}</div>
        {entry.actor_byahe_id && (
          <span style={{ fontFamily: "monospace", fontSize: 10, color: "#64748b", background: "#f1f5f9", padding: "1px 5px", borderRadius: 4 }}>{entry.actor_byahe_id}</span>
        )}
      </div>
    );
  }
  return (
    <div>
      <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>{entry.actor_name || "System"}</div>
      {entry.actor_byahe_id && (
        <span style={{ fontFamily: "monospace", fontSize: 10, color: "#64748b", background: "#f1f5f9", padding: "1px 5px", borderRadius: 4 }}>{entry.actor_byahe_id}</span>
      )}
    </div>
  );
}

function TargetCell({ entry }: { entry: AuditEntry }) {
  if (!entry.target_user_id && entry.action === "user.register") {
    return <span style={{ fontSize: 12, color: "#94a3b8" }}>Self</span>;
  }
  if (!entry.target_byahe_id && !entry.target_name) {
    return <span style={{ fontSize: 12, color: "#94a3b8" }}>—</span>;
  }
  return (
    <div>
      <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>{entry.target_name || "—"}</div>
      {entry.target_byahe_id && (
        <span style={{ fontFamily: "monospace", fontSize: 10, color: "#64748b", background: "#f1f5f9", padding: "1px 5px", borderRadius: 4 }}>{entry.target_byahe_id}</span>
      )}
    </div>
  );
}

export default function AdminAuditPage() {
  const [entries, setEntries] = useState<AuditEntry[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  // filters
  const [actionFilter, setActionFilter] = useState("");
  const [searchInput, setSearchInput] = useState("");
  const [search, setSearch] = useState("");
  const [dateFrom, setDateFrom] = useState("");
  const [dateTo, setDateTo] = useState("");

  const LIMIT = 50;

  const load = useCallback(() => {
    setLoading(true);
    setError("");
    getAdminAuditLog({ action: actionFilter || undefined, search: search || undefined, date_from: dateFrom || undefined, date_to: dateTo || undefined, page, limit: LIMIT })
      .then((res) => { setEntries(res.entries); setTotal(res.total); })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, [actionFilter, search, dateFrom, dateTo, page]);

  useEffect(() => { setPage(1); }, [actionFilter, search, dateFrom, dateTo]);
  useEffect(() => { load(); }, [load]);

  function handleSearch(e: React.FormEvent) {
    e.preventDefault();
    setSearch(searchInput.trim());
  }

  function clearFilters() {
    setActionFilter("");
    setSearchInput("");
    setSearch("");
    setDateFrom("");
    setDateTo("");
  }

  const hasFilters = actionFilter || search || dateFrom || dateTo;
  const totalPages = Math.ceil(total / LIMIT);

  return (
    <div style={{ padding: "28px 32px", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ marginBottom: 20 }}>
        <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a" }}>Audit Log</div>
        <div style={{ fontSize: 12, color: "#94a3b8", marginTop: 4 }}>
          {total.toLocaleString()} total events recorded
        </div>
      </div>

      {/* Filter bar */}
      <div style={{ background: "#fff", border: "1px solid #e2e8f0", borderRadius: 14, padding: "16px 20px", marginBottom: 20, display: "flex", flexWrap: "wrap", gap: 12, alignItems: "flex-end" }}>
        {/* Action filter */}
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <label style={{ fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8 }}>Action</label>
          <select
            value={actionFilter}
            onChange={(e) => setActionFilter(e.target.value)}
            style={{ height: 36, border: "1px solid #e2e8f0", borderRadius: 8, padding: "0 10px", fontSize: 12, fontFamily: "'Plus Jakarta Sans', sans-serif", color: "#0f172a", background: "#fff", outline: "none", minWidth: 180 }}
          >
            <option value="">All actions</option>
            {ALL_ACTIONS.map((a) => (
              <option key={a} value={a}>{ACTION_META[a].label}</option>
            ))}
          </select>
        </div>

        {/* Search */}
        <form onSubmit={handleSearch} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <label style={{ fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8 }}>Search</label>
          <div style={{ display: "flex", gap: 6 }}>
            <div style={{ display: "flex", alignItems: "center", background: "#f8fafc", border: "1px solid #e2e8f0", borderRadius: 8, padding: "0 10px", gap: 6, height: 36 }}>
              <i className="fa-solid fa-magnifying-glass" style={{ fontSize: 11, color: "#94a3b8" }} />
              <input
                value={searchInput}
                onChange={(e) => setSearchInput(e.target.value)}
                placeholder="Name or Byahe ID..."
                style={{ border: "none", outline: "none", fontSize: 12, color: "#0f172a", width: 180, fontFamily: "'Plus Jakarta Sans', sans-serif", background: "transparent" }}
              />
              {searchInput && (
                <button type="button" onClick={() => { setSearchInput(""); setSearch(""); }} style={{ background: "transparent", border: "none", cursor: "pointer", color: "#94a3b8", padding: 0 }}>
                  <i className="fa-solid fa-xmark" style={{ fontSize: 11 }} />
                </button>
              )}
            </div>
            <button type="submit" style={{ height: 36, padding: "0 14px", background: GREEN, color: "#fff", border: "none", borderRadius: 8, fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>
              Go
            </button>
          </div>
        </form>

        {/* Date from */}
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <label style={{ fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8 }}>From</label>
          <input
            type="date"
            value={dateFrom}
            onChange={(e) => setDateFrom(e.target.value)}
            style={{ height: 36, border: "1px solid #e2e8f0", borderRadius: 8, padding: "0 10px", fontSize: 12, fontFamily: "'Plus Jakarta Sans', sans-serif", color: "#0f172a", background: "#fff", outline: "none" }}
          />
        </div>

        {/* Date to */}
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <label style={{ fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8 }}>To</label>
          <input
            type="date"
            value={dateTo}
            onChange={(e) => setDateTo(e.target.value)}
            style={{ height: 36, border: "1px solid #e2e8f0", borderRadius: 8, padding: "0 10px", fontSize: 12, fontFamily: "'Plus Jakarta Sans', sans-serif", color: "#0f172a", background: "#fff", outline: "none" }}
          />
        </div>

        {hasFilters && (
          <button
            onClick={clearFilters}
            style={{ height: 36, padding: "0 14px", background: "#f1f5f9", color: "#475569", border: "1px solid #e2e8f0", borderRadius: 8, fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", alignSelf: "flex-end" }}
          >
            Clear
          </button>
        )}
      </div>

      {error && (
        <div style={{ background: "#fee2e2", color: "#991b1b", padding: "10px 16px", borderRadius: 10, marginBottom: 16, fontSize: 13 }}>{error}</div>
      )}

      {/* Table */}
      <div style={{ background: "#fff", borderRadius: 14, border: "1px solid #e2e8f0", overflow: "hidden" }}>
        {loading ? (
          <div style={{ display: "flex", alignItems: "center", justifyContent: "center", height: 200 }}>
            <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 20, color: "#cbd5e1" }} />
          </div>
        ) : entries.length === 0 ? (
          <div style={{ padding: "60px 24px", textAlign: "center" }}>
            <i className="fa-solid fa-clipboard-list" style={{ fontSize: 32, color: "#e2e8f0", marginBottom: 12, display: "block" }} />
            <div style={{ fontSize: 13, color: "#94a3b8", fontWeight: 600 }}>No audit events found</div>
            {hasFilters && <div style={{ fontSize: 12, color: "#cbd5e1", marginTop: 4 }}>Try clearing the filters</div>}
          </div>
        ) : (
          <>
            <table style={{ width: "100%", borderCollapse: "collapse" }}>
              <thead>
                <tr style={{ background: "#f8fafc" }}>
                  {["Time", "Action", "Actor", "Target", "Details"].map((h) => (
                    <th key={h} style={{ padding: "10px 20px", textAlign: "left", fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8, borderBottom: "1px solid #f1f5f9", whiteSpace: "nowrap" }}>
                      {h}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {entries.map((entry, i) => (
                  <tr
                    key={entry.id}
                    style={{ borderBottom: i < entries.length - 1 ? "1px solid #f1f5f9" : "none", transition: "background 0.1s" }}
                    onMouseEnter={(e) => (e.currentTarget.style.background = "#fafafa")}
                    onMouseLeave={(e) => (e.currentTarget.style.background = "transparent")}
                  >
                    <td style={{ padding: "12px 20px", whiteSpace: "nowrap" }}>
                      <div style={{ fontSize: 12, fontWeight: 600, color: "#334155" }}>
                        {new Date(entry.created_at).toLocaleString("en-PH", { dateStyle: "medium", timeStyle: "short" })}
                      </div>
                    </td>
                    <td style={{ padding: "12px 20px" }}>
                      <ActionBadge action={entry.action} />
                    </td>
                    <td style={{ padding: "12px 20px" }}>
                      <ActorCell entry={entry} />
                    </td>
                    <td style={{ padding: "12px 20px" }}>
                      <TargetCell entry={entry} />
                    </td>
                    <td style={{ padding: "12px 20px" }}>
                      <DetailSummary action={entry.action} details={entry.details} />
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>

            {totalPages > 1 && (
              <div style={{ padding: "14px 20px", borderTop: "1px solid #f1f5f9", display: "flex", alignItems: "center", justifyContent: "space-between", fontSize: 12, color: "#64748b" }}>
                <span>Showing {(page - 1) * LIMIT + 1}–{Math.min(page * LIMIT, total)} of {total.toLocaleString()}</span>
                <div style={{ display: "flex", gap: 6 }}>
                  <button onClick={() => setPage((p) => Math.max(1, p - 1))} disabled={page === 1} style={{ padding: "5px 12px", border: "1px solid #e2e8f0", borderRadius: 7, background: "#fff", cursor: page === 1 ? "not-allowed" : "pointer", opacity: page === 1 ? 0.4 : 1, fontSize: 12, fontWeight: 600, color: "#475569" }}>
                    Prev
                  </button>
                  <span style={{ padding: "5px 10px", fontSize: 12, color: "#94a3b8" }}>{page} / {totalPages}</span>
                  <button onClick={() => setPage((p) => Math.min(totalPages, p + 1))} disabled={page === totalPages} style={{ padding: "5px 12px", border: "1px solid #e2e8f0", borderRadius: 7, background: "#fff", cursor: page === totalPages ? "not-allowed" : "pointer", opacity: page === totalPages ? 0.4 : 1, fontSize: 12, fontWeight: 600, color: "#475569" }}>
                    Next
                  </button>
                </div>
              </div>
            )}
          </>
        )}
      </div>
    </div>
  );
}
