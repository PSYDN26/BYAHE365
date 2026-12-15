import { Compass, Sparkles, HeartHandshake } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";
import GlassCard from "../GlassCard";

export default function CommunitySlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";

  const cards = [
    {
      icon: Compass,
      keyword: "Discover",
      desc: "Hidden gems, local spots, cultural landmarks — all in one app",
      gradient: "linear-gradient(135deg, rgba(30,58,95,0.8), rgba(15,92,77,0.6))",
    },
    {
      icon: Sparkles,
      keyword: "Experience",
      desc: "Book a tricycle ride, reserve a table, buy a festival ticket — instantly",
      gradient: "linear-gradient(135deg, rgba(234,179,8,0.20), rgba(15,92,77,0.5))",
    },
    {
      icon: HeartHandshake,
      keyword: "Support Local",
      desc: "Every booking keeps revenue in Calapan — restaurants, drivers, guides",
      gradient: "linear-gradient(135deg, rgba(15,92,77,0.6), rgba(234,179,8,0.15))",
    },
  ];

  return (
    <GradientBackground
      style={{ padding: pad }}
      orbs={[
        { top: "10%", left: "15%", size: 260, color: "rgba(234,179,8,0.10)", blur: 55 },
        { bottom: "-80px", right: "10%", size: 300, color: "rgba(15,92,77,0.18)", blur: 55 },
      ]}
    >
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 20 : 16 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <HeartHandshake size={18} color={V3_THEME.goldLight} />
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

      {/* Three keyword cards in a row */}
      <div style={{ flex: 1, display: "flex", gap: fullscreen ? 24 : 16, alignItems: "stretch" }}>
        {cards.map((card, i) => (
          <GlassCard
            key={i}
            padding={fullscreen ? "32px 28px" : "22px 20px"}
            radius={16}
            glow={i === 2}
            style={{
              flex: 1, display: "flex", flexDirection: "column",
              animationDelay: `${0.3 + i * 0.1}s`,
            }}
          >
            {/* Icon */}
            <div style={{
              width: fullscreen ? 56 : 44, height: fullscreen ? 56 : 44, borderRadius: 14,
              background: card.gradient,
              border: "1px solid rgba(234,179,8,0.25)",
              display: "flex", alignItems: "center", justifyContent: "center",
              marginBottom: 20,
            }}>
              <card.icon size={fullscreen ? 28 : 22} color={V3_THEME.goldLight} strokeWidth={1.8} />
            </div>

            {/* Keyword */}
            <div style={{
              fontSize: fullscreen ? 26 : 18, fontWeight: 700, fontFamily: V3_THEME.headingFont,
              color: V3_THEME.textPrimary, marginBottom: 10,
            }}>
              {card.keyword}
            </div>

            {/* Description */}
            <div style={{
              fontSize: fullscreen ? 14 : 11, lineHeight: 1.5,
              color: V3_THEME.textSecondary, flex: 1,
            }}>
              {card.desc}
            </div>
          </GlassCard>
        ))}
      </div>
    </GradientBackground>
  );
}
