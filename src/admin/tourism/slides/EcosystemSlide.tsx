import { Hotel, UtensilsCrossed, TramFront, Landmark, Compass, Palmtree } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";
import IconOrbit, { OrbitItem } from "../IconOrbit";

const ECOSYSTEM_ITEMS: OrbitItem[] = [
  { icon: Hotel, label: "Hotels", color: "gold" },
  { icon: UtensilsCrossed, label: "Restaurants", color: "emerald" },
  { icon: TramFront, label: "Transport", color: "gold" },
  { icon: Landmark, label: "Museums", color: "emerald" },
  { icon: Compass, label: "Guides", color: "gold" },
  { icon: Palmtree, label: "Resorts", color: "emerald" },
];

export default function EcosystemSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";
  const orbitRadius = fullscreen ? 220 : 150;
  const orbitItemSize = fullscreen ? 76 : 56;
  const centerSize = fullscreen ? 100 : 72;

  return (
    <GradientBackground
      style={{ padding: pad }}
      orbs={[
        { top: "20%", left: "50%", size: 400, color: "rgba(234,179,8,0.08)", blur: 80 },
        { bottom: "-100px", left: "-60px", size: 320, color: "rgba(15,92,77,0.20)", blur: 60 },
      ]}
    >
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 20 : 16 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <Compass size={18} color={V3_THEME.goldLight} />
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
        fontSize: fullscreen ? 18 : 13, color: V3_THEME.textSecondary, margin: 0, marginBottom: 16, animationDelay: "0.2s",
      }}>
        {slide.subtitle}
      </p>

      {/* Ecosystem diagram */}
      <div className="v3-anim-scale-in" style={{
        flex: 1, display: "flex", alignItems: "center", justifyContent: "center",
        animationDelay: "0.3s",
      }}>
        <IconOrbit
          items={ECOSYSTEM_ITEMS}
          radius={orbitRadius}
          itemSize={orbitItemSize}
          center={
            <div style={{
              width: centerSize, height: centerSize, borderRadius: "50%",
              background: `linear-gradient(135deg, ${V3_THEME.gold} 0%, ${V3_THEME.goldLight} 100%)`,
              display: "flex", alignItems: "center", justifyContent: "center",
              boxShadow: `0 0 40px rgba(234,179,8,0.40), 0 8px 24px rgba(0,0,0,0.3)`,
              border: `2px solid rgba(234,179,8,0.50)`,
            }}>
              <span style={{
                fontSize: fullscreen ? 16 : 12, fontWeight: 700, fontFamily: V3_THEME.headingFont,
                color: V3_THEME.navyDeep, textAlign: "center", lineHeight: 1.1,
              }}>
                Byahe
                <br />
                365
              </span>
            </div>
          }
        />
      </div>

      {/* Keywords row at bottom */}
      {slide.keywords && (
        <div className="v3-anim-fade-up" style={{
          display: "flex", gap: 10, flexWrap: "wrap", justifyContent: "center",
          marginTop: 12, animationDelay: "0.5s",
        }}>
          {slide.keywords.map((kw, i) => (
            <div key={i} style={{
              padding: "8px 16px", borderRadius: 10,
              background: "rgba(255,255,255,0.06)", border: "1px solid rgba(255,255,255,0.10)",
              backdropFilter: "blur(8px)", WebkitBackdropFilter: "blur(8px)",
              fontSize: fullscreen ? 13 : 11, fontWeight: 600, color: V3_THEME.textSecondary,
            }}>
              {kw}
            </div>
          ))}
        </div>
      )}
    </GradientBackground>
  );
}
