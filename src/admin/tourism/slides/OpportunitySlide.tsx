import { Ship, ArrowRight, Users } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";
import GlassCard from "../GlassCard";

export default function OpportunitySlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";

  return (
    <GradientBackground
      style={{ padding: pad }}
      orbs={[
        { top: "-60px", right: "20%", size: 200, color: "rgba(234,179,8,0.12)", blur: 50 },
        { bottom: "-80px", left: "-40px", size: 300, color: "rgba(15,92,77,0.20)", blur: 60 },
      ]}
    >
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 24 : 18 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <Ship size={18} color={V3_THEME.goldLight} />
        </div>
        <div style={{ fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold, textTransform: "uppercase", letterSpacing: 2 }}>
          {slide.chapterLabel} · Slide {slide.chapter} of 10
        </div>
      </div>

      {/* Two-column layout: text left, hero image right */}
      <div style={{ display: "flex", flex: 1, gap: fullscreen ? 40 : 24, alignItems: "center" }}>
        {/* Left: Title + keywords */}
        <div style={{ flex: 1, display: "flex", flexDirection: "column" }}>
          <h1
            className="v3-anim-fade-up"
            style={{
              fontFamily: V3_THEME.headingFont, fontWeight: 700,
              fontSize: fullscreen ? 46 : 30, lineHeight: 1.12,
              margin: 0, marginBottom: 14, animationDelay: "0.1s",
            }}
          >
            {slide.title}
          </h1>
          <p
            className="v3-anim-fade-up"
            style={{
              fontFamily: V3_THEME.bodyFont, fontSize: fullscreen ? 20 : 15,
              color: V3_THEME.textSecondary, margin: 0, marginBottom: 32,
              animationDelay: "0.2s",
            }}
          >
            {slide.subtitle}
          </p>

          {/* Two big stat statements */}
          <div className="v3-anim-fade-up" style={{ display: "flex", flexDirection: "column", gap: 16, animationDelay: "0.3s" }}>
            <GlassCard padding="24px 28px" radius={14}>
              <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
                <Users size={32} color={V3_THEME.goldLight} strokeWidth={1.8} />
                <div>
                  <div style={{ fontSize: fullscreen ? 28 : 20, fontWeight: 700, fontFamily: V3_THEME.headingFont, color: V3_THEME.textPrimary }}>
                    Thousands Pass Through
                  </div>
                  <div style={{ fontSize: fullscreen ? 13 : 11, color: V3_THEME.textMuted, marginTop: 2 }}>
                    Batangas → Calapan ferry route
                  </div>
                </div>
              </div>
            </GlassCard>

            <GlassCard padding="24px 28px" radius={14} style={{ borderLeft: `3px solid ${V3_THEME.gold}` }}>
              <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
                <ArrowRight size={32} color={V3_THEME.emeraldLight} strokeWidth={1.8} />
                <div>
                  <div style={{ fontSize: fullscreen ? 28 : 20, fontWeight: 700, fontFamily: V3_THEME.headingFont, color: V3_THEME.textPrimary }}>
                    Few Stay
                  </div>
                  <div style={{ fontSize: fullscreen ? 13 : 11, color: V3_THEME.textMuted, marginTop: 2 }}>
                    That gap is our market
                  </div>
                </div>
              </div>
            </GlassCard>
          </div>
        </div>

        {/* Right: Hero image */}
        <div
          className="v3-anim-scale-in"
          style={{
            flex: 1, maxWidth: "55%", animationDelay: "0.2s",
            borderRadius: 16, overflow: "hidden",
            boxShadow: "0 20px 60px rgba(0,0,0,0.4)",
            position: "relative", height: fullscreen ? 400 : 280,
          }}
        >
          <img
            src="/20251213075738_ffc0b2d3.png"
            alt="Byahe365 travel experience in Calapan City"
            style={{ width: "100%", height: "100%", objectFit: "cover" }}
          />
          <div style={{
            position: "absolute", inset: 0,
            background: "linear-gradient(to top, rgba(15,31,53,0.8) 0%, rgba(15,31,53,0.1) 50%, transparent 100%)",
            pointerEvents: "none",
          }} />
          {/* Ferry route overlay */}
          <svg style={{ position: "absolute", inset: 0, width: "100%", height: "100%", pointerEvents: "none" }}>
            <defs>
              <marker id="arrowhead" markerWidth="8" markerHeight="6" refX="7" refY="3" orient="auto">
                <polygon points="0 0, 8 3, 0 6" fill={V3_THEME.goldLight} />
              </marker>
            </defs>
            <path
              d="M 20 220 Q 120 160 200 100"
              stroke={V3_THEME.goldLight}
              strokeWidth="2"
              fill="none"
              strokeDasharray="6 4"
              markerEnd="url(#arrowhead)"
              opacity="0.8"
            />
          </svg>
          <div style={{
            position: "absolute", bottom: 16, left: 16,
            padding: "6px 12px", borderRadius: 8,
            background: "rgba(0,0,0,0.5)", backdropFilter: "blur(8px)",
            fontSize: fullscreen ? 12 : 10, color: V3_THEME.textPrimary, fontWeight: 600,
          }}>
            Calapan City · Oriental Mindoro
          </div>
        </div>
      </div>
    </GradientBackground>
  );
}
