import { UtensilsCrossed, BedDouble, CalendarDays, TramFront, Camera, QrCode } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";
import IconOrbit, { OrbitItem } from "../IconOrbit";
import PhoneMockup from "../PhoneMockup";

const ORBIT_ITEMS: OrbitItem[] = [
  { icon: UtensilsCrossed, label: "Food", color: "gold" },
  { icon: BedDouble, label: "Hotels", color: "emerald" },
  { icon: CalendarDays, label: "Events", color: "gold" },
  { icon: TramFront, label: "Transport", color: "emerald" },
  { icon: Camera, label: "Attractions", color: "gold" },
];

export default function ExploreSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";
  const orbitRadius = fullscreen ? 200 : 140;
  const orbitItemSize = fullscreen ? 72 : 56;
  const phoneWidth = fullscreen ? 240 : 180;

  return (
    <GradientBackground
      style={{ padding: pad }}
      orbs={[
        { top: "10%", left: "50%", size: 400, color: "rgba(234,179,8,0.08)", blur: 80 },
        { bottom: "-80px", right: "-60px", size: 300, color: "rgba(15,92,77,0.20)", blur: 60 },
      ]}
    >
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 20 : 16 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <CalendarDays size={18} color={V3_THEME.goldLight} />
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

      {/* Center stage: phone with orbiting icons */}
      <div className="v3-anim-scale-in" style={{
        flex: 1, display: "flex", alignItems: "center", justifyContent: "center",
        animationDelay: "0.3s", position: "relative",
      }}>
        <IconOrbit
          items={ORBIT_ITEMS}
          radius={orbitRadius}
          itemSize={orbitItemSize}
          center={
            <div className="v3-anim-float">
              <PhoneMockup width={phoneWidth}>
                {/* App home screen mockup */}
                <div style={{
                  flex: 1, display: "flex", flexDirection: "column",
                  padding: "36px 16px 16px", gap: 10,
                }}>
                  <div style={{
                    fontSize: 14, fontWeight: 700, fontFamily: V3_THEME.headingFont,
                    color: V3_THEME.textPrimary, textAlign: "center",
                  }}>
                    Discover Calapan
                  </div>
                  <div style={{
                    fontSize: 9, color: V3_THEME.textMuted, textAlign: "center", marginBottom: 8,
                  }}>
                    What are you looking for?
                  </div>
                  {/* Grid of service tiles */}
                  <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 8 }}>
                    {[
                      { icon: UtensilsCrossed, label: "Food", c: V3_THEME.gold },
                      { icon: BedDouble, label: "Hotels", c: V3_THEME.emeraldLight },
                      { icon: CalendarDays, label: "Events", c: V3_THEME.gold },
                      { icon: TramFront, label: "Rides", c: V3_THEME.emeraldLight },
                      { icon: Camera, label: "Attractions", c: V3_THEME.gold },
                      { icon: QrCode, label: "My Pass", c: V3_THEME.emeraldLight },
                    ].map((tile, i) => (
                      <div key={i} style={{
                        borderRadius: 10, padding: "12px 8px",
                        background: "rgba(255,255,255,0.06)",
                        border: "1px solid rgba(255,255,255,0.08)",
                        display: "flex", flexDirection: "column", alignItems: "center", gap: 6,
                      }}>
                        <tile.icon size={20} color={tile.c} strokeWidth={1.8} />
                        <span style={{ fontSize: 8, fontWeight: 600, color: V3_THEME.textPrimary }}>{tile.label}</span>
                      </div>
                    ))}
                  </div>
                </div>
              </PhoneMockup>
            </div>
          }
        />
      </div>
    </GradientBackground>
  );
}

