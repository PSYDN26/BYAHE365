import { ReactNode, useState, useEffect } from "react";
import { useNavigate, useLocation } from "../lib/router";
import { useAuth } from "../lib/AuthContext";
import { getUserInitials } from "../lib/auth";
import { getNotifications } from "../lib/api";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

interface NavItem {
  icon: string;
  label: string;
  path: string;
  center?: boolean;
}

const CUSTOMER_NAV: NavItem[] = [
  { icon: "fa-clock-rotate-left", label: "Activity", path: "/activity" },
  { icon: "fa-newspaper", label: "Feed", path: "/feed" },
  { icon: "fa-house", label: "Home", path: "/home", center: true },
  { icon: "fa-qrcode", label: "QR Scan", path: "/qr" },
  { icon: "fa-user", label: "Profile", path: "/profile" },
];

const ORGANIZER_NAV: NavItem[] = [
  { icon: "fa-gauge-high", label: "Dashboard", path: "/organizer" },
  { icon: "fa-calendar-check", label: "Events", path: "/organizer/events" },
  { icon: "fa-qrcode", label: "Scanner", path: "/organizer/scanner", center: true },
  { icon: "fa-ticket", label: "Bookings", path: "/organizer/bookings" },
  { icon: "fa-user", label: "Profile", path: "/profile" },
];

const MERCHANT_NAV: NavItem[] = [
  { icon: "fa-gauge-high", label: "Dashboard", path: "/merchant", center: true },
  { icon: "fa-bag-shopping", label: "Orders", path: "/merchant/orders" },
  { icon: "fa-utensils", label: "Menu", path: "/merchant/menu" },
  { icon: "fa-store", label: "Restaurant", path: "/merchant/restaurant" },
  { icon: "fa-user", label: "Profile", path: "/profile" },
];

const RIDER_NAV: NavItem[] = [
  { icon: "fa-gauge-high", label: "Dashboard", path: "/rider" },
  { icon: "fa-list", label: "Pool", path: "/rider/pool" },
  { icon: "fa-truck-fast", label: "Delivery", path: "/rider/delivery", center: true },
  { icon: "fa-clock-rotate-left", label: "History", path: "/rider/history" },
  { icon: "fa-user", label: "Profile", path: "/profile" },
];

// Register nav for each persona. Unregistered personas fall back to customer nav.
const PERSONA_NAV: Record<string, NavItem[]> = {
  customer: CUSTOMER_NAV,
  event_organizer: ORGANIZER_NAV,
  merchant: MERCHANT_NAV,
  delivery_rider: RIDER_NAV,
};

// Mode badge shown in mobile header when persona is not customer
const PERSONA_BADGE: Record<string, { label: string; color: string }> = {
  event_organizer: { label: "Organizer", color: ORANGE },
  merchant: { label: "Merchant", color: "#2563eb" },
  delivery_rider: { label: "Rider", color: ORANGE },
  tnvs_driver: { label: "Driver", color: "#0891b2" },
  tour_operator: { label: "Tour Op", color: "#0891b2" },
};

export default function AppShell({ children, hideNav }: { children: ReactNode; hideNav?: boolean }) {
  const { user, activePersona } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const isDesktop = window.matchMedia("(min-width: 768px)").matches;

  const navItems = PERSONA_NAV[activePersona] ?? CUSTOMER_NAV;
  const initials = getUserInitials(user?.display_name || user?.email || "U");
  const badge = activePersona !== "customer" ? PERSONA_BADGE[activePersona] : null;

  const [unreadCount, setUnreadCount] = useState(0);
  useEffect(() => {
    if (!user) return;
    getNotifications({ unread: true, limit: 1 })
      .then((r) => setUnreadCount(r.unread_count))
      .catch(() => {});
  }, [user?.id, location.pathname]);

  if (isDesktop) {
    return (
      <div
        style={{
          position: "fixed",
          inset: 0,
          display: "flex",
          fontFamily: "'Plus Jakarta Sans', sans-serif",
        }}
      >
        {/* Sidebar */}
        <nav
          style={{
            width: 256,
            flexShrink: 0,
            display: "flex",
            flexDirection: "column",
            background: `linear-gradient(175deg, ${GREEN} 0%, #083328 100%)`,
            overflowY: "auto",
          }}
        >
          {/* Logo + mode badge */}
          <div
            style={{
              padding: "28px 20px 20px",
              borderBottom: "1px solid rgba(255,255,255,0.1)",
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
              <img
                src="/icons/ByaheOfficialLogo.svg"
                alt="Byahe365"
                style={{ width: 36, height: 36, objectFit: "contain" }}
              />
              <span style={{ fontWeight: 900, fontSize: 20, color: "#fff" }}>
                Byahe<span style={{ color: ORANGE }}>365</span>
              </span>
            </div>
            {badge && (
              <div
                style={{
                  marginTop: 10,
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 5,
                  background: `${badge.color}25`,
                  border: `1px solid ${badge.color}50`,
                  borderRadius: 6,
                  padding: "3px 10px",
                }}
              >
                <div
                  style={{
                    width: 6,
                    height: 6,
                    borderRadius: "50%",
                    background: badge.color,
                  }}
                />
                <span
                  style={{
                    fontSize: 11,
                    fontWeight: 700,
                    color: badge.color,
                    textTransform: "uppercase",
                    letterSpacing: 0.5,
                  }}
                >
                  {badge.label} Mode
                </span>
              </div>
            )}
          </div>

          {/* Nav items */}
          <div style={{ padding: "20px 12px", flex: 1 }}>
            <div
              style={{
                fontSize: 10,
                fontWeight: 700,
                letterSpacing: 1.2,
                color: "rgba(255,255,255,0.3)",
                padding: "0 8px 10px",
                textTransform: "uppercase",
              }}
            >
              {badge ? badge.label : "Menu"}
            </div>
            {navItems.map((item) => {
              const active = location.pathname === item.path;
              return (
                <button
                  key={item.label}
                  onClick={() => navigate(item.path)}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 12,
                    width: "100%",
                    padding: "10px 14px",
                    borderRadius: 12,
                    border: "none",
                    cursor: "pointer",
                    background: active ? "rgba(255,255,255,0.18)" : "transparent",
                    textAlign: "left",
                    marginBottom: 4,
                  }}
                >
                  <div
                    style={{
                      width: 34,
                      height: 34,
                      borderRadius: 9,
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "center",
                      background: active ? "rgba(255,255,255,0.22)" : "transparent",
                    }}
                  >
                    <i
                      className={`fa-solid ${item.icon}`}
                      style={{
                        fontSize: 15,
                        color: active ? "#fff" : "rgba(255,255,255,0.6)",
                      }}
                    />
                  </div>
                  <span
                    style={{
                      fontSize: 13,
                      fontWeight: active ? 700 : 500,
                      color: active ? "#fff" : "rgba(255,255,255,0.65)",
                    }}
                  >
                    {item.label}
                  </span>
                  {active && (
                    <div
                      style={{
                        marginLeft: "auto",
                        width: 6,
                        height: 6,
                        borderRadius: "50%",
                        background: ORANGE,
                      }}
                    />
                  )}
                </button>
              );
            })}
          </div>

          {/* User */}
          <div
            style={{
              padding: "16px 20px 28px",
              borderTop: "1px solid rgba(255,255,255,0.1)",
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
              <div
                style={{
                  width: 40,
                  height: 40,
                  borderRadius: "50%",
                  background: ORANGE,
                  color: "#fff",
                  fontWeight: 900,
                  fontSize: 13,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                }}
              >
                {initials}
              </div>
              <div>
                <div style={{ fontSize: 13, fontWeight: 800, color: "#fff" }}>
                  {user?.display_name}
                </div>
                <div style={{ fontSize: 11, color: "rgba(255,255,255,0.5)" }}>
                  {user?.byahe_id}
                </div>
              </div>
            </div>
          </div>
        </nav>

        {/* Content */}
        <div
          style={{
            flex: 1,
            overflow: "hidden",
            display: "flex",
            flexDirection: "column",
            background: "#fbfcfb",
          }}
        >
          <div style={{ flex: 1, overflowY: "auto", overflowX: "hidden" }}>
            {children}
          </div>
        </div>
      </div>
    );
  }

  // ── Mobile layout ──────────────────────────────────────────────────────────
  return (
    <div
      style={{
        position: "fixed",
        inset: 0,
        maxWidth: 430,
        margin: "0 auto",
        display: "flex",
        flexDirection: "column",
        background: "#fbfcfb",
        overflow: "hidden",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
      }}
    >
      {/* Header */}
      <header
        style={{
          flexShrink: 0,
          zIndex: 50,
          background: "rgba(255,255,255,0.92)",
          backdropFilter: "blur(16px)",
          WebkitBackdropFilter: "blur(16px)",
          borderBottom: "1px solid rgba(226,232,240,0.7)",
          paddingTop: "env(safe-area-inset-top)",
        }}
      >
        <div
          style={{
            height: 56,
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            padding: "0 16px",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <img
              src="/icons/ByaheOfficialLogo.svg"
              alt="Byahe365"
              style={{ width: 32, height: 32, objectFit: "contain" }}
            />
            <span style={{ fontWeight: 900, fontSize: 18, color: "#0f172a" }}>
              Byahe<span style={{ color: ORANGE }}>365</span>
            </span>
            {badge && (
              <div
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 4,
                  background: `${badge.color}15`,
                  border: `1px solid ${badge.color}40`,
                  borderRadius: 6,
                  padding: "2px 8px",
                }}
              >
                <div
                  style={{
                    width: 5,
                    height: 5,
                    borderRadius: "50%",
                    background: badge.color,
                  }}
                />
                <span
                  style={{
                    fontSize: 10,
                    fontWeight: 800,
                    color: badge.color,
                    textTransform: "uppercase",
                    letterSpacing: 0.4,
                  }}
                >
                  {badge.label}
                </span>
              </div>
            )}
          </div>
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <button
              onClick={() => navigate("/notifications")}
              style={{
                width: 38, height: 38, borderRadius: "50%",
                border: `1.5px solid ${GREEN}25`, background: `${GREEN}08`,
                cursor: "pointer", display: "flex", alignItems: "center",
                justifyContent: "center", position: "relative",
              }}
            >
              <i className="fa-regular fa-bell" style={{ fontSize: 15, color: GREEN }} />
              {unreadCount > 0 && (
                <div style={{
                  position: "absolute", top: 2, right: 2,
                  width: 14, height: 14, borderRadius: "50%",
                  background: "#ef4444", border: "2px solid #fff",
                  display: "flex", alignItems: "center", justifyContent: "center",
                  fontSize: 8, fontWeight: 900, color: "#fff", lineHeight: 1,
                }}>
                  {unreadCount > 9 ? "9+" : unreadCount}
                </div>
              )}
            </button>
            <div
              onClick={() => navigate("/profile")}
              style={{
                width: 38,
                height: 38,
                borderRadius: "50%",
                background: GREEN,
                color: "#fff",
                fontWeight: 900,
                fontSize: 13,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                cursor: "pointer",
                boxShadow: `0 4px 10px ${GREEN}50`,
              }}
            >
              {initials}
            </div>
          </div>
        </div>
      </header>

      {/* Content */}
      <div
        style={{
          flex: 1,
          overflowY: "auto",
          overflowX: "hidden",
          paddingBottom: hideNav ? 0 : "max(96px, calc(env(safe-area-inset-bottom, 0px) + 80px))",
        }}
      >
        {children}
      </div>

      {/* Bottom nav */}
      {!hideNav && <div
        style={{
          position: "fixed",
          bottom: 0,
          left: 0,
          right: 0,
          zIndex: 40,
          paddingBottom: "max(32px, calc(env(safe-area-inset-bottom, 0px) + 16px))",
          paddingLeft: 24,
          paddingRight: 24,
          paddingTop: 16,
          display: "flex",
          justifyContent: "center",
          pointerEvents: "none",
        }}
      >
        <div style={{ position: "relative", pointerEvents: "auto" }}>
          <div
            style={{
              background: "rgba(255,255,255,0.85)",
              backdropFilter: "blur(24px)",
              WebkitBackdropFilter: "blur(24px)",
              borderRadius: 999,
              padding: "10px 12px",
              boxShadow: "0 20px 60px rgba(15,23,42,0.12), 0 4px 16px rgba(15,23,42,0.08)",
              border: "1px solid rgba(255,255,255,0.6)",
              display: "flex",
              alignItems: "center",
              gap: 2,
            }}
          >
            {navItems.map((item) => {
              const otherPaths = navItems.filter((n) => n !== item).map((n) => n.path);
              const hasSubNavItems = otherPaths.some((p) => p.startsWith(item.path + "/"));
              const active =
                location.pathname === item.path ||
                (!hasSubNavItems && item.path !== "/profile" && location.pathname.startsWith(item.path + "/"));
              const isCenter = item.center;
              return (
                <button
                  key={item.label}
                  onClick={() => navigate(item.path)}
                  style={{
                    width: isCenter ? 52 : 44,
                    height: isCenter ? 52 : 44,
                    borderRadius: "50%",
                    border: "none",
                    cursor: "pointer",
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "center",
                    background: active
                      ? `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`
                      : "transparent",
                    boxShadow: active ? `0 4px 14px ${GREEN}55` : "none",
                    transition: "background 0.3s, box-shadow 0.3s",
                    flexShrink: 0,
                  }}
                >
                  <i
                    className={`fa-solid ${item.icon}`}
                    style={{
                      fontSize: isCenter ? 20 : 16,
                      color: active ? "#fff" : "#64748b",
                    }}
                  />
                </button>
              );
            })}
          </div>
        </div>
      </div>}
    </div>
  );
}
