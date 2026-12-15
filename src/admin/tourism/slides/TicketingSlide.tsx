import { Zap, ShieldCheck, Leaf, ClipboardCheck } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";
import GlassCard from "../GlassCard";
import QRCard from "../QRCard";

export default function TicketingSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";
  const benefitSize = fullscreen ? 52 : 40;

  const benefits = [
    { icon: Zap, label: "Fast", desc: "Scan in seconds" },
    { icon: ShieldCheck, label: "Secure", desc: "Verified, can't be copied" },
    { icon: Leaf, label: "Paperless", desc: "Zero waste, always in pocket" },
  ];

  return (
    <GradientBackground
      style={{ padding: pad }}
      orbs={[
        { top: "5%", left: "10%", size: 250, color: "rgba(234,179,8,0.10)", blur: 60 },
        { bottom: "-60px", right: "10%", size: 280, color: "rgba(15,92,77,0.18)", blur: 55 },
      ]}
    >
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 20 : 16 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <ClipboardCheck size={18} color={V3_THEME.goldLight} />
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
        fontSize: fullscreen ? 18 : 13, color: V3_THEME.textSecondary, margin: 0, marginBottom: 24, animationDelay: "0.2s",
      }}>
        {slide.subtitle}
      </p>

      {/* Main content: QR card centered + benefits row below */}
      <div style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: fullscreen ? 32 : 20 }}>
        <div className="v3-anim-scale-in" style={{ animationDelay: "0.3s" }}>
          <QRCard
            title="Calapan Festival Ticket"
            subtitle="Scan at venue entrance · 1 Adult"
            animate
            style={fullscreen ? {} : { transform: "scale(0.82)" }}
          />
        </div>

        {/* Benefits row */}
        <div className="v3-anim-fade-up" style={{
          display: "flex", gap: fullscreen ? 24 : 16, animationDelay: "0.5s",
        }}>
          {benefits.map((b, i) => (
            <GlassCard key={i} padding={fullscreen ? "20px 28px" : "14px 20px"} radius={14} style={{ display: "flex", alignItems: "center", gap: 12 }}>
              <div style={{
                width: benefitSize, height: benefitSize, borderRadius: benefitSize * 0.25,
                background: "rgba(234,179,8,0.12)", border: "1px solid rgba(234,179,8,0.25)",
                display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
              }}>
                <b.icon size={benefitSize * 0.42} color={V3_THEME.goldLight} strokeWidth={1.8} />
              </div>
              <div>
                <div style={{ fontSize: fullscreen ? 18 : 14, fontWeight: 700, fontFamily: V3_THEME.headingFont, color: V3_THEME.textPrimary }}>
                  {b.label}
                </div>
                <div style={{ fontSize: fullscreen ? 12 : 10, color: V3_THEME.textMuted }}>
                  {b.desc}
                </div>
              </div>
            </GlassCard>
          ))}
        </div>
      </div>
    </GradientBackground>
  );
}
