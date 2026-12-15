import { useEffect, useRef } from "react";
import { useNavigate } from "../lib/router";
import { useAuth } from "../lib/AuthContext";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const FEATURES = [
  { icon: "fa-car-side", label: "Rides" },
  { icon: "fa-utensils", label: "Food" },
  { icon: "fa-basket-shopping", label: "Mart" },
  { icon: "fa-receipt", label: "Bills" },
];

export default function SplashPage() {
  const { user, loading } = useAuth();
  const navigate = useNavigate();
  const redirected = useRef(false);

  useEffect(() => {
    if (!loading && user && !redirected.current) {
      redirected.current = true;
      navigate("/home", { replace: true });
    }
  }, [loading, user, navigate]);

  if (loading) return null;
  if (user) return null;

  return (
    <div
      style={{
        position: "fixed",
        inset: 0,
        display: "flex",
        flexDirection: "column",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
        overflow: "hidden",
      }}
    >
      {/* Background */}
      <div
        style={{
          position: "absolute",
          inset: 0,
          background: `linear-gradient(160deg, ${GREEN} 0%, #083328 55%, #051f17 100%)`,
        }}
      />

      {/* Decorative circles */}
      <div
        style={{
          position: "absolute",
          top: -120,
          right: -80,
          width: 340,
          height: 340,
          borderRadius: "50%",
          background: "rgba(255,255,255,0.04)",
          pointerEvents: "none",
        }}
      />
      <div
        style={{
          position: "absolute",
          top: 60,
          right: -40,
          width: 180,
          height: 180,
          borderRadius: "50%",
          background: "rgba(255,255,255,0.03)",
          pointerEvents: "none",
        }}
      />
      <div
        style={{
          position: "absolute",
          bottom: 180,
          left: -60,
          width: 220,
          height: 220,
          borderRadius: "50%",
          background: `rgba(247,148,29,0.08)`,
          pointerEvents: "none",
        }}
      />

      {/* Content */}
      <div
        style={{
          position: "relative",
          zIndex: 1,
          flex: 1,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          justifyContent: "center",
          padding: "0 24px",
          paddingTop: "env(safe-area-inset-top)",
        }}
      >
        {/* Logo lockup */}
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            alignItems: "center",
            gap: 16,
            marginBottom: 24,
          }}
        >
          <div
            style={{
              width: 96,
              height: 96,
              borderRadius: 28,
              background: "rgba(255,255,255,0.1)",
              border: "1.5px solid rgba(255,255,255,0.2)",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              backdropFilter: "blur(12px)",
              boxShadow: "0 16px 48px rgba(0,0,0,0.3)",
            }}
          >
            <img
              src="/icons/ByaheOfficialLogo.svg"
              alt="Byahe365"
              style={{ width: 60, height: 60, objectFit: "contain" }}
            />
          </div>

          <div>
            <div
              style={{
                fontWeight: 900,
                fontSize: 42,
                color: "#fff",
                letterSpacing: -1,
                textAlign: "center",
                lineHeight: 1,
              }}
            >
              Byahe<span style={{ color: ORANGE }}>365</span>
            </div>
            <div
              style={{
                fontSize: 14,
                color: "rgba(255,255,255,0.6)",
                textAlign: "center",
                fontWeight: 500,
                marginTop: 6,
              }}
            >
              Your daily journey partner
            </div>
          </div>
        </div>

        {/* Feature pills */}
        <div
          style={{
            display: "flex",
            gap: 8,
            marginBottom: 40,
            flexWrap: "wrap",
            justifyContent: "center",
          }}
        >
          {FEATURES.map((f) => (
            <div
              key={f.label}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 6,
                background: "rgba(255,255,255,0.1)",
                border: "1px solid rgba(255,255,255,0.15)",
                borderRadius: 999,
                padding: "7px 14px",
                backdropFilter: "blur(8px)",
              }}
            >
              <i
                className={`fa-solid ${f.icon}`}
                style={{ fontSize: 12, color: ORANGE }}
              />
              <span
                style={{ fontSize: 12, fontWeight: 700, color: "rgba(255,255,255,0.85)" }}
              >
                {f.label}
              </span>
            </div>
          ))}
        </div>
      </div>

      {/* Bottom CTA */}
      <div
        style={{
          position: "relative",
          zIndex: 1,
          padding: "0 24px",
          paddingBottom:
            "max(40px, calc(env(safe-area-inset-bottom, 0px) + 32px))",
        }}
      >
        {/* Frosted card */}
        <div
          style={{
            background: "rgba(255,255,255,0.07)",
            border: "1px solid rgba(255,255,255,0.12)",
            borderRadius: 28,
            padding: "28px 24px",
            backdropFilter: "blur(20px)",
          }}
        >
          <div
            style={{
              fontSize: 20,
              fontWeight: 900,
              color: "#fff",
              textAlign: "center",
              marginBottom: 6,
            }}
          >
            Get started today
          </div>
          <div
            style={{
              fontSize: 13,
              color: "rgba(255,255,255,0.55)",
              textAlign: "center",
              marginBottom: 24,
              fontWeight: 500,
            }}
          >
            Join thousands of riders across the Philippines
          </div>

          <button
            onClick={() => navigate("/register")}
            style={{
              width: "100%",
              padding: "16px",
              borderRadius: 16,
              border: "none",
              background: ORANGE,
              color: "#fff",
              fontSize: 16,
              fontWeight: 900,
              cursor: "pointer",
              fontFamily: "inherit",
              marginBottom: 12,
              boxShadow: `0 8px 24px ${ORANGE}50`,
              letterSpacing: 0.2,
            }}
          >
            Create Account
          </button>

          <button
            onClick={() => navigate("/login")}
            style={{
              width: "100%",
              padding: "15px",
              borderRadius: 16,
              border: "1.5px solid rgba(255,255,255,0.25)",
              background: "transparent",
              color: "#fff",
              fontSize: 16,
              fontWeight: 700,
              cursor: "pointer",
              fontFamily: "inherit",
            }}
          >
            Sign In
          </button>
        </div>
      </div>
    </div>
  );
}
