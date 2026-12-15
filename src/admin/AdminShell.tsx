import { ReactNode, useState } from "react";
import { useNavigate, useLocation } from "../lib/router";
import { useAuth } from "../lib/AuthContext";
import { getUserInitials } from "../lib/auth";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";
const SIDEBAR_BG = "#0f172a";

const NAV_ITEMS = [
  { icon: "fa-gauge", label: "Dashboard", path: "/admin" },
  { icon: "fa-file-circle-check", label: "Applications", path: "/admin/applications" },
  { icon: "fa-users", label: "Users", path: "/admin/users" },
  { icon: "fa-building", label: "Organizations", path: "/admin/orgs" },
  { icon: "fa-scroll", label: "Audit Log", path: "/admin/audit" },
  { icon: "fa-shield-halved", label: "Permissions", path: "/admin/permissions" },
];

const FOOD_OPS_ITEMS = [
  { icon: "fa-circle-dot", label: "Live Orders", path: "/admin/orders-live" },
  { icon: "fa-person-biking", label: "Riders", path: "/admin/riders" },
  { icon: "fa-route", label: "Assignments", path: "/admin/assignments" },
];

const SUPER_ADMIN_ITEMS = [
  { icon: "fa-diagram-project", label: "Architecture", path: "/admin/architecture" },
  { icon: "fa-display", label: "Presentation", path: "/admin/presentation" },
];

export default function AdminShell({ children }: { children: ReactNode }) {
  const { user, logout } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [collapsed, setCollapsed] = useState(false);

  const initials = getUserInitials(user?.display_name || user?.email || "A");
  const adminRole = (user?.roles || []).find((r) =>
    ["super_admin", "admin_manager", "admin_executive"].includes(r)
  );
  const isSuperAdmin = (user?.roles || []).includes("super_admin");

  const roleBadge: Record<string, string> = {
    super_admin: "Super Admin",
    admin_manager: "Admin Manager",
    admin_executive: "Admin Executive",
  };

  return (
    <div
      style={{
        position: "fixed",
        inset: 0,
        display: "flex",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
        background: "#f8fafc",
      }}
    >
      {/* Sidebar */}
      <nav
        style={{
          width: collapsed ? 64 : 240,
          flexShrink: 0,
          background: SIDEBAR_BG,
          display: "flex",
          flexDirection: "column",
          transition: "width 0.2s ease",
          overflow: "hidden",
          borderRight: "1px solid rgba(255,255,255,0.06)",
        }}
      >
        {/* Logo row */}
        <div
          style={{
            height: 64,
            display: "flex",
            alignItems: "center",
            padding: collapsed ? "0 16px" : "0 20px",
            gap: 10,
            borderBottom: "1px solid rgba(255,255,255,0.06)",
            flexShrink: 0,
          }}
        >
          <img
            src="/icons/ByaheOfficialLogo.svg"
            alt="Byahe365"
            style={{ width: 30, height: 30, flexShrink: 0, objectFit: "contain" }}
          />
          {!collapsed && (
            <div>
              <div style={{ fontWeight: 900, fontSize: 16, color: "#fff", lineHeight: 1 }}>
                Byahe<span style={{ color: ORANGE }}>365</span>
              </div>
              <div style={{ fontSize: 10, color: "rgba(255,255,255,0.35)", fontWeight: 600, letterSpacing: 1, textTransform: "uppercase", marginTop: 2 }}>
                Admin Panel
              </div>
            </div>
          )}
          <button
            onClick={() => setCollapsed(!collapsed)}
            style={{
              marginLeft: "auto",
              background: "transparent",
              border: "none",
              cursor: "pointer",
              color: "rgba(255,255,255,0.35)",
              padding: 4,
              display: "flex",
              alignItems: "center",
              flexShrink: 0,
            }}
          >
            <i className={`fa-solid ${collapsed ? "fa-chevron-right" : "fa-chevron-left"}`} style={{ fontSize: 11 }} />
          </button>
        </div>

        {/* Nav */}
        <div style={{ flex: 1, padding: "16px 8px", overflowY: "auto" }}>
          {!collapsed && (
            <div style={{ fontSize: 9, fontWeight: 700, letterSpacing: 1.5, color: "rgba(255,255,255,0.2)", textTransform: "uppercase", padding: "0 8px 10px" }}>
              Navigation
            </div>
          )}
          {NAV_ITEMS.map((item) => {
            const active = item.path === "/admin"
              ? location.pathname === "/admin"
              : location.pathname.startsWith(item.path);
            return (
              <button
                key={item.path}
                onClick={() => navigate(item.path)}
                title={collapsed ? item.label : undefined}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 10,
                  width: "100%",
                  padding: collapsed ? "10px 0" : "9px 12px",
                  justifyContent: collapsed ? "center" : "flex-start",
                  borderRadius: 8,
                  border: "none",
                  cursor: "pointer",
                  background: active ? `${GREEN}cc` : "transparent",
                  marginBottom: 2,
                  transition: "background 0.15s",
                }}
              >
                <i
                  className={`fa-solid ${item.icon}`}
                  style={{
                    fontSize: 14,
                    color: active ? "#fff" : "rgba(255,255,255,0.45)",
                    flexShrink: 0,
                  }}
                />
                {!collapsed && (
                  <span style={{ fontSize: 13, fontWeight: active ? 700 : 500, color: active ? "#fff" : "rgba(255,255,255,0.55)", whiteSpace: "nowrap" }}>
                    {item.label}
                  </span>
                )}
              </button>
            );
          })}

          {/* Food Ops section */}
          <div style={{ marginTop: 12, borderTop: "1px solid rgba(255,255,255,0.06)", paddingTop: 12 }}>
            {!collapsed && (
              <div style={{ fontSize: 9, fontWeight: 700, letterSpacing: 1.5, color: "rgba(255,255,255,0.2)", textTransform: "uppercase", padding: "0 8px 8px" }}>
                Food Ops
              </div>
            )}
            {FOOD_OPS_ITEMS.map((item) => {
              const active = location.pathname.startsWith(item.path);
              return (
                <button
                  key={item.path}
                  onClick={() => navigate(item.path)}
                  title={collapsed ? item.label : undefined}
                  style={{ display: "flex", alignItems: "center", gap: 10, width: "100%", padding: collapsed ? "10px 0" : "9px 12px", justifyContent: collapsed ? "center" : "flex-start", borderRadius: 8, border: "none", cursor: "pointer", background: active ? `${ORANGE}30` : "transparent", marginBottom: 2, transition: "background 0.15s" }}
                >
                  <i className={`fa-solid ${item.icon}`} style={{ fontSize: 14, color: active ? ORANGE : "rgba(255,255,255,0.4)", flexShrink: 0 }} />
                  {!collapsed && (
                    <span style={{ fontSize: 13, fontWeight: active ? 700 : 500, color: active ? ORANGE : "rgba(255,255,255,0.45)", whiteSpace: "nowrap" }}>
                      {item.label}
                    </span>
                  )}
                </button>
              );
            })}
          </div>

          {/* Back to app */}
          <div style={{ marginTop: 16, borderTop: "1px solid rgba(255,255,255,0.06)", paddingTop: 16 }}>
            {isSuperAdmin && (
              <>
                {!collapsed && (
                  <div style={{ fontSize: 9, fontWeight: 700, letterSpacing: 1.5, color: "rgba(255,255,255,0.2)", textTransform: "uppercase", padding: "0 8px 8px" }}>
                    Super Admin
                  </div>
                )}
                {SUPER_ADMIN_ITEMS.map((item) => {
                  const active = location.pathname.startsWith(item.path);
                  return (
                    <button
                      key={item.path}
                      onClick={() => navigate(item.path)}
                      title={collapsed ? item.label : undefined}
                      style={{ display: "flex", alignItems: "center", gap: 10, width: "100%", padding: collapsed ? "10px 0" : "9px 12px", justifyContent: collapsed ? "center" : "flex-start", borderRadius: 8, border: "none", cursor: "pointer", background: active ? "rgba(99,102,241,0.35)" : "transparent", marginBottom: 2, transition: "background 0.15s" }}
                    >
                      <i className={`fa-solid ${item.icon}`} style={{ fontSize: 14, color: active ? "#a78bfa" : "rgba(255,255,255,0.35)", flexShrink: 0 }} />
                      {!collapsed && (
                        <span style={{ fontSize: 13, fontWeight: active ? 700 : 500, color: active ? "#a78bfa" : "rgba(255,255,255,0.4)", whiteSpace: "nowrap" }}>
                          {item.label}
                        </span>
                      )}
                    </button>
                  );
                })}
                <div style={{ height: 1, background: "rgba(255,255,255,0.06)", margin: "10px 0" }} />
              </>
            )}
            <button
              onClick={() => navigate("/home")}
              title={collapsed ? "Back to App" : undefined}
              style={{ display: "flex", alignItems: "center", gap: 10, width: "100%", padding: collapsed ? "10px 0" : "9px 12px", justifyContent: collapsed ? "center" : "flex-start", borderRadius: 8, border: "none", cursor: "pointer", background: "transparent", marginBottom: 2 }}
            >
              <i className="fa-solid fa-arrow-left" style={{ fontSize: 13, color: "rgba(255,255,255,0.3)", flexShrink: 0 }} />
              {!collapsed && (
                <span style={{ fontSize: 12, fontWeight: 500, color: "rgba(255,255,255,0.3)" }}>
                  Back to App
                </span>
              )}
            </button>
          </div>
        </div>

        {/* User footer */}
        <div
          style={{
            padding: collapsed ? "16px 8px" : "16px",
            borderTop: "1px solid rgba(255,255,255,0.06)",
            flexShrink: 0,
          }}
        >
          {collapsed ? (
            <div style={{ display: "flex", justifyContent: "center" }}>
              <div
                style={{
                  width: 34,
                  height: 34,
                  borderRadius: "50%",
                  background: GREEN,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  fontSize: 12,
                  fontWeight: 900,
                  color: "#fff",
                }}
              >
                {initials}
              </div>
            </div>
          ) : (
            <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
              <div
                style={{
                  width: 36,
                  height: 36,
                  borderRadius: "50%",
                  background: GREEN,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  fontSize: 12,
                  fontWeight: 900,
                  color: "#fff",
                  flexShrink: 0,
                }}
              >
                {initials}
              </div>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: 12, fontWeight: 700, color: "#fff", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                  {user?.display_name || user?.email}
                </div>
                <div style={{ fontSize: 10, color: ORANGE, fontWeight: 600, marginTop: 1 }}>
                  {adminRole ? roleBadge[adminRole] : "Admin"}
                </div>
              </div>
              <button
                onClick={() => { logout(); navigate("/login"); }}
                title="Sign out"
                style={{ background: "transparent", border: "none", cursor: "pointer", color: "rgba(255,255,255,0.3)", padding: 4 }}
              >
                <i className="fa-solid fa-right-from-bracket" style={{ fontSize: 13 }} />
              </button>
            </div>
          )}
        </div>
      </nav>

      {/* Main */}
      <div style={{ flex: 1, display: "flex", flexDirection: "column", overflow: "hidden" }}>
        {/* Top bar */}
        <header
          style={{
            height: 64,
            flexShrink: 0,
            background: "#fff",
            borderBottom: "1px solid #e2e8f0",
            display: "flex",
            alignItems: "center",
            padding: "0 28px",
            gap: 16,
          }}
        >
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 14, fontWeight: 700, color: "#0f172a" }}>
              {[...NAV_ITEMS, ...SUPER_ADMIN_ITEMS, ...FOOD_OPS_ITEMS].find((n) =>
                n.path === "/admin"
                  ? location.pathname === "/admin"
                  : location.pathname.startsWith(n.path)
              )?.label || "Admin"}
            </div>
            <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 1 }}>
              {user?.byahe_id}
            </div>
          </div>
          <div
            style={{
              fontSize: 11,
              fontWeight: 600,
              color: "#64748b",
              background: "#f1f5f9",
              padding: "4px 10px",
              borderRadius: 6,
              border: "1px solid #e2e8f0",
            }}
          >
            {new Date().toLocaleDateString("en-PH", { dateStyle: "medium" })}
          </div>
        </header>

        {/* Content */}
        <div style={{ flex: 1, overflowY: "auto", overflowX: "hidden" }}>
          {children}
        </div>
      </div>
    </div>
  );
}
