import { Sunset } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";
import GlassCard from "../GlassCard";

export default function ClosingSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "0" : "0";

  return (
    <GradientBackground style={{ padding: pad }} variant="gold">
      {/* Full-bleed sunset image */}
      <div style={{ position: "absolute", inset: 0, zIndex: 0 }}>
        <img
          src="/calapan-sunset-closing.webp"
          alt="Calapan coastline at sunset"
          style={{ width: "100%", height: "100%", objectFit: "cover", opacity: 0.85 }}
        />
        <div style={{
          position: "absolute", inset: 0,
          background: `linear-gradient(to bottom, rgba(15,31,53,0.50) 0%, rgba(15,31,53,0.30) 40%, rgba(15,31,53,0.85) 100%)`,
        }} />
      </div>

      {/* Content overlay */}
      <div style={{
        position: "relative", zIndex: 1, flex: 1, display: "flex", flexDirection: "column",
        justifyContent: "center", alignItems: "center", textAlign: "center",
        padding: fullscreen ? "48px 64px" : "28px 36px",
      }}>
        {/* Chapter label */}
        <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 36 : 24 }}>
          <div style={{
            width: 36, height: 36, borderRadius: 10,
            background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
            display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
          }}>
            <Sunset size={18} color={V3_THEME.goldLight} />
          </div>
          <div style={{ fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold, textTransform: "uppercase", letterSpacing: 2 }}>
            {slide.chapterLabel} · Slide {slide.chapter} of 10
          </div>
        </div>

        {/* Main campaign title */}
        <h1 className="v3-anim-fade-up" style={{
          fontFamily: V3_THEME.headingFont, fontWeight: 700,
          fontSize: fullscreen ? 72 : 42, margin: 0, marginBottom: 12,
          color: V3_THEME.textPrimary, lineHeight: 1.1,
          textShadow: "0 2px 20px rgba(0,0,0,0.5)",
          animationDelay: "0.2s",
        }}>
          Explore Calapan
        </h1>

        {/* Gold underline */}
        <div className="v3-anim-fade-up" style={{
          width: fullscreen ? 120 : 80, height: 4, borderRadius: 2,
          background: `linear-gradient(90deg, transparent, ${V3_THEME.gold}, transparent)`,
          marginBottom: fullscreen ? 40 : 28, animationDelay: "0.3s",
        }} />

        {/* Campaign slogans in glass card */}
        <div className="v3-anim-fade-up" style={{ animationDelay: "0.4s" }}>
          <GlassCard
            padding={fullscreen ? "28px 48px" : "20px 28px"}
            radius={20}
            glow
            style={{ display: "flex", gap: fullscreen ? 32 : 18, flexWrap: "wrap", justifyContent: "center" }}
          >
            {["Eat Local", "Ride Local", "Shop Local", "Stay Local"].map((slogan, i) => (
              <div key={i} style={{
                fontSize: fullscreen ? 22 : 15, fontWeight: 700, fontFamily: V3_THEME.headingFont,
                color: i === 0 ? V3_THEME.goldLight : V3_THEME.textPrimary,
                textShadow: "0 1px 8px rgba(0,0,0,0.3)",
              }}>
                {slogan}
              </div>
            ))}
          </GlassCard>
        </div>

        {/* Thank you */}
        <div className="v3-anim-fade-up" style={{
          marginTop: fullscreen ? 48 : 32, fontSize: fullscreen ? 16 : 12,
          color: V3_THEME.textSecondary, fontWeight: 500, animationDelay: "0.5s",
        }}>
          Partner with us — make Calapan the model for smart tourism in the Philippines.
        </div>
      </div>
    </GradientBackground>
  );
}
