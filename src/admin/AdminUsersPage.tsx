import { useEffect, useState, useCallback } from "react";
import { getAdminUsers, getAdminKycDetail, reviewKyc, assignRole, AdminUser, AdminKycDetail } from "../lib/api";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const ROLE_COLORS: Record<string, { bg: string; color: string }> = {
  super_admin: { bg: "#fef3c7", color: "#92400e" },
  admin_manager: { bg: "#fef3c7", color: "#92400e" },
  admin_executive: { bg: "#fef3c7", color: "#92400e" },
  customer: { bg: "#f0fdf4", color: "#166534" },
  merchant: { bg: "#eff6ff", color: "#1e40af" },
  delivery_rider: { bg: "#f5f3ff", color: "#5b21b6" },
  tnvs_driver: { bg: "#fff7ed", color: "#9a3412" },
  event_organizer: { bg: "#fdf2f8", color: "#86198f" },
  tour_operator: { bg: "#ecfdf5", color: "#065f46" },
};

function RoleBadge({ role }: { role: string }) {
  const s = ROLE_COLORS[role] || { bg: "#f1f5f9", color: "#475569" };
  return (
    <span style={{ background: s.bg, color: s.color, fontSize: 10, fontWeight: 700, padding: "2px 7px", borderRadius: 5, textTransform: "capitalize", whiteSpace: "nowrap" }}>
      {role.replace(/_/g, " ")}
    </span>
  );
}

const KYC_STATUS_STYLE: Record<string, { bg: string; color: string }> = {
  none: { bg: "#f1f5f9", color: "#94a3b8" },
  pending: { bg: "#fef3c7", color: "#92400e" },
  verified: { bg: "#dcfce7", color: "#166534" },
  rejected: { bg: "#fee2e2", color: "#991b1b" },
};

function KycBadge({ status }: { status: string }) {
  const s = KYC_STATUS_STYLE[status] || KYC_STATUS_STYLE.none;
  return (
    <span style={{ background: s.bg, color: s.color, fontSize: 10, fontWeight: 700, padding: "2px 7px", borderRadius: 5, textTransform: "capitalize" }}>
      {status}
    </span>
  );
}

function initials(name: string, fallback: string) {
  const src = name || fallback;
  return src.split(" ").map((w) => w[0]).join("").toUpperCase().slice(0, 2);
}

// ── User Detail Drawer ─────────────────────────────────────────────────────────

const KYC_FIELD_LABELS: Record<string, string> = {
  full_name: "Full Legal Name",
  birthdate: "Date of Birth",
  id_type: "ID Type",
  id_number: "ID Number",
  address: "Home Address",
  municipality: "City / Municipality",
};

function UserDetailDrawer({
  user,
  onClose,
  onKycUpdated,
  onRoleAssigned,
}: {
  user: AdminUser;
  onClose: () => void;
  onKycUpdated: (userId: string, newStatus: string) => void;
  onRoleAssigned: (userId: string, newRole: string) => void;
}) {
  const [detail, setDetail] = useState<AdminKycDetail | null>(null);
  const [loadingDetail, setLoadingDetail] = useState(false);
  const [detailError, setDetailError] = useState("");

  const [reviewNote, setReviewNote] = useState("");
  const [reviewing, setReviewing] = useState(false);
  const [reviewError, setReviewError] = useState("");

  const [imageLoaded, setImageLoaded] = useState(false);
  const [imageError, setImageError] = useState(false);

  // Assign role
  const ALL_ROLES = ["customer", "merchant", "delivery_rider", "event_organizer", "tnvs_driver", "errand_runner", "car_rental_provider", "tour_operator", "activity_provider", "lgu_partner", "customer_service", "admin_executive", "admin_manager", "super_admin"];
  const [selectedRole, setSelectedRole] = useState("");
  const [assigning, setAssigning] = useState(false);
  const [assignError, setAssignError] = useState("");
  const [assignSuccess, setAssignSuccess] = useState("");

  async function handleAssignRole() {
    if (!selectedRole || assigning) return;
    setAssigning(true);
    setAssignError("");
    setAssignSuccess("");
    try {
      await assignRole({ user_id: user.id, role_name: selectedRole });
      setAssignSuccess(`Role "${selectedRole.replace(/_/g, " ")}" assigned.`);
      onRoleAssigned(user.id, selectedRole);
      setSelectedRole("");
    } catch (e: unknown) {
      setAssignError(e instanceof Error ? e.message : "Failed to assign role");
    } finally {
      setAssigning(false);
    }
  }

  const needsDetail = user.kyc_status !== "none";

  useEffect(() => {
    if (!needsDetail) return;
    setLoadingDetail(true);
    setDetailError("");
    getAdminKycDetail(user.id)
      .then(setDetail)
      .catch((e) => setDetailError(e.message))
      .finally(() => setLoadingDetail(false));
  }, [user.id, needsDetail]);

  async function handleReview(action: "approve" | "reject") {
    setReviewing(true);
    setReviewError("");
    try {
      const result = await reviewKyc({ user_id: user.id, action, reviewer_note: reviewNote.trim() || undefined });
      onKycUpdated(user.id, result.kyc_status);
      onClose();
    } catch (e: unknown) {
      setReviewError(e instanceof Error ? e.message : "Action failed. Please try again.");
    } finally {
      setReviewing(false);
    }
  }

  const kycData = detail?.kyc.data;
  const imageUrl = detail?.kyc.id_image_url;
  const isPdf = kycData?.id_image_path?.endsWith(".pdf");
  const isPending = user.kyc_status === "pending";

  return (
    <>
      {/* Overlay */}
      <div
        style={{ position: "fixed", inset: 0, background: "rgba(0,0,0,0.35)", zIndex: 40 }}
        onClick={onClose}
      />

      {/* Panel */}
      <div
        style={{
          position: "fixed", top: 0, right: 0, bottom: 0, width: 480, zIndex: 50,
          background: "#fff", boxShadow: "-8px 0 40px rgba(0,0,0,0.12)",
          display: "flex", flexDirection: "column", fontFamily: "'Plus Jakarta Sans', sans-serif",
        }}
      >
        {/* Header */}
        <div style={{ padding: "20px 24px 16px", borderBottom: "1px solid #f1f5f9", display: "flex", alignItems: "center", justifyContent: "space-between", flexShrink: 0 }}>
          <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>User Details</div>
          <button
            onClick={onClose}
            style={{ background: "#f1f5f9", border: "none", borderRadius: "50%", width: 32, height: 32, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
          >
            <i className="fa-solid fa-xmark" style={{ fontSize: 14, color: "#64748b" }} />
          </button>
        </div>

        {/* Scrollable Body */}
        <div style={{ overflowY: "auto", flex: 1, padding: "20px 24px 32px" }}>

          {/* User card */}
          <div style={{ display: "flex", alignItems: "center", gap: 14, marginBottom: 20, padding: 16, background: "#f8fafc", borderRadius: 14, border: "1px solid #e2e8f0" }}>
            <div style={{ width: 52, height: 52, borderRadius: "50%", background: GREEN, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 16, fontWeight: 900, color: "#fff", flexShrink: 0 }}>
              {initials(user.display_name, user.email)}
            </div>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 2 }}>{user.display_name || "—"}</div>
              <div style={{ fontSize: 12, color: "#64748b", marginBottom: 4, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{user.email}</div>
              <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                <span style={{ fontFamily: "monospace", fontSize: 11, fontWeight: 700, color: "#334155", background: "#e2e8f0", padding: "2px 7px", borderRadius: 5 }}>{user.byahe_id}</span>
                <KycBadge status={user.kyc_status} />
                <span style={{ fontSize: 10, fontWeight: 700, padding: "2px 7px", borderRadius: 5, background: user.status === "active" ? "#dcfce7" : "#fee2e2", color: user.status === "active" ? "#166534" : "#991b1b", textTransform: "capitalize" }}>
                  {user.status}
                </span>
              </div>
            </div>
          </div>

          {/* Meta row */}
          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12, marginBottom: 20 }}>
            <MetaItem icon="fa-phone" label="Phone" value={user.phone || "Not set"} />
            <MetaItem icon="fa-calendar" label="Joined" value={new Date(user.created_at).toLocaleDateString("en-PH", { dateStyle: "medium" })} />
          </div>

          {/* Roles */}
          <DrawerSection label="Roles">
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6, marginBottom: 14 }}>
              {user.roles.length === 0
                ? <span style={{ fontSize: 12, color: "#94a3b8" }}>No roles assigned</span>
                : user.roles.map((r) => <RoleBadge key={r} role={r} />)
              }
            </div>
            {/* Assign new role */}
            <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
              <select
                value={selectedRole}
                onChange={(e) => { setSelectedRole(e.target.value); setAssignError(""); setAssignSuccess(""); }}
                style={{ flex: 1, border: "1.5px solid #e2e8f0", borderRadius: 9, padding: "8px 10px", fontSize: 12, fontFamily: "'Plus Jakarta Sans', sans-serif", color: selectedRole ? "#0f172a" : "#94a3b8", outline: "none", background: "#f8fafc" }}
              >
                <option value="">Assign a role…</option>
                {ALL_ROLES.filter((r) => !user.roles.includes(r)).map((r) => (
                  <option key={r} value={r}>{r.replace(/_/g, " ")}</option>
                ))}
              </select>
              <button
                onClick={handleAssignRole}
                disabled={!selectedRole || assigning}
                style={{
                  padding: "8px 14px", borderRadius: 9, border: "none",
                  background: !selectedRole || assigning ? "#e2e8f0" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`,
                  color: !selectedRole || assigning ? "#94a3b8" : "#fff",
                  fontSize: 12, fontWeight: 700, cursor: !selectedRole || assigning ? "not-allowed" : "pointer",
                  fontFamily: "inherit", whiteSpace: "nowrap",
                  display: "flex", alignItems: "center", gap: 5,
                }}
              >
                {assigning ? <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 11 }} /> : <i className="fa-solid fa-plus" style={{ fontSize: 11 }} />}
                {assigning ? "Assigning…" : "Assign"}
              </button>
            </div>
            {assignError && <div style={{ marginTop: 8, fontSize: 12, color: "#dc2626", fontWeight: 600 }}>{assignError}</div>}
            {assignSuccess && <div style={{ marginTop: 8, fontSize: 12, color: "#16a34a", fontWeight: 600 }}>{assignSuccess}</div>}
          </DrawerSection>

          {/* KYC Review */}
          {needsDetail && (
            <DrawerSection label="KYC Review">
              {loadingDetail && (
                <div style={{ display: "flex", alignItems: "center", gap: 8, color: "#94a3b8", fontSize: 13, padding: "16px 0" }}>
                  <i className="fa-solid fa-spinner fa-spin" />
                  <span>Loading KYC data…</span>
                </div>
              )}

              {detailError && (
                <div style={{ background: "#fee2e2", borderRadius: 10, padding: "10px 14px", fontSize: 12, color: "#dc2626", fontWeight: 600 }}>{detailError}</div>
              )}

              {detail && !loadingDetail && (
                <>
                  {/* Submitted / reviewed dates */}
                  <div style={{ display: "flex", gap: 12, marginBottom: 16, flexWrap: "wrap" }}>
                    {detail.kyc.submitted_at && (
                      <div style={{ fontSize: 11, color: "#64748b" }}>
                        <span style={{ fontWeight: 700 }}>Submitted: </span>
                        {new Date(detail.kyc.submitted_at).toLocaleString("en-PH", { dateStyle: "medium", timeStyle: "short" })}
                      </div>
                    )}
                    {detail.kyc.reviewed_at && (
                      <div style={{ fontSize: 11, color: "#64748b" }}>
                        <span style={{ fontWeight: 700 }}>Reviewed: </span>
                        {new Date(detail.kyc.reviewed_at).toLocaleString("en-PH", { dateStyle: "medium", timeStyle: "short" })}
                      </div>
                    )}
                  </div>

                  {/* Form data */}
                  {kycData && (
                    <div style={{ background: "#f8fafc", borderRadius: 12, border: "1px solid #e2e8f0", overflow: "hidden", marginBottom: 16 }}>
                      {Object.entries(KYC_FIELD_LABELS).map(([key, label]) => {
                        const val = kycData[key];
                        if (!val) return null;
                        return (
                          <div key={key} style={{ display: "flex", gap: 12, padding: "9px 14px", borderBottom: "1px solid #f1f5f9" }}>
                            <span style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", width: 130, flexShrink: 0 }}>{label}</span>
                            <span style={{ fontSize: 12, fontWeight: 600, color: "#1e293b", flex: 1 }}>{val}</span>
                          </div>
                        );
                      })}
                    </div>
                  )}

                  {/* ID Photo */}
                  {imageUrl && !isPdf && (
                    <div style={{ marginBottom: 16 }}>
                      <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8, marginBottom: 8 }}>Uploaded ID</div>
                      <div style={{ border: "1px solid #e2e8f0", borderRadius: 12, overflow: "hidden", background: "#f8fafc" }}>
                        {!imageLoaded && !imageError && (
                          <div style={{ height: 160, display: "flex", alignItems: "center", justifyContent: "center" }}>
                            <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 20, color: "#cbd5e1" }} />
                          </div>
                        )}
                        {imageError && (
                          <div style={{ height: 100, display: "flex", alignItems: "center", justifyContent: "center", flexDirection: "column", gap: 8 }}>
                            <i className="fa-solid fa-image-slash" style={{ fontSize: 24, color: "#cbd5e1" }} />
                            <span style={{ fontSize: 12, color: "#94a3b8" }}>Could not load image</span>
                          </div>
                        )}
                        <img
                          src={imageUrl}
                          alt="Government ID"
                          onLoad={() => setImageLoaded(true)}
                          onError={() => { setImageError(true); setImageLoaded(true); }}
                          style={{ width: "100%", maxHeight: 260, objectFit: "contain", display: imageLoaded && !imageError ? "block" : "none" }}
                        />
                        {imageLoaded && !imageError && (
                          <div style={{ padding: "8px 12px", borderTop: "1px solid #e2e8f0", display: "flex", justifyContent: "flex-end" }}>
                            <a href={imageUrl} target="_blank" rel="noreferrer" style={{ fontSize: 11, fontWeight: 700, color: GREEN, textDecoration: "none", display: "flex", alignItems: "center", gap: 5 }}>
                              <i className="fa-solid fa-arrow-up-right-from-square" style={{ fontSize: 10 }} />
                              Open full size
                            </a>
                          </div>
                        )}
                      </div>
                    </div>
                  )}

                  {imageUrl && isPdf && (
                    <div style={{ marginBottom: 16 }}>
                      <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8, marginBottom: 8 }}>Uploaded ID</div>
                      <a
                        href={imageUrl}
                        target="_blank"
                        rel="noreferrer"
                        style={{ display: "flex", alignItems: "center", gap: 12, padding: "12px 16px", background: "#f8fafc", border: "1px solid #e2e8f0", borderRadius: 12, textDecoration: "none" }}
                      >
                        <i className="fa-solid fa-file-pdf" style={{ fontSize: 24, color: "#dc2626" }} />
                        <div>
                          <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>View PDF Document</div>
                          <div style={{ fontSize: 11, color: "#94a3b8" }}>Opens in a new tab</div>
                        </div>
                        <i className="fa-solid fa-arrow-up-right-from-square" style={{ marginLeft: "auto", fontSize: 12, color: "#94a3b8" }} />
                      </a>
                    </div>
                  )}

                  {/* Previous reviewer note (non-pending) */}
                  {!isPending && detail.kyc.reviewer_note && (
                    <div style={{ background: "#f8fafc", border: "1px solid #e2e8f0", borderRadius: 12, padding: "12px 14px", marginBottom: 16 }}>
                      <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", marginBottom: 4 }}>REVIEWER NOTE</div>
                      <div style={{ fontSize: 13, color: "#475569" }}>{detail.kyc.reviewer_note}</div>
                    </div>
                  )}

                  {/* Approve / Reject actions (only for pending) */}
                  {isPending && (
                    <>
                      <div style={{ marginBottom: 14 }}>
                        <label style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8, display: "block", marginBottom: 6 }}>
                          Reviewer Note <span style={{ fontWeight: 400, textTransform: "none" }}>(optional)</span>
                        </label>
                        <textarea
                          value={reviewNote}
                          onChange={(e) => setReviewNote(e.target.value)}
                          placeholder="Add a note visible to the user if rejected, or for internal reference..."
                          rows={3}
                          style={{ width: "100%", border: "1.5px solid #e2e8f0", borderRadius: 10, padding: "10px 12px", fontSize: 12, fontFamily: "'Plus Jakarta Sans', sans-serif", outline: "none", resize: "vertical", boxSizing: "border-box", color: "#1e293b" }}
                        />
                      </div>

                      {reviewError && (
                        <div style={{ background: "#fee2e2", borderRadius: 10, padding: "10px 14px", fontSize: 12, color: "#dc2626", fontWeight: 600, marginBottom: 14 }}>{reviewError}</div>
                      )}

                      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
                        <button
                          onClick={() => handleReview("reject")}
                          disabled={reviewing}
                          style={{ padding: "12px", borderRadius: 12, border: "1.5px solid #fecaca", background: reviewing ? "#f8fafc" : "#fff", color: reviewing ? "#94a3b8" : "#dc2626", fontSize: 13, fontWeight: 800, cursor: reviewing ? "not-allowed" : "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 6 }}
                        >
                          {!reviewing && <i className="fa-solid fa-xmark" style={{ fontSize: 12 }} />}
                          {reviewing ? "Processing…" : "Reject"}
                        </button>
                        <button
                          onClick={() => handleReview("approve")}
                          disabled={reviewing}
                          style={{ padding: "12px", borderRadius: 12, border: "none", background: reviewing ? "#e2e8f0" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: reviewing ? "#94a3b8" : "#fff", fontSize: 13, fontWeight: 800, cursor: reviewing ? "not-allowed" : "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 6 }}
                        >
                          {!reviewing && <i className="fa-solid fa-check" style={{ fontSize: 12 }} />}
                          {reviewing ? "Processing…" : "Approve"}
                        </button>
                      </div>
                    </>
                  )}
                </>
              )}
            </DrawerSection>
          )}

          {/* No KYC */}
          {!needsDetail && (
            <DrawerSection label="KYC Review">
              <div style={{ fontSize: 12, color: "#94a3b8", padding: "8px 0" }}>This user has not started identity verification.</div>
            </DrawerSection>
          )}
        </div>
      </div>
    </>
  );
}

function DrawerSection({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div style={{ marginBottom: 24 }}>
      <div style={{ fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1, marginBottom: 10 }}>{label}</div>
      {children}
    </div>
  );
}

function MetaItem({ icon, label, value }: { icon: string; label: string; value: string }) {
  return (
    <div style={{ background: "#f8fafc", border: "1px solid #e2e8f0", borderRadius: 10, padding: "10px 12px" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 6, marginBottom: 3 }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 10, color: "#94a3b8" }} />
        <span style={{ fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.5 }}>{label}</span>
      </div>
      <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>{value}</div>
    </div>
  );
}

// ── Main Page ──────────────────────────────────────────────────────────────────

export default function AdminUsersPage() {
  const [users, setUsers] = useState<AdminUser[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState("");
  const [searchInput, setSearchInput] = useState("");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [selectedUser, setSelectedUser] = useState<AdminUser | null>(null);
  const LIMIT = 20;

  const load = useCallback(() => {
    setLoading(true);
    setError("");
    getAdminUsers({ search, page, limit: LIMIT })
      .then((res) => { setUsers(res.users); setTotal(res.total); })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, [search, page]);

  useEffect(() => { setPage(1); }, [search]);
  useEffect(() => { load(); }, [load]);

  function handleSearch(e: React.FormEvent) {
    e.preventDefault();
    setSearch(searchInput.trim());
  }

  function handleKycUpdated(userId: string, newStatus: string) {
    setUsers((prev) => prev.map((u) => u.id === userId ? { ...u, kyc_status: newStatus } : u));
  }

  function handleRoleAssigned(userId: string, newRole: string) {
    setUsers((prev) => prev.map((u) =>
      u.id === userId && !u.roles.includes(newRole)
        ? { ...u, roles: [...u.roles, newRole] }
        : u
    ));
  }

  const totalPages = Math.ceil(total / LIMIT);

  return (
    <div style={{ padding: "28px 32px", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ marginBottom: 24, display: "flex", alignItems: "flex-start", justifyContent: "space-between" }}>
        <div>
          <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a" }}>Users</div>
          <div style={{ fontSize: 12, color: "#94a3b8", marginTop: 4 }}>{total.toLocaleString()} total registered users</div>
        </div>
        <form onSubmit={handleSearch} style={{ display: "flex", gap: 8 }}>
          <div style={{ display: "flex", alignItems: "center", background: "#fff", border: "1px solid #e2e8f0", borderRadius: 10, padding: "0 12px", gap: 8, height: 38 }}>
            <i className="fa-solid fa-magnifying-glass" style={{ fontSize: 12, color: "#94a3b8" }} />
            <input
              value={searchInput}
              onChange={(e) => setSearchInput(e.target.value)}
              placeholder="Search by email or Byahe ID..."
              style={{ border: "none", outline: "none", fontSize: 13, color: "#0f172a", width: 240, fontFamily: "'Plus Jakarta Sans', sans-serif", background: "transparent" }}
            />
            {searchInput && (
              <button type="button" onClick={() => { setSearchInput(""); setSearch(""); }} style={{ background: "transparent", border: "none", cursor: "pointer", color: "#94a3b8", padding: 0 }}>
                <i className="fa-solid fa-xmark" style={{ fontSize: 12 }} />
              </button>
            )}
          </div>
          <button type="submit" style={{ background: GREEN, color: "#fff", border: "none", borderRadius: 10, padding: "0 16px", height: 38, fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
            Search
          </button>
        </form>
      </div>

      {error && (
        <div style={{ background: "#fee2e2", color: "#991b1b", padding: "10px 16px", borderRadius: 10, marginBottom: 16, fontSize: 13 }}>{error}</div>
      )}

      <div style={{ background: "#fff", borderRadius: 14, border: "1px solid #e2e8f0", overflow: "hidden" }}>
        {loading ? (
          <div style={{ display: "flex", alignItems: "center", justifyContent: "center", height: 200 }}>
            <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 20, color: "#cbd5e1" }} />
          </div>
        ) : users.length === 0 ? (
          <div style={{ padding: "60px 24px", textAlign: "center", color: "#94a3b8", fontSize: 13 }}>
            {search ? `No users matching "${search}"` : "No users yet"}
          </div>
        ) : (
          <>
            <table style={{ width: "100%", borderCollapse: "collapse" }}>
              <thead>
                <tr style={{ background: "#f8fafc" }}>
                  {["User", "Byahe ID", "Roles", "KYC", "Status", "Joined", ""].map((h, i) => (
                    <th key={i} style={{ padding: "10px 20px", textAlign: "left", fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8, borderBottom: "1px solid #f1f5f9" }}>
                      {h}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {users.map((user, i) => (
                  <tr
                    key={user.id}
                    onClick={() => setSelectedUser(user)}
                    style={{ borderBottom: i < users.length - 1 ? "1px solid #f1f5f9" : "none", cursor: "pointer", transition: "background 0.1s" }}
                    onMouseEnter={(e) => (e.currentTarget.style.background = "#fafafa")}
                    onMouseLeave={(e) => (e.currentTarget.style.background = "transparent")}
                  >
                    <td style={{ padding: "14px 20px" }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
                        <div style={{ width: 34, height: 34, borderRadius: "50%", background: GREEN, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 11, fontWeight: 900, color: "#fff", flexShrink: 0 }}>
                          {initials(user.display_name, user.email)}
                        </div>
                        <div>
                          <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{user.display_name || "—"}</div>
                          <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 1 }}>{user.email}</div>
                        </div>
                      </div>
                    </td>
                    <td style={{ padding: "14px 20px" }}>
                      <span style={{ fontFamily: "monospace", fontSize: 12, fontWeight: 700, color: "#334155", background: "#f1f5f9", padding: "3px 8px", borderRadius: 6 }}>
                        {user.byahe_id}
                      </span>
                    </td>
                    <td style={{ padding: "14px 20px" }}>
                      <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                        {user.roles.length === 0 ? <span style={{ fontSize: 11, color: "#cbd5e1" }}>none</span> : user.roles.map((r) => <RoleBadge key={r} role={r} />)}
                      </div>
                    </td>
                    <td style={{ padding: "14px 20px" }}><KycBadge status={user.kyc_status} /></td>
                    <td style={{ padding: "14px 20px" }}>
                      <span style={{ fontSize: 10, fontWeight: 700, padding: "2px 7px", borderRadius: 5, background: user.status === "active" ? "#dcfce7" : "#fee2e2", color: user.status === "active" ? "#166534" : "#991b1b", textTransform: "capitalize" }}>
                        {user.status}
                      </span>
                    </td>
                    <td style={{ padding: "14px 20px", fontSize: 12, color: "#64748b" }}>
                      {new Date(user.created_at).toLocaleDateString("en-PH", { dateStyle: "medium" })}
                    </td>
                    <td style={{ padding: "14px 20px" }}>
                      {user.kyc_status === "pending" && (
                        <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: 11, fontWeight: 700, color: ORANGE, background: "#fff7ed", padding: "3px 10px", borderRadius: 6 }}>
                          <i className="fa-solid fa-clock" style={{ fontSize: 9 }} />
                          Review
                        </span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>

            {totalPages > 1 && (
              <div style={{ padding: "14px 20px", borderTop: "1px solid #f1f5f9", display: "flex", alignItems: "center", justifyContent: "space-between", fontSize: 12, color: "#64748b" }}>
                <span>Showing {(page - 1) * LIMIT + 1}–{Math.min(page * LIMIT, total)} of {total}</span>
                <div style={{ display: "flex", gap: 6 }}>
                  <button onClick={() => setPage((p) => Math.max(1, p - 1))} disabled={page === 1} style={{ padding: "5px 12px", border: "1px solid #e2e8f0", borderRadius: 7, background: "#fff", cursor: page === 1 ? "not-allowed" : "pointer", opacity: page === 1 ? 0.4 : 1, fontSize: 12, fontWeight: 600, color: "#475569" }}>
                    Prev
                  </button>
                  <button onClick={() => setPage((p) => Math.min(totalPages, p + 1))} disabled={page === totalPages} style={{ padding: "5px 12px", border: "1px solid #e2e8f0", borderRadius: 7, background: "#fff", cursor: page === totalPages ? "not-allowed" : "pointer", opacity: page === totalPages ? 0.4 : 1, fontSize: 12, fontWeight: 600, color: "#475569" }}>
                    Next
                  </button>
                </div>
              </div>
            )}
          </>
        )}
      </div>

      {selectedUser && (
        <UserDetailDrawer
          user={selectedUser}
          onClose={() => setSelectedUser(null)}
          onKycUpdated={handleKycUpdated}
          onRoleAssigned={handleRoleAssigned}
        />
      )}
    </div>
  );
}
