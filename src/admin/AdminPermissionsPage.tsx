import { useEffect, useState, useCallback } from "react";
import { getPermissions, grantPermission, revokePermission, Permission, RolePermissions } from "../lib/api";
import { useAuth } from "../lib/AuthContext";

const GREEN = "#0F5C4D";

const ROLES = [
  { name: "customer_service", label: "Customer Service" },
  { name: "admin_executive", label: "Admin Executive" },
  { name: "admin_manager", label: "Admin Manager" },
  { name: "super_admin", label: "Super Admin" },
];

const PERMISSION_GROUPS: Record<string, string[]> = {
  "Users": ["view_users", "manage_users"],
  "KYC": ["view_kyc", "approve_kyc"],
  "Applications": ["view_applications", "approve_applications"],
  "Organizations": ["view_organizations", "manage_organizations"],
  "Reports & Audit": ["view_reports", "view_audit_log"],
  "Permissions": ["manage_permissions"],
};

function Toggle({
  checked,
  disabled,
  loading,
  onChange,
}: {
  checked: boolean;
  disabled: boolean;
  loading: boolean;
  onChange: (next: boolean) => void;
}) {
  return (
    <button
      disabled={disabled || loading}
      onClick={() => onChange(!checked)}
      style={{
        position: "relative",
        display: "inline-flex",
        alignItems: "center",
        width: 40,
        height: 22,
        borderRadius: 11,
        background: loading ? "#cbd5e1" : checked ? GREEN : "#e2e8f0",
        border: "none",
        cursor: disabled ? "not-allowed" : loading ? "wait" : "pointer",
        padding: 0,
        transition: "background 0.2s",
        opacity: disabled ? 0.45 : 1,
        flexShrink: 0,
      }}
    >
      <span
        style={{
          position: "absolute",
          left: checked ? 20 : 2,
          width: 18,
          height: 18,
          borderRadius: "50%",
          background: "#fff",
          boxShadow: "0 1px 3px rgba(0,0,0,0.2)",
          transition: "left 0.2s",
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
        }}
      >
        {loading && (
          <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 8, color: "#94a3b8" }} />
        )}
      </span>
    </button>
  );
}

export default function AdminPermissionsPage() {
  const { user } = useAuth();
  const isSuperAdmin = (user?.roles || []).includes("super_admin");

  const [permissions, setPermissions] = useState<Permission[]>([]);
  const [rolePerms, setRolePerms] = useState<RolePermissions>({});
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [togglingKey, setTogglingKey] = useState<string | null>(null);
  const [toastMsg, setToastMsg] = useState<{ text: string; ok: boolean } | null>(null);

  const load = useCallback(() => {
    setLoading(true);
    setError("");
    getPermissions()
      .then((res) => {
        setPermissions(res.permissions);
        setRolePerms(res.role_permissions);
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  useEffect(() => { load(); }, [load]);

  function showToast(text: string, ok: boolean) {
    setToastMsg({ text, ok });
    setTimeout(() => setToastMsg(null), 3000);
  }

  async function handleToggle(role: string, permission: string, currentlyGranted: boolean) {
    if (!isSuperAdmin) return;
    const key = `${role}:${permission}`;
    setTogglingKey(key);

    const optimistic: RolePermissions = { ...rolePerms };
    if (currentlyGranted) {
      optimistic[role] = (optimistic[role] || []).filter((p) => p !== permission);
    } else {
      optimistic[role] = [...(optimistic[role] || []), permission];
    }
    setRolePerms(optimistic);

    try {
      if (currentlyGranted) {
        await revokePermission({ role_name: role, permission_name: permission });
        showToast(`Revoked ${permission} from ${role}`, true);
      } else {
        await grantPermission({ role_name: role, permission_name: permission });
        showToast(`Granted ${permission} to ${role}`, true);
      }
    } catch (err) {
      setRolePerms((prev) => {
        const revert: RolePermissions = { ...prev };
        if (currentlyGranted) {
          revert[role] = [...(revert[role] || []), permission];
        } else {
          revert[role] = (revert[role] || []).filter((p) => p !== permission);
        }
        return revert;
      });
      showToast(String(err), false);
    } finally {
      setTogglingKey(null);
    }
  }

  const permByName = Object.fromEntries(permissions.map((p) => [p.name, p]));

  return (
    <div style={{ padding: "28px 32px", fontFamily: "'Plus Jakarta Sans', sans-serif", position: "relative" }}>
      {/* Toast */}
      {toastMsg && (
        <div style={{
          position: "fixed", bottom: 28, right: 28, zIndex: 9999,
          background: toastMsg.ok ? "#166534" : "#991b1b",
          color: "#fff", padding: "10px 18px", borderRadius: 10,
          fontSize: 13, fontWeight: 600,
          boxShadow: "0 4px 20px rgba(0,0,0,0.18)",
          display: "flex", alignItems: "center", gap: 8,
          animation: "fadeIn 0.2s ease",
        }}>
          <i className={`fa-solid ${toastMsg.ok ? "fa-circle-check" : "fa-circle-xmark"}`} />
          {toastMsg.text}
        </div>
      )}

      {/* Header */}
      <div style={{ marginBottom: 24 }}>
        <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a" }}>Role Permissions</div>
        <div style={{ fontSize: 12, color: "#94a3b8", marginTop: 4 }}>
          Define which permissions each admin role has. Only super admins can make changes.
        </div>
      </div>

      {!isSuperAdmin && (
        <div style={{ display: "flex", alignItems: "center", gap: 10, background: "#fffbeb", border: "1px solid #fde68a", borderRadius: 10, padding: "10px 16px", marginBottom: 20, fontSize: 13, color: "#92400e" }}>
          <i className="fa-solid fa-eye" style={{ flexShrink: 0 }} />
          <span>You have view-only access. Only super admins can modify permissions.</span>
        </div>
      )}

      {error && (
        <div style={{ background: "#fee2e2", color: "#991b1b", padding: "10px 16px", borderRadius: 10, marginBottom: 16, fontSize: 13 }}>{error}</div>
      )}

      {loading ? (
        <div style={{ display: "flex", alignItems: "center", justifyContent: "center", height: 300 }}>
          <i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 24, color: "#cbd5e1" }} />
        </div>
      ) : (
        <div style={{ background: "#fff", border: "1px solid #e2e8f0", borderRadius: 14, overflow: "hidden" }}>
          {/* Column headers */}
          <div style={{ display: "grid", gridTemplateColumns: `260px repeat(${ROLES.length}, 1fr)`, borderBottom: "2px solid #e2e8f0", background: "#f8fafc" }}>
            <div style={{ padding: "14px 20px", fontSize: 10, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.8 }}>
              Permission
            </div>
            {ROLES.map((role) => (
              <div key={role.name} style={{ padding: "14px 12px", textAlign: "center" }}>
                <div style={{ fontSize: 11, fontWeight: 800, color: "#0f172a" }}>{role.label}</div>
                <div style={{ fontSize: 10, color: "#94a3b8", fontFamily: "monospace", marginTop: 2 }}>{role.name}</div>
              </div>
            ))}
          </div>

          {/* Permission rows grouped */}
          {Object.entries(PERMISSION_GROUPS).map(([groupLabel, permNames], gi) => (
            <div key={groupLabel}>
              {/* Group header */}
              <div style={{
                display: "grid",
                gridTemplateColumns: `260px repeat(${ROLES.length}, 1fr)`,
                background: "#f1f5f9",
                borderTop: gi > 0 ? "2px solid #e2e8f0" : undefined,
              }}>
                <div style={{ padding: "8px 20px", gridColumn: `1 / -1`, fontSize: 10, fontWeight: 800, color: "#64748b", textTransform: "uppercase", letterSpacing: 1 }}>
                  {groupLabel}
                </div>
              </div>

              {permNames.map((permName, pi) => {
                const perm = permByName[permName];
                const isLast = pi === permNames.length - 1;
                return (
                  <div
                    key={permName}
                    style={{
                      display: "grid",
                      gridTemplateColumns: `260px repeat(${ROLES.length}, 1fr)`,
                      borderBottom: isLast ? "none" : "1px solid #f1f5f9",
                    }}
                  >
                    {/* Permission label */}
                    <div style={{ padding: "14px 20px" }}>
                      <div style={{ fontSize: 12, fontWeight: 700, color: "#1e293b" }}>
                        {permName.replace(/_/g, " ").replace(/\b\w/g, (c) => c.toUpperCase())}
                      </div>
                      {perm?.description && (
                        <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2 }}>{perm.description}</div>
                      )}
                    </div>

                    {/* Toggle cells */}
                    {ROLES.map((role) => {
                      const granted = (rolePerms[role.name] || []).includes(permName);
                      const isSuper = role.name === "super_admin";
                      const key = `${role.name}:${permName}`;
                      const isLoading = togglingKey === key;
                      const isDisabled = !isSuperAdmin || isSuper;

                      return (
                        <div
                          key={role.name}
                          style={{
                            display: "flex",
                            alignItems: "center",
                            justifyContent: "center",
                            padding: "14px 12px",
                            background: isSuper ? "rgba(15,92,77,0.03)" : undefined,
                          }}
                        >
                          {isSuper ? (
                            <div title="Super admins always have all permissions">
                              <i className="fa-solid fa-check" style={{ fontSize: 14, color: GREEN }} />
                            </div>
                          ) : (
                            <Toggle
                              checked={granted}
                              disabled={isDisabled}
                              loading={isLoading}
                              onChange={() => handleToggle(role.name, permName, granted)}
                            />
                          )}
                        </div>
                      );
                    })}
                  </div>
                );
              })}
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
