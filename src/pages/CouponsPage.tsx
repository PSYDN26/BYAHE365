import { useState } from "react";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

type CouponStatus = "active" | "used" | "expired";
type FilterTab = "active" | "used" | "expired";

interface Coupon {
  id: number;
  code: string;
  title: string;
  desc: string;
  brand: string;
  brandLogo: string;
  discount: string;
  type: "percent" | "flat" | "free";
  minOrder?: string;
  expiry: string;
  status: CouponStatus;
  category: string;
  color: string;
  used?: number;
  total?: number;
}

const COUPONS: Coupon[] = [
  {
    id: 1,
    code: "BYAHE20",
    title: "20% Off Car Rides",
    desc: "Get 20% discount on your next car ride booking. Max discount ₱80.",
    brand: "Byahe365 Rides",
    brandLogo: "/icons/ByaheOfficialLogo.svg",
    discount: "20%",
    type: "percent",
    minOrder: "₱150 min fare",
    expiry: "Jun 30, 2026",
    status: "active",
    category: "Rides",
    color: GREEN,
    used: 1,
    total: 3,
  },
  {
    id: 2,
    code: "FREEDEL50",
    title: "Free Delivery",
    desc: "Free delivery on any food order above ₱350 from partner restaurants.",
    brand: "Byahe365 Food",
    brandLogo: "/icons/ByaheOfficialLogo.svg",
    discount: "FREE",
    type: "free",
    minOrder: "₱350 min order",
    expiry: "Jul 15, 2026",
    status: "active",
    category: "Food",
    color: ORANGE,
    used: 0,
    total: 5,
  },
  {
    id: 3,
    code: "STAY30",
    title: "30% Off Hotels",
    desc: "Book any hotel via Byahe365 Hotels and save 30% this weekend only.",
    brand: "Byahe365 Hotels",
    brandLogo: "/icons/ByaheOfficialLogo.svg",
    discount: "30%",
    type: "percent",
    minOrder: "2 nights min",
    expiry: "Jun 25, 2026",
    status: "active",
    category: "Hotels",
    color: "#6366f1",
    used: 0,
    total: 1,
  },
  {
    id: 4,
    code: "FIRST50",
    title: "₱50 Off First Mart Order",
    desc: "Welcome offer for first-time Mart users. ₱50 off your first grocery order.",
    brand: "Byahe365 Mart",
    brandLogo: "/icons/ByaheOfficialLogo.svg",
    discount: "₱50",
    type: "flat",
    minOrder: "₱200 min order",
    expiry: "Aug 1, 2026",
    status: "active",
    category: "Mart",
    color: "#059669",
    used: 0,
    total: 1,
  },
  {
    id: 5,
    code: "RIDE10OLD",
    title: "₱10 Ride Discount",
    desc: "Applied on previous ride booking.",
    brand: "Byahe365 Rides",
    brandLogo: "/icons/ByaheOfficialLogo.svg",
    discount: "₱10",
    type: "flat",
    expiry: "May 31, 2026",
    status: "used",
    category: "Rides",
    color: "#94a3b8",
  },
  {
    id: 6,
    code: "WELC25",
    title: "25% Welcome Discount",
    desc: "One-time welcome offer — already redeemed.",
    brand: "Byahe365",
    brandLogo: "/icons/ByaheOfficialLogo.svg",
    discount: "25%",
    type: "percent",
    expiry: "Jun 1, 2026",
    status: "used",
    category: "All Services",
    color: "#94a3b8",
  },
  {
    id: 7,
    code: "TOUR15EXP",
    title: "15% Off Tours",
    desc: "Expired — was valid for Byahe365 tour packages.",
    brand: "Byahe365 Tours",
    brandLogo: "/icons/ByaheOfficialLogo.svg",
    discount: "15%",
    type: "percent",
    expiry: "Jun 15, 2026",
    status: "expired",
    category: "Tours",
    color: "#94a3b8",
  },
];

function CouponCard({ coupon }: { coupon: Coupon }) {
  const [copied, setCopied] = useState(false);
  const [expanded, setExpanded] = useState(false);
  const isActive = coupon.status === "active";

  function copyCode() {
    setCopied(true);
    setTimeout(() => setCopied(false), 2000);
  }

  const accentColor = isActive ? coupon.color : "#94a3b8";

  return (
    <div
      style={{
        background: "#fff",
        borderRadius: 20,
        overflow: "hidden",
        border: "1px solid #f1f5f9",
        boxShadow: isActive
          ? "0 4px 16px rgba(0,0,0,0.06)"
          : "0 2px 8px rgba(0,0,0,0.03)",
        opacity: isActive ? 1 : 0.6,
        fontFamily: "'Plus Jakarta Sans', sans-serif",
      }}
    >
      {/* Top stripe */}
      <div
        style={{
          height: 4,
          background: isActive
            ? `linear-gradient(90deg, ${accentColor}, ${accentColor}aa)`
            : "#e2e8f0",
        }}
      />

      {/* Main content */}
      <div style={{ padding: "16px 16px 0" }}>
        <div
          style={{
            display: "flex",
            alignItems: "flex-start",
            gap: 12,
          }}
        >
          {/* Discount badge */}
          <div
            style={{
              width: 56,
              height: 56,
              borderRadius: 16,
              background: isActive ? `${accentColor}12` : "#f8fafc",
              border: `1.5px solid ${isActive ? accentColor + "30" : "#e2e8f0"}`,
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              flexShrink: 0,
            }}
          >
            <span
              style={{
                fontSize: coupon.discount.length > 3 ? 11 : 14,
                fontWeight: 900,
                color: accentColor,
                textAlign: "center",
                lineHeight: 1.1,
              }}
            >
              {coupon.discount}
              {coupon.type === "percent" && (
                <span style={{ fontSize: 9, display: "block" }}>OFF</span>
              )}
            </span>
          </div>

          <div style={{ flex: 1, minWidth: 0 }}>
            <div
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                marginBottom: 2,
              }}
            >
              <span
                style={{
                  fontSize: 14,
                  fontWeight: 800,
                  color: isActive ? "#0f172a" : "#94a3b8",
                }}
              >
                {coupon.title}
              </span>
              {coupon.status === "active" && (
                <span
                  style={{
                    fontSize: 9,
                    fontWeight: 900,
                    color: "#fff",
                    background: "#10b981",
                    padding: "2px 7px",
                    borderRadius: 999,
                  }}
                >
                  ACTIVE
                </span>
              )}
              {coupon.status === "used" && (
                <span
                  style={{
                    fontSize: 9,
                    fontWeight: 900,
                    color: "#fff",
                    background: "#64748b",
                    padding: "2px 7px",
                    borderRadius: 999,
                  }}
                >
                  USED
                </span>
              )}
              {coupon.status === "expired" && (
                <span
                  style={{
                    fontSize: 9,
                    fontWeight: 900,
                    color: "#fff",
                    background: "#ef4444",
                    padding: "2px 7px",
                    borderRadius: 999,
                  }}
                >
                  EXPIRED
                </span>
              )}
            </div>

            <div
              style={{
                fontSize: 11,
                color: "#64748b",
                fontWeight: 500,
                marginBottom: 6,
                display: "flex",
                alignItems: "center",
                gap: 4,
              }}
            >
              <i className="fa-solid fa-store" style={{ fontSize: 9 }} />
              {coupon.brand} · {coupon.category}
            </div>

            {isActive && coupon.used !== undefined && coupon.total !== undefined && (
              <div
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  marginBottom: 4,
                }}
              >
                <div
                  style={{
                    flex: 1,
                    height: 4,
                    background: "#f1f5f9",
                    borderRadius: 999,
                    overflow: "hidden",
                  }}
                >
                  <div
                    style={{
                      width: `${(coupon.used / coupon.total) * 100}%`,
                      height: "100%",
                      background: accentColor,
                      borderRadius: 999,
                    }}
                  />
                </div>
                <span style={{ fontSize: 10, color: "#64748b", fontWeight: 600, flexShrink: 0 }}>
                  {coupon.used}/{coupon.total} used
                </span>
              </div>
            )}
          </div>
        </div>

        {expanded && (
          <div
            style={{
              marginTop: 12,
              padding: "10px 12px",
              background: "#f8fafc",
              borderRadius: 10,
              fontSize: 12,
              color: "#475569",
              lineHeight: 1.6,
            }}
          >
            {coupon.desc}
            {coupon.minOrder && (
              <div
                style={{
                  marginTop: 6,
                  display: "flex",
                  alignItems: "center",
                  gap: 4,
                  fontSize: 11,
                  color: accentColor,
                  fontWeight: 700,
                }}
              >
                <i className="fa-solid fa-circle-info" style={{ fontSize: 10 }} />
                {coupon.minOrder}
              </div>
            )}
          </div>
        )}
      </div>

      {/* Divider with notches */}
      <div
        style={{
          position: "relative",
          margin: "14px 0 0",
          height: 1,
          overflow: "visible",
        }}
      >
        <div
          style={{
            position: "absolute",
            inset: 0,
            borderTop: "1.5px dashed #e2e8f0",
          }}
        />
        {[-1, 1].map((side) => (
          <div
            key={side}
            style={{
              position: "absolute",
              top: "50%",
              [side === -1 ? "left" : "right"]: -12,
              transform: "translateY(-50%)",
              width: 22,
              height: 22,
              borderRadius: "50%",
              background: "#f8fafc",
              border: "1px solid #f1f5f9",
            }}
          />
        ))}
      </div>

      {/* Bottom: code + actions */}
      <div
        style={{
          padding: "12px 16px 14px",
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
        }}
      >
        <div>
          <div style={{ fontSize: 9, color: "#94a3b8", fontWeight: 700, marginBottom: 2 }}>
            COUPON CODE
          </div>
          <div
            style={{
              fontSize: 15,
              fontWeight: 900,
              color: isActive ? accentColor : "#94a3b8",
              letterSpacing: 1.5,
            }}
          >
            {coupon.code}
          </div>
          <div
            style={{
              fontSize: 10,
              color: "#94a3b8",
              marginTop: 2,
              display: "flex",
              alignItems: "center",
              gap: 3,
            }}
          >
            <i className="fa-regular fa-clock" style={{ fontSize: 9 }} />
            Exp: {coupon.expiry}
          </div>
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
          <button
            onClick={() => setExpanded(!expanded)}
            style={{
              padding: "7px 10px",
              borderRadius: 10,
              border: "1px solid #e2e8f0",
              background: "transparent",
              cursor: "pointer",
              fontFamily: "inherit",
              fontSize: 11,
              fontWeight: 700,
              color: "#64748b",
              display: "flex",
              alignItems: "center",
              gap: 4,
            }}
          >
            <i
              className={`fa-solid ${expanded ? "fa-chevron-up" : "fa-chevron-down"}`}
              style={{ fontSize: 10 }}
            />
            {expanded ? "Less" : "Details"}
          </button>

          {isActive && (
            <button
              onClick={copyCode}
              style={{
                padding: "7px 14px",
                borderRadius: 10,
                border: "none",
                background: copied ? "#10b981" : accentColor,
                cursor: "pointer",
                fontFamily: "inherit",
                fontSize: 11,
                fontWeight: 800,
                color: "#fff",
                display: "flex",
                alignItems: "center",
                gap: 5,
                transition: "background 0.2s",
                boxShadow: `0 4px 10px ${accentColor}40`,
              }}
            >
              <i
                className={`fa-solid ${copied ? "fa-check" : "fa-copy"}`}
                style={{ fontSize: 10 }}
              />
              {copied ? "Copied!" : "Copy"}
            </button>
          )}
        </div>
      </div>
    </div>
  );
}

export default function CouponsPage() {
  const [activeFilter, setActiveFilter] = useState<FilterTab>("active");

  const filtered = COUPONS.filter((c) => c.status === activeFilter);
  const activeCnt = COUPONS.filter((c) => c.status === "active").length;

  return (
    <div
      style={{
        minHeight: "100%",
        background: "#f8fafc",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
        paddingBottom: 24,
      }}
    >
      {/* Header */}
      <div
        style={{
          background: `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`,
          padding: "20px 16px 28px",
        }}
      >
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            marginBottom: 16,
          }}
        >
          <div>
            <h1 style={{ fontSize: 22, fontWeight: 900, color: "#fff", margin: 0 }}>
              My Coupons
            </h1>
            <p style={{ fontSize: 12, color: "rgba(255,255,255,0.6)", margin: "3px 0 0", fontWeight: 500 }}>
              Savings just for you
            </p>
          </div>
          <div
            style={{
              background: ORANGE,
              borderRadius: 14,
              padding: "8px 14px",
              display: "flex",
              alignItems: "center",
              gap: 6,
              boxShadow: `0 4px 12px ${ORANGE}50`,
            }}
          >
            <i className="fa-solid fa-ticket" style={{ fontSize: 14, color: "#fff" }} />
            <span style={{ fontSize: 14, fontWeight: 900, color: "#fff" }}>
              {activeCnt} Active
            </span>
          </div>
        </div>

        {/* Search */}
        <div
          style={{
            background: "rgba(255,255,255,0.12)",
            borderRadius: 12,
            padding: "10px 14px",
            display: "flex",
            alignItems: "center",
            gap: 8,
            border: "1px solid rgba(255,255,255,0.15)",
          }}
        >
          <i className="fa-solid fa-magnifying-glass" style={{ fontSize: 13, color: "rgba(255,255,255,0.5)" }} />
          <input
            placeholder="Search or enter coupon code..."
            style={{
              flex: 1,
              border: "none",
              outline: "none",
              background: "transparent",
              fontSize: 13,
              color: "#fff",
              fontFamily: "inherit",
            }}
          />
        </div>
      </div>

      {/* Filter tabs */}
      <div
        style={{
          background: "#fff",
          display: "flex",
          borderBottom: "1px solid #f1f5f9",
        }}
      >
        {(["active", "used", "expired"] as FilterTab[]).map((tab) => {
          const count = COUPONS.filter((c) => c.status === tab).length;
          const isActive = activeFilter === tab;
          return (
            <button
              key={tab}
              onClick={() => setActiveFilter(tab)}
              style={{
                flex: 1,
                padding: "13px 0",
                border: "none",
                background: "transparent",
                cursor: "pointer",
                fontFamily: "inherit",
                fontSize: 12,
                fontWeight: isActive ? 800 : 500,
                color: isActive ? GREEN : "#94a3b8",
                borderBottom: isActive ? `2px solid ${GREEN}` : "2px solid transparent",
                transition: "all 0.15s",
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                gap: 5,
              }}
            >
              {tab === "active" ? "Active" : tab === "used" ? "Used" : "Expired"}
              <span
                style={{
                  background: isActive ? `${GREEN}18` : "#f1f5f9",
                  color: isActive ? GREEN : "#94a3b8",
                  borderRadius: 999,
                  padding: "1px 7px",
                  fontSize: 10,
                  fontWeight: 800,
                }}
              >
                {count}
              </span>
            </button>
          );
        })}
      </div>

      {/* Coupon list */}
      <div style={{ padding: "16px 16px 8px", display: "flex", flexDirection: "column", gap: 12 }}>
        {filtered.length === 0 ? (
          <div
            style={{
              textAlign: "center",
              padding: "48px 24px",
              color: "#94a3b8",
            }}
          >
            <i className="fa-solid fa-ticket" style={{ fontSize: 40, marginBottom: 12, opacity: 0.3 }} />
            <div style={{ fontSize: 14, fontWeight: 700 }}>
              No {activeFilter} coupons
            </div>
            <div style={{ fontSize: 12, marginTop: 4 }}>
              Use your Byahe365 app to earn more coupons
            </div>
          </div>
        ) : (
          filtered.map((coupon) => (
            <CouponCard key={coupon.id} coupon={coupon} />
          ))
        )}
      </div>
    </div>
  );
}
