import { useEffect, useState } from "react";
import { useNavigate } from "../lib/router";
import { useAuth } from "../lib/AuthContext";

const ADMIN_ROLES = ["super_admin", "admin_manager", "admin_executive"];

// ── Persona dashboard stubs ────────────────────────────────────────────────

function MerchantDashboard({ firstName }: { firstName: string }) {
  const GREEN = "#0F5C4D";
  const ORANGE = "#F7941D";
  const stats = [
    { label: "Today's Orders", value: "0", icon: "fa-bag-shopping", color: GREEN },
    { label: "Pending", value: "0", icon: "fa-clock", color: ORANGE },
    { label: "Revenue", value: "₱0", icon: "fa-peso-sign", color: "#2563eb" },
    { label: "Rating", value: "—", icon: "fa-star", color: "#f59e0b" },
  ];
  return (
    <div style={{ padding: "0 14px 24px", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ padding: "28px 0 20px" }}>
        <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1 }}>Merchant Mode</div>
        <h1 style={{ fontSize: 24, fontWeight: 900, color: "#0f172a", margin: "4px 0 2px" }}>Hello, {firstName}</h1>
        <p style={{ fontSize: 13, color: "#64748b", margin: 0 }}>Manage your store and orders</p>
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12, marginBottom: 20 }}>
        {stats.map((s) => (
          <div key={s.label} style={{ background: "#fff", borderRadius: 16, padding: "16px", boxShadow: "0 2px 12px rgba(0,0,0,0.07)" }}>
            <i className={`fa-solid ${s.icon}`} style={{ fontSize: 18, color: s.color }} />
            <div style={{ fontSize: 22, fontWeight: 900, color: "#0f172a", margin: "8px 0 2px" }}>{s.value}</div>
            <div style={{ fontSize: 11, color: "#94a3b8", fontWeight: 600 }}>{s.label}</div>
          </div>
        ))}
      </div>
      <EmptyActionBanner icon="fa-store" title="Set up your store" sub="Add your products and start receiving orders." cta="Go to Merchant Portal" color={GREEN} />
    </div>
  );
}

function RiderDashboard({ firstName }: { firstName: string }) {
  const GREEN = "#0F5C4D";
  const ORANGE = "#F7941D";
  return (
    <div style={{ padding: "0 14px 24px", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ padding: "28px 0 20px" }}>
        <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1 }}>Rider Mode</div>
        <h1 style={{ fontSize: 24, fontWeight: 900, color: "#0f172a", margin: "4px 0 2px" }}>Ready, {firstName}?</h1>
        <p style={{ fontSize: 13, color: "#64748b", margin: 0 }}>Go online to start accepting deliveries</p>
      </div>
      <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, borderRadius: 20, padding: "20px", marginBottom: 16, display: "flex", alignItems: "center", justifyContent: "space-between", boxShadow: `0 6px 20px ${GREEN}40` }}>
        <div>
          <div style={{ color: "rgba(255,255,255,0.75)", fontSize: 12, marginBottom: 4 }}>Your Status</div>
          <div style={{ color: "#fff", fontSize: 18, fontWeight: 900 }}>Offline</div>
        </div>
        <div style={{ background: "rgba(255,255,255,0.2)", border: "2px solid rgba(255,255,255,0.4)", borderRadius: 14, padding: "10px 20px", color: "#fff", fontWeight: 800, fontSize: 14, cursor: "pointer" }}>
          Go Online
        </div>
      </div>
      <EmptyActionBanner icon="fa-motorcycle" title="No active deliveries" sub="Go online to see incoming delivery requests near you." cta="View Delivery History" color={ORANGE} />
    </div>
  );
}

function TnvsDriverDashboard({ firstName }: { firstName: string }) {
  const GREEN = "#0F5C4D";
  return (
    <div style={{ padding: "0 14px 24px", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ padding: "28px 0 20px" }}>
        <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1 }}>TNVS Driver Mode</div>
        <h1 style={{ fontSize: 24, fontWeight: 900, color: "#0f172a", margin: "4px 0 2px" }}>Ready, {firstName}?</h1>
        <p style={{ fontSize: 13, color: "#64748b", margin: 0 }}>Go online to start accepting ride requests</p>
      </div>
      <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, borderRadius: 20, padding: "20px", marginBottom: 16, display: "flex", alignItems: "center", justifyContent: "space-between", boxShadow: `0 6px 20px ${GREEN}40` }}>
        <div>
          <div style={{ color: "rgba(255,255,255,0.75)", fontSize: 12, marginBottom: 4 }}>Your Status</div>
          <div style={{ color: "#fff", fontSize: 18, fontWeight: 900 }}>Offline</div>
        </div>
        <div style={{ background: "rgba(255,255,255,0.2)", border: "2px solid rgba(255,255,255,0.4)", borderRadius: 14, padding: "10px 20px", color: "#fff", fontWeight: 800, fontSize: 14, cursor: "pointer" }}>
          Go Online
        </div>
      </div>
      <EmptyActionBanner icon="fa-car" title="No active rides" sub="Go online to see incoming ride requests near you." cta="View Trip History" color={GREEN} />
    </div>
  );
}

function GenericPartnerDashboard({ persona, firstName }: { persona: string; firstName: string }) {
  const GREEN = "#0F5C4D";
  const label = persona.replace(/_/g, " ").replace(/\b\w/g, (c) => c.toUpperCase());
  const ICONS: Record<string, string> = {
    errand_runner: "fa-person-running",
    car_rental_provider: "fa-car-rear",
    event_organizer: "fa-calendar-check",
    tour_operator: "fa-map-location-dot",
    activity_provider: "fa-person-hiking",
    lgu_partner: "fa-building-columns",
    customer_service: "fa-headset",
    admin_executive: "fa-user-tie",
    admin_manager: "fa-users-gear",
    super_admin: "fa-shield-halved",
  };
  return (
    <div style={{ padding: "0 14px 24px", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ padding: "28px 0 20px" }}>
        <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1 }}>{label} Mode</div>
        <h1 style={{ fontSize: 24, fontWeight: 900, color: "#0f172a", margin: "4px 0 2px" }}>Hello, {firstName}</h1>
        <p style={{ fontSize: 13, color: "#64748b", margin: 0 }}>Your {label} dashboard is coming soon.</p>
      </div>
      <EmptyActionBanner icon={ICONS[persona] || "fa-user"} title={`${label} Portal`} sub="This dashboard is under construction. Check back soon." cta="Explore Platform" color={GREEN} />
    </div>
  );
}

function AdminPersonaDashboard({ persona, firstName }: { persona: string; firstName: string }) {
  const navigate = useNavigate();
  const GREEN = "#0F5C4D";
  const ORANGE = "#F7941D";
  const SIDEBAR_BG = "#0f172a";

  const roleLabel: Record<string, { title: string; icon: string; color: string }> = {
    super_admin: { title: "Super Admin", icon: "fa-shield-halved", color: ORANGE },
    admin_manager: { title: "Admin Manager", icon: "fa-users-gear", color: GREEN },
    admin_executive: { title: "Admin Executive", icon: "fa-user-tie", color: "#3b82f6" },
  };
  const meta = roleLabel[persona] || { title: "Admin", icon: "fa-shield-halved", color: GREEN };

  return (
    <div style={{ padding: "0 14px 32px", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ padding: "28px 0 20px" }}>
        <div
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 6,
            background: `${meta.color}18`,
            border: `1px solid ${meta.color}30`,
            padding: "4px 10px",
            borderRadius: 999,
            marginBottom: 10,
          }}
        >
          <i className={`fa-solid ${meta.icon}`} style={{ fontSize: 11, color: meta.color }} />
          <span style={{ fontSize: 11, fontWeight: 700, color: meta.color }}>{meta.title}</span>
        </div>
        <h1 style={{ fontSize: 24, fontWeight: 900, color: "#0f172a", margin: "0 0 4px" }}>
          Hello, {firstName}
        </h1>
        <p style={{ fontSize: 13, color: "#64748b", margin: 0 }}>
          Access the admin panel to manage the platform.
        </p>
      </div>

      {/* Main CTA card */}
      <button
        onClick={() => navigate("/admin")}
        style={{
          width: "100%",
          background: SIDEBAR_BG,
          borderRadius: 22,
          padding: "24px 22px",
          display: "flex",
          alignItems: "center",
          gap: 18,
          border: "none",
          cursor: "pointer",
          textAlign: "left",
          boxShadow: "0 8px 32px rgba(15,23,42,0.22)",
          marginBottom: 16,
          fontFamily: "'Plus Jakarta Sans', sans-serif",
        }}
      >
        <div
          style={{
            width: 56,
            height: 56,
            borderRadius: 16,
            background: `${meta.color}30`,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            flexShrink: 0,
          }}
        >
          <i className={`fa-solid ${meta.icon}`} style={{ fontSize: 24, color: meta.color }} />
        </div>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 16, fontWeight: 900, color: "#fff", marginBottom: 3 }}>
            Open Admin Panel
          </div>
          <div style={{ fontSize: 12, color: "rgba(255,255,255,0.5)", lineHeight: 1.5 }}>
            Dashboard · Applications · Users
          </div>
        </div>
        <i className="fa-solid fa-arrow-right" style={{ color: "rgba(255,255,255,0.3)", fontSize: 16 }} />
      </button>

      {/* Quick links */}
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr 1fr", gap: 12 }}>
        {[
          { icon: "fa-gauge", label: "Dashboard", path: "/admin", color: "#3b82f6" },
          { icon: "fa-file-circle-check", label: "Applications", path: "/admin/applications", color: ORANGE },
          { icon: "fa-users", label: "Users", path: "/admin/users", color: GREEN },
        ].map((item) => (
          <button
            key={item.path}
            onClick={() => navigate(item.path)}
            style={{
              background: "#fff",
              border: "1px solid #e2e8f0",
              borderRadius: 18,
              padding: "18px 12px",
              display: "flex",
              flexDirection: "column",
              alignItems: "center",
              gap: 10,
              cursor: "pointer",
              fontFamily: "'Plus Jakarta Sans', sans-serif",
              boxShadow: "0 2px 12px rgba(0,0,0,0.06)",
            }}
          >
            <div
              style={{
                width: 44,
                height: 44,
                borderRadius: 13,
                background: `${item.color}14`,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
              }}
            >
              <i className={`fa-solid ${item.icon}`} style={{ fontSize: 18, color: item.color }} />
            </div>
            <span style={{ fontSize: 12, fontWeight: 800, color: "#0f172a" }}>{item.label}</span>
          </button>
        ))}
      </div>
    </div>
  );
}

function EmptyActionBanner({ icon, title, sub, cta, color }: { icon: string; title: string; sub: string; cta: string; color: string }) {
  return (
    <div style={{ background: "#fff", borderRadius: 20, padding: "24px 20px", textAlign: "center", boxShadow: "0 2px 12px rgba(0,0,0,0.07)" }}>
      <div style={{ width: 56, height: 56, borderRadius: "50%", background: `${color}12`, display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 14px" }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 22, color }} />
      </div>
      <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>{title}</div>
      <div style={{ fontSize: 13, color: "#64748b", marginBottom: 18, lineHeight: 1.5 }}>{sub}</div>
      <button style={{ padding: "10px 24px", borderRadius: 12, border: "none", background: `linear-gradient(135deg, ${color} 0%, ${color}cc 100%)`, color: "#fff", fontWeight: 800, fontSize: 13, cursor: "pointer", fontFamily: "inherit" }}>
        {cta}
      </button>
    </div>
  );
}

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const HERO_IMAGES = [
  "https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=1600&q=80",
  "https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=1600&q=80",
  "https://images.unsplash.com/photo-1555939594-58d7cb561ad1?auto=format&fit=crop&w=1600&q=80",
];

const SERVICES = [
  { icon: "fa-car-side", label: "Car", iconColor: GREEN },
  { icon: "fa-utensils", label: "Food", iconColor: GREEN },
  { icon: "fa-basket-shopping", label: "Mart", iconColor: GREEN, badge: "PROMO", badgeBg: ORANGE },
  { icon: "fa-box-open", label: "Express", iconColor: GREEN },
  { icon: "fa-ticket", label: "Tickets", iconColor: GREEN },
  { icon: "fa-bell-concierge", label: "Dine Out", iconColor: ORANGE, badge: "HOT", badgeBg: GREEN },
  { icon: "fa-receipt", label: "Bills", iconColor: GREEN },
  { icon: "fa-table-cells-large", label: "More", iconColor: "#64748b" },
];

const PROMO_BANNERS = [
  {
    bg: `linear-gradient(120deg, ${GREEN} 0%, #1d8a74 100%)`,
    eyebrow: "LIMITED TIME",
    title: "20% off Car Rides",
    sub: "Use code BYAHE20 at checkout",
    img: "https://images.unsplash.com/photo-1449965408869-eaa3f722e40d?auto=format&fit=crop&w=600&q=80",
  },
  {
    bg: `linear-gradient(120deg, #b45309 0%, ${ORANGE} 100%)`,
    eyebrow: "FOOD DEALS",
    title: "Free Delivery Today",
    sub: "On orders above P350",
    img: "https://images.unsplash.com/photo-1504674900247-0877df9cc836?auto=format&fit=crop&w=600&q=80",
  },
  {
    bg: `linear-gradient(120deg, #1e3a5f 0%, #2563eb 100%)`,
    eyebrow: "HOTEL PROMO",
    title: "Staycation Sale",
    sub: "Up to 40% off partner hotels",
    img: "https://images.unsplash.com/photo-1566073771259-6a8506099945?auto=format&fit=crop&w=600&q=80",
  },
];

const NEARBY_FOOD = [
  { name: "Jollibee", tag: "Fast Food - 1.2 km", rating: 4.7, time: "20 min", img: "https://images.unsplash.com/photo-1568901346375-23c9450c58cd?auto=format&fit=crop&w=400&q=80" },
  { name: "Lutong Bahay", tag: "Filipino - 0.8 km", rating: 4.9, time: "15 min", img: "https://images.unsplash.com/photo-1512058564366-18510be2db19?auto=format&fit=crop&w=400&q=80" },
  { name: "Shawarma House", tag: "Middle East - 1.5 km", rating: 4.5, time: "25 min", img: "https://images.unsplash.com/photo-1529006557810-274b9b2fc783?auto=format&fit=crop&w=400&q=80" },
  { name: "Mang Inasal", tag: "Grilled - 2.0 km", rating: 4.6, time: "30 min", img: "https://images.unsplash.com/photo-1544025162-d76694265947?auto=format&fit=crop&w=400&q=80" },
];

function getGreeting(): string {
  const h = new Date().getHours();
  if (h < 12) return "Good Morning";
  if (h < 17) return "Good Afternoon";
  return "Good Evening";
}

function useCurrentLocation() {
  const [label, setLabel] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  const resolve = () => {
    if (!navigator.geolocation) return;
    setLoading(true);
    navigator.geolocation.getCurrentPosition(
      async ({ coords }) => {
        try {
          const res = await fetch(
            `https://nominatim.openstreetmap.org/reverse?lat=${coords.latitude}&lon=${coords.longitude}&format=json`,
            { headers: { "Accept-Language": "en" } }
          );
          const data = await res.json();
          const a = data.address || {};
          const city = a.city || a.town || a.municipality || a.village || a.county || "";
          const province = a.province || a.state || "";
          setLabel(city && province ? `${city}, ${province}` : city || province || "Your Location");
        } catch {
          setLabel(null);
        } finally {
          setLoading(false);
        }
      },
      () => {
        setLoading(false);
        setLabel(null);
      },
      { timeout: 8000 }
    );
  };

  useEffect(() => {
    navigator.permissions?.query({ name: "geolocation" }).then((status) => {
      if (status.state === "granted") resolve();
    });
  }, []);

  return { label, loading, resolve };
}

export default function HomePage() {
  const { user, activePersona } = useAuth();
  const navigate = useNavigate();
  const firstName = user?.display_name?.split(" ")[0] || "there";
  const isAdmin = (user?.roles || []).some((r) => ADMIN_ROLES.includes(r));
  const location = useCurrentLocation();

  if (activePersona === "merchant") return <MerchantDashboard firstName={firstName} />;
  if (activePersona === "delivery_rider") return <RiderDashboard firstName={firstName} />;
  if (activePersona === "tnvs_driver") return <TnvsDriverDashboard firstName={firstName} />;
  if (ADMIN_ROLES.includes(activePersona)) return <AdminPersonaDashboard persona={activePersona} firstName={firstName} />;
  if (activePersona !== "customer" && activePersona !== "") return <GenericPartnerDashboard persona={activePersona} firstName={firstName} />;

  return (
    <>
      <CrossfadeHero>
        <div
          style={{
            height: "100%",
            padding: "0 16px 24px",
            display: "flex",
            flexDirection: "column",
            justifyContent: "flex-end",
          }}
        >
          <div
            onClick={location.label ? undefined : location.resolve}
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 6,
              background: "rgba(255,255,255,0.18)",
              backdropFilter: "blur(10px)",
              border: "1px solid rgba(255,255,255,0.25)",
              padding: "6px 12px",
              borderRadius: 999,
              color: "#fff",
              fontSize: 12,
              fontWeight: 700,
              marginBottom: 10,
              width: "fit-content",
              cursor: location.label ? "default" : "pointer",
            }}
          >
            {location.loading ? (
              <>
                <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 11 }} />
                Locating...
              </>
            ) : location.label ? (
              <>
                <i className="fa-solid fa-location-dot" style={{ fontSize: 11 }} />
                {location.label}
              </>
            ) : (
              <>
                <i className="fa-solid fa-location-crosshairs" style={{ fontSize: 11 }} />
                Tap to enable location
              </>
            )}
          </div>
          <h1 style={{ color: "#fff", fontSize: 28, fontWeight: 900, margin: 0, lineHeight: 1.2 }}>
            {getGreeting()}, {firstName}
          </h1>
          <p style={{ color: "rgba(255,255,255,0.82)", fontSize: 13, margin: "4px 0 0", fontWeight: 500 }}>
            Your Daily Journey Partner
          </p>
        </div>
      </CrossfadeHero>

      {/* Search bar */}
      <div style={{ padding: "0 14px", marginTop: -22, position: "relative", zIndex: 20 }}>
        <div
          style={{
            background: "#fff",
            borderRadius: 16,
            padding: "11px 14px",
            display: "flex",
            alignItems: "center",
            gap: 10,
            boxShadow: "0 4px 24px rgba(0,0,0,0.14)",
          }}
        >
          <i className="fa-solid fa-magnifying-glass" style={{ color: GREEN, fontSize: 15 }} />
          <input
            placeholder="Search rides, food, hotels, tours..."
            style={{
              flex: 1,
              border: "none",
              outline: "none",
              background: "transparent",
              fontSize: 14,
              color: "#1e293b",
              fontFamily: "inherit",
            }}
          />
          <div
            style={{
              background: GREEN,
              color: "#fff",
              borderRadius: 10,
              padding: "6px 12px",
              fontSize: 12,
              fontWeight: 800,
            }}
          >
            Search
          </div>
        </div>
      </div>

      {/* Services */}
      <div style={{ padding: "12px 14px 0", position: "relative", zIndex: 10 }}>
        <div
          style={{
            background: "#fff",
            borderRadius: 28,
            padding: "28px 12px 18px",
            boxShadow: "0 4px 24px rgba(0,0,0,0.08)",
          }}
        >
          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, 1fr)", rowGap: 28, columnGap: 4 }}>
            {SERVICES.map((s) => (
              <ServiceTile
                key={s.label}
                {...s}
                onClick={() => {
                  if (s.label === "More") navigate("/services");
                }}
              />
            ))}
          </div>
        </div>
      </div>

      {/* Promos */}
      <div style={{ padding: "20px 0 0 16px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", paddingRight: 16, marginBottom: 12 }}>
          <span style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>Deals & Promos</span>
          <span style={{ fontSize: 12, fontWeight: 700, color: GREEN }}>See all</span>
        </div>
        <div style={{ display: "flex", gap: 12, overflowX: "auto", paddingRight: 16, paddingBottom: 4 }}>
          {PROMO_BANNERS.map((b, i) => (
            <PromoBanner key={i} item={b} />
          ))}
        </div>
      </div>

      {/* Nearby food */}
      <div style={{ padding: "20px 0 0 16px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", paddingRight: 16, marginBottom: 12 }}>
          <div>
            <span style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>Nearby Food</span>
            <div style={{ fontSize: 11, color: "#94a3b8", fontWeight: 500 }}>Delivered to your door</div>
          </div>
          <span style={{ fontSize: 12, fontWeight: 700, color: GREEN }}>See all</span>
        </div>
        <div style={{ display: "flex", gap: 12, overflowX: "auto", paddingRight: 16, paddingBottom: 4 }}>
          {NEARBY_FOOD.map((item, i) => (
            <FoodCard key={i} item={item} />
          ))}
        </div>
      </div>

      {/* Quick book */}
      <div style={{ padding: "20px 14px 8px" }}>
        <div
          style={{
            background: `linear-gradient(120deg, ${GREEN} 0%, #1a7a67 100%)`,
            borderRadius: 20,
            padding: "18px 20px",
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            boxShadow: `0 6px 20px ${GREEN}40`,
          }}
        >
          <div>
            <div style={{ color: "rgba(255,255,255,0.7)", fontSize: 11, fontWeight: 700, marginBottom: 3 }}>QUICK BOOK</div>
            <div style={{ color: "#fff", fontSize: 16, fontWeight: 900, marginBottom: 2 }}>Book a Car Ride Now</div>
            <div style={{ color: "rgba(255,255,255,0.75)", fontSize: 12 }}>Drivers nearby - 3 min avg wait</div>
          </div>
          <div
            style={{
              width: 44,
              height: 44,
              borderRadius: "50%",
              background: "rgba(255,255,255,0.18)",
              border: "1.5px solid rgba(255,255,255,0.3)",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
            }}
          >
            <i className="fa-solid fa-arrow-right" style={{ color: "#fff", fontSize: 16 }} />
          </div>
        </div>
      </div>

      {/* Admin shortcut — only visible to admins */}
      {isAdmin && (
        <div style={{ padding: "12px 14px 24px" }}>
          <button
            onClick={() => navigate("/admin")}
            style={{
              width: "100%",
              background: "#0f172a",
              borderRadius: 20,
              padding: "16px 20px",
              display: "flex",
              alignItems: "center",
              gap: 14,
              border: "none",
              cursor: "pointer",
              fontFamily: "'Plus Jakarta Sans', sans-serif",
              boxShadow: "0 4px 20px rgba(15,23,42,0.18)",
            }}
          >
            <div
              style={{
                width: 40,
                height: 40,
                borderRadius: 12,
                background: `${ORANGE}28`,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                flexShrink: 0,
              }}
            >
              <i className="fa-solid fa-shield-halved" style={{ fontSize: 17, color: ORANGE }} />
            </div>
            <div style={{ flex: 1, textAlign: "left" }}>
              <div style={{ fontSize: 13, fontWeight: 800, color: "#fff" }}>Admin Panel</div>
              <div style={{ fontSize: 11, color: "rgba(255,255,255,0.45)", marginTop: 1 }}>
                Manage users, applications & platform
              </div>
            </div>
            <i className="fa-solid fa-chevron-right" style={{ color: "rgba(255,255,255,0.25)", fontSize: 12 }} />
          </button>
        </div>
      )}
    </>
  );
}

/* --- Sub-components --- */

function CrossfadeHero({ children }: { children: React.ReactNode }) {
  const [cur, setCur] = useState(0);
  const [prev, setPrev] = useState<number | null>(null);
  const [fade, setFade] = useState(false);

  useEffect(() => {
    const id = setInterval(() => {
      setPrev(cur);
      setFade(true);
      setCur((c) => (c + 1) % HERO_IMAGES.length);
    }, 4500);
    return () => clearInterval(id);
  }, [cur]);

  useEffect(() => {
    if (!fade) return;
    const id = setTimeout(() => {
      setFade(false);
      setPrev(null);
    }, 1000);
    return () => clearTimeout(id);
  }, [fade]);

  const shared: React.CSSProperties = {
    position: "absolute",
    inset: 0,
    backgroundSize: "cover",
    backgroundPosition: "center",
  };

  return (
    <div style={{ position: "relative", height: 280, overflow: "hidden" }}>
      {prev !== null && (
        <div
          style={{
            ...shared,
            backgroundImage: `url('${HERO_IMAGES[prev]}')`,
            opacity: fade ? 0 : 1,
            transition: "opacity 0.9s ease",
          }}
        />
      )}
      <div style={{ ...shared, backgroundImage: `url('${HERO_IMAGES[cur]}')` }} />
      <div
        style={{
          ...shared,
          background: "linear-gradient(to bottom, rgba(0,0,0,0.42) 0%, rgba(0,0,0,0.1) 55%, rgba(0,0,0,0.04) 100%)",
        }}
      />
      <div style={{ position: "absolute", bottom: 86, left: "50%", transform: "translateX(-50%)", display: "flex", gap: 6, zIndex: 5 }}>
        {HERO_IMAGES.map((_, i) => (
          <div
            key={i}
            style={{
              width: i === cur ? 18 : 6,
              height: 6,
              borderRadius: 3,
              background: "#fff",
              opacity: i === cur ? 1 : 0.45,
              transition: "all 0.4s ease",
            }}
          />
        ))}
      </div>
      <div style={{ position: "relative", zIndex: 4, height: "100%" }}>{children}</div>
    </div>
  );
}

function ServiceTile({
  icon,
  label,
  iconColor,
  badge,
  badgeBg,
  onClick,
}: {
  icon: string;
  label: string;
  iconColor: string;
  badge?: string;
  badgeBg?: string;
  onClick?: () => void;
}) {
  const [pressed, setPressed] = useState(false);
  return (
    <div
      className="flex flex-col items-center"
      style={{ position: "relative", cursor: "pointer" }}
      onClick={onClick}
      onMouseDown={() => setPressed(true)}
      onMouseUp={() => setPressed(false)}
      onMouseLeave={() => setPressed(false)}
    >
      {badge && (
        <div
          style={{
            position: "absolute",
            top: -13,
            left: "50%",
            transform: "translateX(-50%)",
            padding: "3px 9px",
            borderRadius: 999,
            background: badgeBg,
            color: "#fff",
            fontSize: 9,
            fontWeight: 900,
            whiteSpace: "nowrap",
            zIndex: 1,
          }}
        >
          {badge}
        </div>
      )}
      <div
        style={{
          width: 64,
          height: 64,
          borderRadius: 20,
          background: pressed ? "#eaf0ed" : "#F4F6F5",
          border: "1px solid #E7EBE9",
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          transition: "transform 0.12s",
          transform: pressed ? "scale(0.92)" : "scale(1)",
        }}
      >
        <i className={`fa-solid ${icon}`} style={{ fontSize: 26, color: iconColor }} />
      </div>
      <span style={{ marginTop: 8, fontSize: 12, fontWeight: 800, color: "#1e293b", textAlign: "center" }}>
        {label}
      </span>
    </div>
  );
}

function PromoBanner({ item }: { item: (typeof PROMO_BANNERS)[0] }) {
  return (
    <div
      style={{
        width: "82vw",
        maxWidth: 340,
        flexShrink: 0,
        borderRadius: 20,
        overflow: "hidden",
        background: item.bg,
        position: "relative",
        height: 110,
      }}
    >
      <img
        src={item.img}
        alt=""
        style={{
          position: "absolute",
          right: 0,
          top: 0,
          height: "100%",
          width: "45%",
          objectFit: "cover",
          maskImage: "linear-gradient(to left, rgba(0,0,0,0.9), transparent)",
          WebkitMaskImage: "linear-gradient(to left, rgba(0,0,0,0.9), transparent)",
        }}
      />
      <div style={{ position: "relative", zIndex: 1, padding: "14px 16px" }}>
        <div style={{ fontSize: 9, fontWeight: 900, color: "rgba(255,255,255,0.7)", letterSpacing: 1, marginBottom: 4 }}>
          {item.eyebrow}
        </div>
        <div style={{ fontSize: 17, fontWeight: 900, color: "#fff", lineHeight: 1.2, marginBottom: 4 }}>
          {item.title}
        </div>
        <div style={{ fontSize: 11, color: "rgba(255,255,255,0.75)" }}>{item.sub}</div>
      </div>
    </div>
  );
}

function FoodCard({ item }: { item: (typeof NEARBY_FOOD)[0] }) {
  return (
    <div
      style={{
        width: 156,
        flexShrink: 0,
        borderRadius: 18,
        overflow: "hidden",
        background: "#fff",
        border: "1px solid #f1f5f9",
        boxShadow: "0 2px 12px rgba(0,0,0,0.07)",
      }}
    >
      <div style={{ height: 96, overflow: "hidden" }}>
        <img src={item.img} alt={item.name} style={{ width: "100%", height: "100%", objectFit: "cover" }} />
      </div>
      <div style={{ padding: "10px 12px 12px" }}>
        <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 2 }}>{item.name}</div>
        <div style={{ fontSize: 11, color: "#64748b", marginBottom: 6 }}>{item.tag}</div>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
          <div style={{ display: "flex", alignItems: "center", gap: 3 }}>
            <i className="fa-solid fa-star" style={{ fontSize: 10, color: "#f59e0b" }} />
            <span style={{ fontSize: 11, fontWeight: 700, color: "#334155" }}>{item.rating}</span>
          </div>
          <div
            style={{
              fontSize: 10,
              fontWeight: 700,
              color: GREEN,
              background: `${GREEN}15`,
              padding: "2px 7px",
              borderRadius: 6,
            }}
          >
            {item.time}
          </div>
        </div>
      </div>
    </div>
  );
}
