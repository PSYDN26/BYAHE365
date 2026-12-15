import { Landmark, UtensilsCrossed, Sailboat, Bike, Ticket } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";
import GlassCard from "../GlassCard";

export default function ExplorerPassSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";

  const vouchers = [
    { icon: Landmark, label: "Museum Entry" },
    { icon: UtensilsCrossed, label: "Restaurant Discount" },
    { icon: Sailboat, label: "Boat Tour" },
    { icon: Bike, label: "Tricycle Ride" },
  ];

  return (
    <GradientBackground
      style={{ padding: pad }}
      orbs={[
        { top: "10%", right: "15%", size: 280, color: "rgba(234,179,8,0.12)", blur: 60 },
        { bottom: "-80px", left: "10%", size: 300, color: "rgba(15,92,77,0.18)", blur: 55 },
      ]}
    >
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 20 : 16 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <Ticket size={18} color={V3_THEME.goldLight} />
        </div>
        <div style={{ fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold, textTransform: "uppercase", letterSpacing: 2 }}>
          {slide.chapterLabel} · Slide {slide.chapter} of 10
        </div>
      </div>

      <h1 className="v3-anim-fade-up" style={{
        fontFamily: V3_THEME.headingFont, fontWeight: 700,
        fontSize: fullscreen ? 40 : 28, margin: 0, marginBottom: 6, animationDelay: "0.1s",
      }}>
        {slide.title}
      </h1>
      <p className="v3-anim-fade-up" style={{
        fontSize: fullscreen ? 18 : 13, color: V3_THEME.textSecondary, margin: 0, marginBottom: 28, animationDelay: "0.2s",
      }}>
        {slide.subtitle}
      </p>

      {/* Two-column: pass card left, voucher list right */}
      <div style={{ flex: 1, display: "flex", gap: fullscreen ? 36 : 24, alignItems: "center" }}>
        {/* Left: Premium pass card */}
        <div className="v3-anim-scale-in" style={{ flex: "0 0 auto", animationDelay: "0.3s" }}>
          <div style={{
            width: fullscreen ? 320 : 240,
            borderRadius: 20,
            background: `linear-gradient(135deg, ${V3_THEME.navy} 0%, ${V3_THEME.emerald} 100%)`,
            border: `2px solid ${V3_THEME.gold}`,
            boxShadow: `0 12px 40px rgba(0,0,0,0.35), 0 0 60px rgba(234,179,8,0.15)`,
            padding: fullscreen ? "32px 28px" : "24px 20px",
            display: "flex", flexDirection: "column", gap: 16,
            position: "relative", overflow: "hidden",
          }}>
            {/* Sheen effect */}
            <div style={{
              position: "absolute", top: "-50%", right: "-30%",
              width: 200, height: 200, borderRadius: "50%",
              background: "rgba(234,179,8,0.08)", filter: "blur(30px)", pointerEvents: "none",
            }} />

            <div style={{ position: "relative", zIndex: 1 }}>
              <div style={{
                fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold,
                textTransform: "uppercase", letterSpacing: 3, marginBottom: 8,
              }}>
                Calapan · Official
              </div>
              <div style={{
                fontSize: fullscreen ? 26 : 20, fontWeight: 700, fontFamily: V3_THEME.headingFont,
                color: V3_THEME.textPrimary, lineHeight: 1.2, marginBottom: 4,
              }}>
                Explorer Pass
              </div>
              <div style={{ fontSize: fullscreen ? 13 : 10, color: V3_THEME.textSecondary }}>
                All-Access · Valid 3 Days
              </div>
            </div>

            {/* QR placeholder box */}
            <div style={{
              alignSelf: "center", width: fullscreen ? 120 : 90, height: fullscreen ? 120 : 90,
              borderRadius: 12, background: "rgba(255,255,255,0.95)",
              display: "flex", alignItems: "center", justifyContent: "center",
              position: "relative", zIndex: 1,
            }}>
              <Ticket size={fullscreen ? 48 : 36} color={V3_THEME.navy} strokeWidth={1.5} />
            </div>

            {/* Price badge */}
            <div style={{
              alignSelf: "center", padding: "8px 24px", borderRadius: 20,
              background: V3_THEME.gold, color: V3_THEME.navyDeep,
              fontSize: fullscreen ? 22 : 16, fontWeight: 700, fontFamily: V3_THEME.headingFont,
              position: "relative", zIndex: 1,
            }}>
              ₱365
            </div>
          </div>
        </div>

        {/* Right: Voucher list */}
        <div className="v3-anim-fade-up" style={{ flex: 1, display: "flex", flexDirection: "column", gap: 14, animationDelay: "0.4s" }}>
          <div style={{
            fontSize: fullscreen ? 12 : 10, fontWeight: 700, color: V3_THEME.gold,
            textTransform: "uppercase", letterSpacing: 2, marginBottom: 4,
          }}>
            Included Vouchers
          </div>
          {vouchers.map((v, i) => (
            <GlassCard key={i} padding={fullscreen ? "18px 24px" : "14px 18px"} radius={12} style={{ display: "flex", alignItems: "center", gap: 14 }}>
              <div style={{
                width: fullscreen ? 44 : 36, height: fullscreen ? 44 : 36, borderRadius: 10,
                background: "rgba(234,179,8,0.12)", border: "1px solid rgba(234,179,8,0.25)",
                display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
              }}>
                <v.icon size={fullscreen ? 22 : 18} color={V3_THEME.goldLight} strokeWidth={1.8} />
              </div>
              <div style={{ fontSize: fullscreen ? 16 : 13, fontWeight: 600, color: V3_THEME.textPrimary }}>
                {v.label}
              </div>
              <div style={{
                marginLeft: "auto", padding: "4px 12px", borderRadius: 8,
                background: "rgba(15,92,77,0.25)", border: "1px solid rgba(22,163,74,0.30)",
                fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.emeraldLight,
              }}>
                INCLUDED
              </div>
            </GlassCard>
          ))}
        </div>
      </div>
    </GradientBackground>
  );
}
