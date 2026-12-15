import { useEffect, useState, useCallback, useRef } from "react";
import {
  Organization, OrgMember,
  getAdminOrgs, createOrg, getOrgDetail, updateOrg, deleteOrg,
  addOrgMember, removeOrgMember, getAdminUsers, AdminUser,
} from "../lib/api";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const TYPE_META: Record<string, { label: string; bg: string; color: string; icon: string }> = {
  lgu:      { label: "LGU",      bg: "#eff6ff", color: "#1d4ed8", icon: "fa-landmark" },
  business: { label: "Business", bg: "#fff7ed", color: "#c2410c", icon: "fa-briefcase" },
  internal: { label: "Internal", bg: "#f0fdf4", color: "#15803d", icon: "fa-shield-halved" },
};

function TypeBadge({ type }: { type: string }) {
  const m = TYPE_META[type] || { label: type, bg: "#f1f5f9", color: "#475569", icon: "fa-circle" };
  return (
    <span style={{ display: "inline-flex", alignItems: "center", gap: 5, background: m.bg, color: m.color, fontSize: 10, fontWeight: 700, padding: "3px 8px", borderRadius: 5, textTransform: "uppercase", letterSpacing: 0.5 }}>
      <i className={`fa-solid ${m.icon}`} style={{ fontSize: 9 }} />
      {m.label}
    </span>
  );
}

// ── Org Card ──────────────────────────────────────────────────────────────────
function OrgCard({ org, onClick }: { org: Organization; onClick: () => void }) {
  const [hovered, setHovered] = useState(false);
  return (
    <button
      onClick={onClick}
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => setHovered(false)}
      style={{
        background: "#fff",
        border: `1px solid ${hovered ? "#cbd5e1" : "#e2e8f0"}`,
        borderRadius: 14,
        padding: "20px",
        textAlign: "left",
        cursor: "pointer",
        transition: "box-shadow 0.15s, border-color 0.15s, transform 0.15s",
        boxShadow: hovered ? "0 4px 16px rgba(0,0,0,0.08)" : "0 1px 3px rgba(0,0,0,0.04)",
        transform: hovered ? "translateY(-1px)" : "none",
        width: "100%",
      }}
    >
      <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", marginBottom: 12 }}>
        <TypeBadge type={org.type} />
        <i className="fa-solid fa-chevron-right" style={{ fontSize: 10, color: "#cbd5e1" }} />
      </div>
      <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 4, lineHeight: 1.3 }}>{org.name}</div>
      {org.region && <div style={{ fontSize: 12, color: "#64748b", marginBottom: 12 }}>{org.region}</div>}
      <div style={{ borderTop: "1px solid #f1f5f9", paddingTop: 12, display: "flex", alignItems: "center", gap: 12 }}>
        <span style={{ display: "flex", alignItems: "center", gap: 5, fontSize: 11, color: "#94a3b8", fontWeight: 600 }}>
          <i className="fa-solid fa-users" style={{ fontSize: 10 }} />
          {org.member_count} {org.member_count === 1 ? "member" : "members"}
        </span>
        <span style={{ fontSize: 11, color: "#cbd5e1" }}>·</span>
        <span style={{ fontSize: 11, color: "#94a3b8" }}>
          {new Date(org.created_at).toLocaleDateString("en-PH", { dateStyle: "medium" })}
        </span>
      </div>
    </button>
  );
}

// ── Create Org Modal ───────────────────────────────────────────────────────────
function CreateOrgModal({ onClose, onCreated }: { onClose: () => void; onCreated: (org: Organization) => void }) {
  const [form, setForm] = useState({ name: "", type: "business", region: "" });
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (!form.name.trim()) return;
    setLoading(true);
    setError("");
    try {
      const { org } = await createOrg({ name: form.name.trim(), type: form.type, region: form.region.trim() || undefined });
      onCreated(org);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Failed to create organization");
    } finally {
      setLoading(false);
    }
  }

  return (
    <>
      <div onClick={onClose} style={{ position: "fixed", inset: 0, background: "rgba(0,0,0,0.35)", zIndex: 200 }} />
      <div style={{ position: "fixed", top: "50%", left: "50%", transform: "translate(-50%,-50%)", zIndex: 201, background: "#fff", borderRadius: 16, padding: "28px 32px", width: 440, boxShadow: "0 20px 60px rgba(0,0,0,0.18)" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 20 }}>
          <div style={{ fontSize: 16, fontWeight: 900, color: "#0f172a" }}>New Organization</div>
          <button onClick={onClose} style={{ background: "transparent", border: "none", cursor: "pointer", color: "#94a3b8", padding: 4 }}>
            <i className="fa-solid fa-xmark" style={{ fontSize: 16 }} />
          </button>
        </div>

        <form onSubmit={handleSubmit} style={{ display: "flex", flexDirection: "column", gap: 14 }}>
          <div>
            <label style={labelStyle}>Organization Name</label>
            <input value={form.name} onChange={e => setForm(f => ({ ...f, name: e.target.value }))} placeholder="e.g. Pinamalayan Tourism Office" required style={inputStyle} />
          </div>
          <div>
            <label style={labelStyle}>Type</label>
            <select value={form.type} onChange={e => setForm(f => ({ ...f, type: e.target.value }))} style={inputStyle}>
              <option value="lgu">LGU — Local Government Unit</option>
              <option value="business">Business — Merchant or Partner</option>
              <option value="internal">Internal — Byahe365 Team</option>
            </select>
          </div>
          <div>
            <label style={labelStyle}>Region / Location <span style={{ color: "#cbd5e1", fontWeight: 500 }}>(optional)</span></label>
            <input value={form.region} onChange={e => setForm(f => ({ ...f, region: e.target.value }))} placeholder="e.g. Pinamalayan, Oriental Mindoro" style={inputStyle} />
          </div>

          {error && <div style={{ background: "#fee2e2", color: "#991b1b", padding: "8px 12px", borderRadius: 8, fontSize: 12 }}>{error}</div>}

          <div style={{ display: "flex", gap: 10, paddingTop: 4 }}>
            <button type="button" onClick={onClose} style={{ flex: 1, height: 40, border: "1px solid #e2e8f0", borderRadius: 10, background: "#fff", color: "#64748b", fontWeight: 700, fontSize: 13, cursor: "pointer", fontFamily: "inherit" }}>Cancel</button>
            <button type="submit" disabled={loading || !form.name.trim()} style={{ flex: 1, height: 40, border: "none", borderRadius: 10, background: GREEN, color: "#fff", fontWeight: 700, fontSize: 13, cursor: loading ? "not-allowed" : "pointer", fontFamily: "inherit", opacity: loading ? 0.7 : 1 }}>
              {loading ? "Creating…" : "Create Organization"}
            </button>
          </div>
        </form>
      </div>
    </>
  );
}

// ── Add Member Panel ───────────────────────────────────────────────────────────
function AddMemberPanel({ orgId, onAdded, onCancel }: { orgId: string; onAdded: () => void; onCancel: () => void }) {
  const [query, setQuery] = useState("");
  const [results, setResults] = useState<AdminUser[]>([]);
  const [searching, setSearching] = useState(false);
  const [selected, setSelected] = useState<AdminUser | null>(null);
  const [role, setRole] = useState("member");
  const [adding, setAdding] = useState(false);
  const [error, setError] = useState("");
  const debounceRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    if (!query.trim() || query.length < 2) { setResults([]); return; }
    if (debounceRef.current) clearTimeout(debounceRef.current);
    debounceRef.current = setTimeout(async () => {
      setSearching(true);
      try {
        const { users } = await getAdminUsers({ search: query.trim(), limit: 6 });
        setResults(users);
      } catch { setResults([]); }
      finally { setSearching(false); }
    }, 300);
  }, [query]);

  async function handleAdd() {
    if (!selected) return;
    setAdding(true);
    setError("");
    try {
      await addOrgMember({ org_id: orgId, user_id: selected.id, role_within_org: role.trim() || "member" });
      onAdded();
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Failed to add member");
    } finally {
      setAdding(false);
    }
  }

  return (
    <div style={{ background: "#f8fafc", border: "1px solid #e2e8f0", borderRadius: 12, padding: 16 }}>
      <div style={{ fontSize: 11, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.8, marginBottom: 12 }}>Add Member</div>

      {selected ? (
        <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", background: "#fff", border: "1px solid #e2e8f0", borderRadius: 9, padding: "10px 12px" }}>
            <div>
              <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{selected.display_name || selected.email}</div>
              <div style={{ fontSize: 11, color: "#64748b", fontFamily: "monospace" }}>{selected.byahe_id}</div>
            </div>
            <button onClick={() => setSelected(null)} style={{ background: "transparent", border: "none", cursor: "pointer", color: "#94a3b8" }}>
              <i className="fa-solid fa-xmark" />
            </button>
          </div>
          <div>
            <label style={labelStyle}>Role within org</label>
            <input value={role} onChange={e => setRole(e.target.value)} placeholder="member" style={{ ...inputStyle, fontSize: 12, height: 34 }} />
          </div>
          {error && <div style={{ background: "#fee2e2", color: "#991b1b", padding: "7px 10px", borderRadius: 7, fontSize: 12 }}>{error}</div>}
          <div style={{ display: "flex", gap: 8 }}>
            <button onClick={onCancel} style={{ flex: 1, height: 34, border: "1px solid #e2e8f0", borderRadius: 8, background: "#fff", color: "#64748b", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>Cancel</button>
            <button onClick={handleAdd} disabled={adding} style={{ flex: 2, height: 34, border: "none", borderRadius: 8, background: GREEN, color: "#fff", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", opacity: adding ? 0.7 : 1 }}>
              {adding ? "Adding…" : "Add to Organization"}
            </button>
          </div>
        </div>
      ) : (
        <div style={{ position: "relative" }}>
          <div style={{ display: "flex", alignItems: "center", background: "#fff", border: "1px solid #e2e8f0", borderRadius: 9, padding: "0 12px", gap: 8, height: 36 }}>
            <i className={`fa-solid ${searching ? "fa-spinner fa-spin" : "fa-magnifying-glass"}`} style={{ fontSize: 11, color: "#94a3b8" }} />
            <input value={query} onChange={e => setQuery(e.target.value)} placeholder="Search by name or Byahe ID…" style={{ border: "none", outline: "none", fontSize: 12, color: "#0f172a", width: "100%", fontFamily: "inherit", background: "transparent" }} />
            {query && <button onClick={() => { setQuery(""); setResults([]); }} style={{ background: "transparent", border: "none", cursor: "pointer", color: "#94a3b8", padding: 0 }}><i className="fa-solid fa-xmark" style={{ fontSize: 11 }} /></button>}
          </div>
          {results.length > 0 && (
            <div style={{ position: "absolute", top: "100%", left: 0, right: 0, background: "#fff", border: "1px solid #e2e8f0", borderRadius: 10, boxShadow: "0 8px 24px rgba(0,0,0,0.1)", zIndex: 10, marginTop: 4, overflow: "hidden" }}>
              {results.map(u => (
                <button key={u.id} onClick={() => { setSelected(u); setQuery(""); setResults([]); }}
                  style={{ display: "flex", alignItems: "center", gap: 10, width: "100%", padding: "9px 12px", border: "none", background: "transparent", cursor: "pointer", textAlign: "left", borderBottom: "1px solid #f1f5f9" }}
                  onMouseEnter={e => (e.currentTarget.style.background = "#f8fafc")}
                  onMouseLeave={e => (e.currentTarget.style.background = "transparent")}
                >
                  <div style={{ width: 30, height: 30, borderRadius: "50%", background: GREEN, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 11, fontWeight: 900, color: "#fff", flexShrink: 0 }}>
                    {(u.display_name || u.email).slice(0, 1).toUpperCase()}
                  </div>
                  <div>
                    <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>{u.display_name || u.email}</div>
                    <div style={{ fontSize: 10, color: "#64748b", fontFamily: "monospace" }}>{u.byahe_id}</div>
                  </div>
                </button>
              ))}
            </div>
          )}
          <div style={{ display: "flex", justifyContent: "flex-end", marginTop: 8 }}>
            <button onClick={onCancel} style={{ padding: "5px 12px", border: "none", background: "transparent", color: "#94a3b8", fontSize: 12, cursor: "pointer", fontFamily: "inherit" }}>Cancel</button>
          </div>
        </div>
      )}
    </div>
  );
}

// ── Org Detail Drawer ──────────────────────────────────────────────────────────
function OrgDrawer({ orgId, onClose, onDeleted, onUpdated }: { orgId: string; onClose: () => void; onDeleted: () => void; onUpdated: (org: Organization) => void }) {
  const [detail, setDetail] = useState<{ org: Organization; members: OrgMember[] } | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [editing, setEditing] = useState(false);
  const [editForm, setEditForm] = useState({ name: "", type: "business", region: "" });
  const [editLoading, setEditLoading] = useState(false);
  const [editError, setEditError] = useState("");
  const [showAddMember, setShowAddMember] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [deleteLoading, setDeleteLoading] = useState(false);
  const [removingId, setRemovingId] = useState<string | null>(null);

  const load = useCallback(() => {
    setLoading(true);
    setError("");
    getOrgDetail(orgId)
      .then(d => { setDetail(d); setEditForm({ name: d.org.name, type: d.org.type, region: d.org.region || "" }); })
      .catch(e => setError(e.message))
      .finally(() => setLoading(false));
  }, [orgId]);

  useEffect(() => { load(); }, [load]);

  async function handleEdit(e: React.FormEvent) {
    e.preventDefault();
    setEditLoading(true);
    setEditError("");
    try {
      const { org } = await updateOrg({ org_id: orgId, name: editForm.name.trim(), type: editForm.type, region: editForm.region.trim() || undefined });
      setDetail(d => d ? { ...d, org } : null);
      onUpdated(org);
      setEditing(false);
    } catch (e: unknown) {
      setEditError(e instanceof Error ? e.message : "Failed to update");
    } finally {
      setEditLoading(false);
    }
  }

  async function handleDelete() {
    setDeleteLoading(true);
    try {
      await deleteOrg(orgId);
      onDeleted();
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Failed to delete");
      setDeleteLoading(false);
      setConfirmDelete(false);
    }
  }

  async function handleRemoveMember(userId: string) {
    setRemovingId(userId);
    try {
      await removeOrgMember({ org_id: orgId, user_id: userId });
      setDetail(d => d ? { ...d, members: d.members.filter(m => m.user_id !== userId), org: { ...d.org, member_count: d.org.member_count - 1 } } : null);
    } catch { /* ignore */ }
    finally { setRemovingId(null); }
  }

  return (
    <>
      <div onClick={onClose} style={{ position: "fixed", inset: 0, background: "rgba(0,0,0,0.25)", zIndex: 109 }} />
      <div style={{ position: "fixed", top: 64, right: 0, bottom: 0, width: 480, background: "#fff", zIndex: 110, boxShadow: "-4px 0 28px rgba(0,0,0,0.10)", display: "flex", flexDirection: "column", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        {/* Drawer header */}
        <div style={{ padding: "20px 24px 0", flexShrink: 0 }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 16 }}>
            <button onClick={onClose} style={{ background: "#f1f5f9", border: "none", borderRadius: 8, width: 32, height: 32, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center", color: "#64748b" }}>
              <i className="fa-solid fa-xmark" style={{ fontSize: 13 }} />
            </button>
            <div style={{ display: "flex", gap: 8 }}>
              {!editing && !confirmDelete && (
                <>
                  <button onClick={() => setEditing(true)} style={{ height: 32, padding: "0 12px", border: "1px solid #e2e8f0", borderRadius: 8, background: "#fff", color: "#475569", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", gap: 5 }}>
                    <i className="fa-solid fa-pen" style={{ fontSize: 10 }} /> Edit
                  </button>
                  <button onClick={() => setConfirmDelete(true)} style={{ height: 32, padding: "0 12px", border: "none", borderRadius: 8, background: "#fee2e2", color: "#b91c1c", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", gap: 5 }}>
                    <i className="fa-solid fa-trash" style={{ fontSize: 10 }} /> Delete
                  </button>
                </>
              )}
            </div>
          </div>

          {loading ? (
            <div style={{ paddingBottom: 20, color: "#94a3b8", fontSize: 13 }}>Loading…</div>
          ) : error ? (
            <div style={{ background: "#fee2e2", color: "#991b1b", padding: "10px 12px", borderRadius: 9, fontSize: 12, marginBottom: 16 }}>{error}</div>
          ) : detail ? (
            <>
              {editing ? (
                <form onSubmit={handleEdit} style={{ display: "flex", flexDirection: "column", gap: 12, paddingBottom: 20 }}>
                  <div>
                    <label style={labelStyle}>Name</label>
                    <input value={editForm.name} onChange={e => setEditForm(f => ({ ...f, name: e.target.value }))} required style={inputStyle} />
                  </div>
                  <div>
                    <label style={labelStyle}>Type</label>
                    <select value={editForm.type} onChange={e => setEditForm(f => ({ ...f, type: e.target.value }))} style={inputStyle}>
                      <option value="lgu">LGU</option>
                      <option value="business">Business</option>
                      <option value="internal">Internal</option>
                    </select>
                  </div>
                  <div>
                    <label style={labelStyle}>Region</label>
                    <input value={editForm.region} onChange={e => setEditForm(f => ({ ...f, region: e.target.value }))} placeholder="Optional" style={inputStyle} />
                  </div>
                  {editError && <div style={{ background: "#fee2e2", color: "#991b1b", padding: "7px 10px", borderRadius: 7, fontSize: 12 }}>{editError}</div>}
                  <div style={{ display: "flex", gap: 8 }}>
                    <button type="button" onClick={() => setEditing(false)} style={{ flex: 1, height: 38, border: "1px solid #e2e8f0", borderRadius: 9, background: "#fff", color: "#64748b", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>Cancel</button>
                    <button type="submit" disabled={editLoading} style={{ flex: 2, height: 38, border: "none", borderRadius: 9, background: GREEN, color: "#fff", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", opacity: editLoading ? 0.7 : 1 }}>
                      {editLoading ? "Saving…" : "Save Changes"}
                    </button>
                  </div>
                </form>
              ) : confirmDelete ? (
                <div style={{ background: "#fff7f7", border: "1px solid #fecaca", borderRadius: 12, padding: "16px", marginBottom: 20 }}>
                  <div style={{ fontSize: 13, fontWeight: 700, color: "#991b1b", marginBottom: 6 }}>Delete this organization?</div>
                  <div style={{ fontSize: 12, color: "#64748b", marginBottom: 14 }}>
                    This will permanently delete <strong>{detail.org.name}</strong> and remove all {detail.members.length} member{detail.members.length !== 1 ? "s" : ""}. This cannot be undone.
                  </div>
                  <div style={{ display: "flex", gap: 8 }}>
                    <button onClick={() => setConfirmDelete(false)} style={{ flex: 1, height: 36, border: "1px solid #e2e8f0", borderRadius: 8, background: "#fff", color: "#64748b", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>Cancel</button>
                    <button onClick={handleDelete} disabled={deleteLoading} style={{ flex: 1, height: 36, border: "none", borderRadius: 8, background: "#dc2626", color: "#fff", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", opacity: deleteLoading ? 0.7 : 1 }}>
                      {deleteLoading ? "Deleting…" : "Yes, Delete"}
                    </button>
                  </div>
                </div>
              ) : (
                <div style={{ paddingBottom: 20 }}>
                  <div style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", marginBottom: 6 }}>{detail.org.name}</div>
                  <div style={{ display: "flex", alignItems: "center", gap: 10, flexWrap: "wrap" }}>
                    <TypeBadge type={detail.org.type} />
                    {detail.org.region && <span style={{ fontSize: 12, color: "#64748b" }}>{detail.org.region}</span>}
                    <span style={{ fontSize: 11, color: "#94a3b8" }}>Created {new Date(detail.org.created_at).toLocaleDateString("en-PH", { dateStyle: "medium" })}</span>
                  </div>
                </div>
              )}
            </>
          ) : null}
          <div style={{ borderBottom: "1px solid #f1f5f9" }} />
        </div>

        {/* Members */}
        {detail && !loading && !error && (
          <div style={{ flex: 1, overflowY: "auto", padding: "16px 24px 24px" }}>
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 12 }}>
              <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8 }}>
                Members ({detail.members.length})
              </div>
              {!showAddMember && !editing && !confirmDelete && (
                <button onClick={() => setShowAddMember(true)} style={{ height: 28, padding: "0 12px", border: `1px solid ${GREEN}`, borderRadius: 7, background: "#fff", color: GREEN, fontSize: 11, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", gap: 5 }}>
                  <i className="fa-solid fa-plus" style={{ fontSize: 9 }} /> Add Member
                </button>
              )}
            </div>

            {showAddMember && (
              <div style={{ marginBottom: 16 }}>
                <AddMemberPanel
                  orgId={orgId}
                  onAdded={() => { setShowAddMember(false); load(); }}
                  onCancel={() => setShowAddMember(false)}
                />
              </div>
            )}

            {detail.members.length === 0 ? (
              <div style={{ textAlign: "center", padding: "32px 0", color: "#94a3b8", fontSize: 13 }}>
                <i className="fa-solid fa-users" style={{ fontSize: 24, display: "block", marginBottom: 8, opacity: 0.3 }} />
                No members yet
              </div>
            ) : (
              <div style={{ display: "flex", flexDirection: "column", gap: 1 }}>
                {detail.members.map(member => (
                  <div key={member.user_id} style={{ display: "flex", alignItems: "center", gap: 12, padding: "10px 12px", borderRadius: 9, background: "#fafafa", marginBottom: 3 }}>
                    <div style={{ width: 34, height: 34, borderRadius: "50%", background: GREEN, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 12, fontWeight: 900, color: "#fff", flexShrink: 0 }}>
                      {(member.display_name || member.email || "?").slice(0, 1).toUpperCase()}
                    </div>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>{member.display_name || member.email || "Unknown"}</div>
                      <div style={{ display: "flex", alignItems: "center", gap: 8, marginTop: 1 }}>
                        {member.byahe_id && <span style={{ fontFamily: "monospace", fontSize: 10, color: "#64748b", background: "#f1f5f9", padding: "1px 5px", borderRadius: 4 }}>{member.byahe_id}</span>}
                        <span style={{ fontSize: 10, color: ORANGE, fontWeight: 700, textTransform: "capitalize" }}>{member.role_within_org}</span>
                      </div>
                    </div>
                    <button
                      onClick={() => handleRemoveMember(member.user_id)}
                      disabled={removingId === member.user_id}
                      title="Remove from organization"
                      style={{ width: 28, height: 28, border: "1px solid #fecaca", borderRadius: 7, background: "#fff", color: "#ef4444", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0, opacity: removingId === member.user_id ? 0.5 : 1 }}
                    >
                      {removingId === member.user_id ? <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 10 }} /> : <i className="fa-solid fa-user-minus" style={{ fontSize: 10 }} />}
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>
        )}
      </div>
    </>
  );
}

// ── Shared styles ──────────────────────────────────────────────────────────────
const labelStyle: React.CSSProperties = { display: "block", fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8, marginBottom: 5 };
const inputStyle: React.CSSProperties = { width: "100%", height: 38, border: "1px solid #e2e8f0", borderRadius: 9, padding: "0 12px", fontSize: 13, fontFamily: "'Plus Jakarta Sans', sans-serif", color: "#0f172a", background: "#fff", outline: "none", boxSizing: "border-box" };

// ── Main Page ─────────────────────────────────────────────────────────────────
export default function AdminOrgsPage() {
  const [orgs, setOrgs] = useState<Organization[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [searchInput, setSearchInput] = useState("");
  const [search, setSearch] = useState("");
  const [typeFilter, setTypeFilter] = useState("");
  const [page, setPage] = useState(1);
  const [selectedOrgId, setSelectedOrgId] = useState<string | null>(null);
  const [showCreate, setShowCreate] = useState(false);

  const LIMIT = 20;

  const load = useCallback(() => {
    setLoading(true);
    setError("");
    getAdminOrgs({ search: search || undefined, type: typeFilter || undefined, page, limit: LIMIT })
      .then(res => { setOrgs(res.orgs); setTotal(res.total); })
      .catch(e => setError(e.message))
      .finally(() => setLoading(false));
  }, [search, typeFilter, page]);

  useEffect(() => { setPage(1); }, [search, typeFilter]);
  useEffect(() => { load(); }, [load]);

  function handleSearch(e: React.FormEvent) {
    e.preventDefault();
    setSearch(searchInput.trim());
  }

  const totalPages = Math.ceil(total / LIMIT);

  return (
    <div style={{ padding: "28px 32px", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", marginBottom: 20, flexWrap: "wrap", gap: 12 }}>
        <div>
          <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a" }}>Organizations</div>
          <div style={{ fontSize: 12, color: "#94a3b8", marginTop: 4 }}>{total} organization{total !== 1 ? "s" : ""}</div>
        </div>
        <button
          onClick={() => setShowCreate(true)}
          style={{ height: 40, padding: "0 18px", border: "none", borderRadius: 10, background: GREEN, color: "#fff", fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", gap: 7 }}
        >
          <i className="fa-solid fa-plus" style={{ fontSize: 11 }} />
          New Organization
        </button>
      </div>

      {/* Filters */}
      <div style={{ display: "flex", gap: 10, marginBottom: 24, flexWrap: "wrap", alignItems: "center" }}>
        <form onSubmit={handleSearch} style={{ display: "flex", alignItems: "center", background: "#fff", border: "1px solid #e2e8f0", borderRadius: 10, padding: "0 12px", gap: 7, height: 38 }}>
          <i className="fa-solid fa-magnifying-glass" style={{ fontSize: 11, color: "#94a3b8" }} />
          <input value={searchInput} onChange={e => setSearchInput(e.target.value)} placeholder="Search organizations…" style={{ border: "none", outline: "none", fontSize: 13, color: "#0f172a", width: 200, fontFamily: "inherit", background: "transparent" }} />
          {searchInput && <button type="button" onClick={() => { setSearchInput(""); setSearch(""); }} style={{ background: "transparent", border: "none", cursor: "pointer", color: "#94a3b8", padding: 0 }}><i className="fa-solid fa-xmark" style={{ fontSize: 11 }} /></button>}
        </form>

        {(["", "lgu", "business", "internal"] as const).map(t => (
          <button
            key={t}
            onClick={() => setTypeFilter(t)}
            style={{ height: 38, padding: "0 14px", border: `1px solid ${typeFilter === t ? GREEN : "#e2e8f0"}`, borderRadius: 10, background: typeFilter === t ? GREEN : "#fff", color: typeFilter === t ? "#fff" : "#475569", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", transition: "all 0.15s" }}
          >
            {t === "" ? "All" : TYPE_META[t]?.label || t}
          </button>
        ))}
      </div>

      {error && <div style={{ background: "#fee2e2", color: "#991b1b", padding: "10px 16px", borderRadius: 10, marginBottom: 16, fontSize: 13 }}>{error}</div>}

      {/* Grid */}
      {loading ? (
        <div style={{ display: "flex", alignItems: "center", justifyContent: "center", height: 200 }}>
          <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 24, color: "#cbd5e1" }} />
        </div>
      ) : orgs.length === 0 ? (
        <div style={{ textAlign: "center", padding: "80px 0" }}>
          <i className="fa-solid fa-building" style={{ fontSize: 36, color: "#e2e8f0", display: "block", marginBottom: 12 }} />
          <div style={{ fontSize: 14, color: "#94a3b8", fontWeight: 600 }}>No organizations found</div>
          {(search || typeFilter) && <div style={{ fontSize: 12, color: "#cbd5e1", marginTop: 4 }}>Try clearing the filters</div>}
        </div>
      ) : (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(280px, 1fr))", gap: 16 }}>
          {orgs.map(org => (
            <OrgCard key={org.id} org={org} onClick={() => setSelectedOrgId(org.id)} />
          ))}
        </div>
      )}

      {/* Pagination */}
      {totalPages > 1 && (
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginTop: 24, fontSize: 12, color: "#64748b" }}>
          <span>Showing {(page - 1) * LIMIT + 1}–{Math.min(page * LIMIT, total)} of {total}</span>
          <div style={{ display: "flex", gap: 6 }}>
            <button onClick={() => setPage(p => Math.max(1, p - 1))} disabled={page === 1} style={{ padding: "5px 12px", border: "1px solid #e2e8f0", borderRadius: 7, background: "#fff", cursor: page === 1 ? "not-allowed" : "pointer", opacity: page === 1 ? 0.4 : 1, fontSize: 12, fontWeight: 600, color: "#475569" }}>Prev</button>
            <span style={{ padding: "5px 10px", fontSize: 12, color: "#94a3b8" }}>{page} / {totalPages}</span>
            <button onClick={() => setPage(p => Math.min(totalPages, p + 1))} disabled={page === totalPages} style={{ padding: "5px 12px", border: "1px solid #e2e8f0", borderRadius: 7, background: "#fff", cursor: page === totalPages ? "not-allowed" : "pointer", opacity: page === totalPages ? 0.4 : 1, fontSize: 12, fontWeight: 600, color: "#475569" }}>Next</button>
          </div>
        </div>
      )}

      {/* Modals & drawer */}
      {showCreate && (
        <CreateOrgModal
          onClose={() => setShowCreate(false)}
          onCreated={org => { setShowCreate(false); setOrgs(prev => [org, ...prev]); setTotal(t => t + 1); }}
        />
      )}

      {selectedOrgId && (
        <OrgDrawer
          orgId={selectedOrgId}
          onClose={() => setSelectedOrgId(null)}
          onDeleted={() => { setSelectedOrgId(null); setOrgs(prev => prev.filter(o => o.id !== selectedOrgId)); setTotal(t => t - 1); }}
          onUpdated={updated => setOrgs(prev => prev.map(o => o.id === updated.id ? { ...o, ...updated } : o))}
        />
      )}
    </div>
  );
}
