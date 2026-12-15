import { useState } from "react";
import { useAuth } from "../lib/AuthContext";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const TABS = [
  { id: "scan", label: "Scan", icon: "fa-camera" },
  { id: "my-qr", label: "My QR", icon: "fa-qrcode" },
] as const;

type Tab = (typeof TABS)[number]["id"];

export default function QRPage() {
  const { user } = useAuth();
  const [activeTab, setActiveTab] = useState<Tab>("scan");

  return (
    <div
      style={{
        minHeight: "100%",
        background: "#0a0a0a",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
        display: "flex",
        flexDirection: "column",
      }}
    >
      {/* Header */}
      <div
        style={{
          padding: "20px 16px 0",
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
        }}
      >
        <h1 style={{ fontSize: 20, fontWeight: 900, color: "#fff", margin: 0 }}>
          QR Scanner
        </h1>
        <button
          style={{
            width: 36,
            height: 36,
            borderRadius: "50%",
            border: "1px solid rgba(255,255,255,0.15)",
            background: "rgba(255,255,255,0.08)",
            cursor: "pointer",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          <i className="fa-solid fa-bolt" style={{ fontSize: 14, color: "#fff" }} />
        </button>
      </div>

      {/* Tab switcher */}
      <div
        style={{
          display: "flex",
          margin: "16px 16px 0",
          background: "rgba(255,255,255,0.08)",
          borderRadius: 12,
          padding: 4,
        }}
      >
        {TABS.map((tab) => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id)}
            style={{
              flex: 1,
              padding: "9px 0",
              borderRadius: 9,
              border: "none",
              background:
                activeTab === tab.id ? "#fff" : "transparent",
              cursor: "pointer",
              fontFamily: "inherit",
              fontSize: 13,
              fontWeight: 700,
              color: activeTab === tab.id ? "#0f172a" : "rgba(255,255,255,0.5)",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              gap: 6,
              transition: "all 0.2s",
            }}
          >
            <i className={`fa-solid ${tab.icon}`} style={{ fontSize: 13 }} />
            {tab.label}
          </button>
        ))}
      </div>

      {activeTab === "scan" ? (
        <ScanView />
      ) : (
        <MyQRView user={user} />
      )}
    </div>
  );
}

function ScanView() {
  const [scanning, setScanning] = useState(false);

  return (
    <div
      style={{
        flex: 1,
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        padding: "24px 16px 32px",
      }}
    >
      {/* Viewfinder */}
      <div
        style={{
          width: "100%",
          maxWidth: 320,
          aspectRatio: "1",
          borderRadius: 28,
          overflow: "hidden",
          position: "relative",
          background: "#111",
          marginBottom: 24,
        }}
      >
        {/* Corner brackets */}
        {[
          { top: 16, left: 16, borderTop: `3px solid ${GREEN}`, borderLeft: `3px solid ${GREEN}` },
          { top: 16, right: 16, borderTop: `3px solid ${GREEN}`, borderRight: `3px solid ${GREEN}` },
          { bottom: 16, left: 16, borderBottom: `3px solid ${GREEN}`, borderLeft: `3px solid ${GREEN}` },
          { bottom: 16, right: 16, borderBottom: `3px solid ${GREEN}`, borderRight: `3px solid ${GREEN}` },
        ].map((style, i) => (
          <div
            key={i}
            style={{
              position: "absolute",
              width: 28,
              height: 28,
              borderRadius: 4,
              zIndex: 2,
              ...style,
            }}
          />
        ))}

        {/* Scan line animation */}
        {scanning && (
          <div
            style={{
              position: "absolute",
              left: 16,
              right: 16,
              height: 2,
              background: `linear-gradient(90deg, transparent, ${GREEN}, transparent)`,
              boxShadow: `0 0 8px ${GREEN}`,
              zIndex: 3,
              animation: "scanline 1.8s ease-in-out infinite",
            }}
          />
        )}

        {/* Placeholder content */}
        <div
          style={{
            position: "absolute",
            inset: 0,
            display: "flex",
            flexDirection: "column",
            alignItems: "center",
            justifyContent: "center",
            gap: 12,
          }}
        >
          <div
            style={{
              width: 64,
              height: 64,
              borderRadius: "50%",
              background: "rgba(255,255,255,0.06)",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
            }}
          >
            <i
              className="fa-solid fa-camera"
              style={{ fontSize: 28, color: "rgba(255,255,255,0.3)" }}
            />
          </div>
          <span
            style={{
              fontSize: 12,
              color: "rgba(255,255,255,0.3)",
              fontWeight: 600,
              textAlign: "center",
              padding: "0 24px",
            }}
          >
            Camera access needed to scan
          </span>
        </div>
      </div>

      <style>{`
        @keyframes scanline {
          0% { top: 16px; }
          50% { top: calc(100% - 16px); }
          100% { top: 16px; }
        }
      `}</style>

      <p
        style={{
          fontSize: 13,
          color: "rgba(255,255,255,0.45)",
          textAlign: "center",
          margin: "0 0 24px",
          lineHeight: 1.6,
          fontWeight: 500,
        }}
      >
        Point your camera at a Byahe365 QR code to pay,
        redeem coupons, or verify bookings.
      </p>

      <button
        onClick={() => setScanning(!scanning)}
        style={{
          width: "100%",
          maxWidth: 280,
          padding: "16px",
          borderRadius: 16,
          border: "none",
          background: scanning
            ? "rgba(255,255,255,0.12)"
            : `linear-gradient(135deg, ${GREEN}, #1a7a67)`,
          color: "#fff",
          fontSize: 15,
          fontWeight: 800,
          cursor: "pointer",
          fontFamily: "inherit",
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          gap: 8,
          boxShadow: scanning ? "none" : `0 8px 24px ${GREEN}50`,
          transition: "all 0.2s",
        }}
      >
        <i className={`fa-solid ${scanning ? "fa-stop" : "fa-camera"}`} />
        {scanning ? "Stop Scanning" : "Open Camera"}
      </button>

      {/* Quick actions */}
      <div
        style={{
          width: "100%",
          marginTop: 28,
          display: "grid",
          gridTemplateColumns: "1fr 1fr",
          gap: 10,
        }}
      >
        {[
          { icon: "fa-ticket", label: "Redeem Coupon", color: ORANGE },
          { icon: "fa-money-bill-wave", label: "Pay Merchant", color: GREEN },
          { icon: "fa-calendar-check", label: "Check-in", color: "#6366f1" },
          { icon: "fa-star", label: "Rate Service", color: "#f59e0b" },
        ].map((action) => (
          <button
            key={action.label}
            style={{
              background: "rgba(255,255,255,0.06)",
              border: "1px solid rgba(255,255,255,0.1)",
              borderRadius: 14,
              padding: "14px 12px",
              cursor: "pointer",
              fontFamily: "inherit",
              display: "flex",
              alignItems: "center",
              gap: 8,
              color: "#fff",
            }}
          >
            <div
              style={{
                width: 32,
                height: 32,
                borderRadius: 8,
                background: `${action.color}20`,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                flexShrink: 0,
              }}
            >
              <i
                className={`fa-solid ${action.icon}`}
                style={{ fontSize: 14, color: action.color }}
              />
            </div>
            <span style={{ fontSize: 12, fontWeight: 700 }}>{action.label}</span>
          </button>
        ))}
      </div>
    </div>
  );
}

function MyQRView({ user }: { user: { display_name?: string; byahe_id?: string } | null }) {
  const byaheId = user?.byahe_id || "B365-0000-0000";
  const displayName = user?.display_name || "Byahero";

  return (
    <div
      style={{
        flex: 1,
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        padding: "24px 16px 40px",
      }}
    >
      {/* QR Card */}
      <div
        style={{
          background: "#fff",
          borderRadius: 28,
          padding: "28px 28px 24px",
          width: "100%",
          maxWidth: 320,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          boxShadow: "0 20px 60px rgba(0,0,0,0.4)",
        }}
      >
        {/* Logo */}
        <div style={{ display: "flex", alignItems: "center", gap: 6, marginBottom: 20 }}>
          <img
            src="/icons/ByaheOfficialLogo.svg"
            alt="Byahe365"
            style={{ width: 24, height: 24, objectFit: "contain" }}
          />
          <span style={{ fontWeight: 900, fontSize: 16, color: "#0f172a" }}>
            Byahe<span style={{ color: ORANGE }}>365</span>
          </span>
        </div>

        {/* QR grid (static visual) */}
        <div
          style={{
            width: 200,
            height: 200,
            borderRadius: 16,
            background: "#fff",
            border: "1px solid #f1f5f9",
            padding: 12,
            marginBottom: 16,
            position: "relative",
          }}
        >
          <QRVisual />
        </div>

        <div
          style={{
            fontSize: 16,
            fontWeight: 900,
            color: "#0f172a",
            marginBottom: 2,
          }}
        >
          {displayName}
        </div>
        <div
          style={{
            fontSize: 12,
            color: "#64748b",
            fontWeight: 700,
            letterSpacing: 1,
            marginBottom: 16,
          }}
        >
          {byaheId}
        </div>

        <div
          style={{
            background: `${GREEN}10`,
            borderRadius: 10,
            padding: "7px 16px",
            fontSize: 11,
            fontWeight: 700,
            color: GREEN,
            display: "flex",
            alignItems: "center",
            gap: 6,
          }}
        >
          <i className="fa-solid fa-shield-halved" style={{ fontSize: 11 }} />
          Byahe Verified Member
        </div>
      </div>

      <p
        style={{
          fontSize: 12,
          color: "rgba(255,255,255,0.35)",
          textAlign: "center",
          marginTop: 20,
          lineHeight: 1.6,
          fontWeight: 500,
        }}
      >
        Show this code to pay at partner merchants,
        redeem offers, or check in to services.
      </p>

      <button
        style={{
          marginTop: 16,
          padding: "12px 28px",
          borderRadius: 14,
          border: "1px solid rgba(255,255,255,0.15)",
          background: "rgba(255,255,255,0.08)",
          color: "#fff",
          fontSize: 13,
          fontWeight: 700,
          cursor: "pointer",
          fontFamily: "inherit",
          display: "flex",
          alignItems: "center",
          gap: 8,
        }}
      >
        <i className="fa-solid fa-arrow-down-to-bracket" style={{ fontSize: 14 }} />
        Save to Gallery
      </button>
    </div>
  );
}

function QRVisual() {
  const seed = [
    [1,1,1,0,1,0,0,1,1,1,1],
    [1,0,1,0,0,1,0,0,1,0,1],
    [1,0,1,1,0,0,1,0,1,0,1],
    [1,1,1,0,1,1,0,1,1,1,1],
    [0,0,0,1,0,0,1,0,0,0,0],
    [1,0,1,1,0,1,0,1,1,0,1],
    [0,1,0,0,1,0,1,0,0,1,0],
    [1,1,0,1,0,1,0,0,1,1,1],
    [1,0,1,0,0,0,1,0,1,0,1],
    [1,0,0,1,1,0,0,1,0,0,1],
    [1,1,1,0,1,1,0,1,1,1,1],
  ];
  const cellSize = (200 - 24) / 11;

  return (
    <svg
      width="100%"
      height="100%"
      viewBox={`0 0 ${11 * cellSize} ${11 * cellSize}`}
      style={{ display: "block" }}
    >
      {seed.map((row, r) =>
        row.map((cell, c) =>
          cell ? (
            <rect
              key={`${r}-${c}`}
              x={c * cellSize + 1}
              y={r * cellSize + 1}
              width={cellSize - 2}
              height={cellSize - 2}
              rx={2}
              fill="#0f172a"
            />
          ) : null
        )
      )}
    </svg>
  );
}
