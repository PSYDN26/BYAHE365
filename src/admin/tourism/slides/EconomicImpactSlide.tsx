import { Footprints, Compass, UtensilsCrossed, TramFront, ShoppingBag, BedDouble, Banknote } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";

const JOURNEY = [
  { icon: Footprints, label: "Visit" },
  { icon: Compass, label: "Explore" },
  { icon: UtensilsCrossed, label: "Eat" },
  { icon: TramFront, label: "Ride" },
  { icon: ShoppingBag, label: "Shop" },
  { icon: BedDouble, label: "Stay" },
  { icon: Banknote, label: "Spend" },
];

export default function EconomicImpactSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";
  const radius = fullscreen ? 200 : 140;
  const nodeSize = fullscreen ? 72 : 52;
  const centerSize = fullscreen ? 120 : 80;

  // Calculate positions around a circle
  const positions = JOURNEY.map((_, i) => {
    const angle = (i / JOURNEY.length) * Math.PI * 2 - Math.PI / 2;
    return { x: Math.cos(angle) * radius, y: Math.sin(angle) * radius };
  });

  return (
    <GradientBackground
      style={{ padding: pad }}
      orbs={[
        { top: "30%", left: "50%", size: 350, color: "rgba(15,92,77,0.15)", blur: 70 },
        { bottom: "-80px", right: "-40px", size: 280, color: "rgba(234,179,8,0.08)", blur: 55 },
      ]}
    >
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 16 : 12 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <Banknote size={18} color={V3_THEME.goldLight} />
        </div>
        <div style={{ fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold, textTransform: "uppercase", letterSpacing: 2 }}>
          {slide.chapterLabel} · Slide {slide.chapter} of 10
        </div>
      </div>

      <h1 className="v3-anim-fade-up" style={{
        fontFamily: V3_THEME.headingFont, fontWeight: 700,
        fontSize: fullscreen ? 36 : 24, margin: 0, marginBottom: 4, animationDelay: "0.1s",
      }}>
        {slide.title}
      </h1>
      <p className="v3-anim-fade-up" style={{
        fontSize: fullscreen ? 16 : 12, color: V3_THEME.textSecondary, margin: 0, marginBottom: 12, animationDelay: "0.2s",
      }}>
        {slide.subtitle}
      </p>

      {/* Circular journey diagram */}
      <div className="v3-anim-scale-in" style={{
        flex: 1, display: "flex", alignItems: "center", justifyContent: "center",
        animationDelay: "0.3s", position: "relative",
      }}>
        <div style={{
          position: "relative",
          width: radius * 2 + nodeSize + 40,
          height: radius * 2 + nodeSize + 40,
          display: "flex", alignItems: "center", justifyContent: "center",
        }}>
          {/* Connecting ring with arrows */}
          <svg
            width={radius * 2 + 60}
            height={radius * 2 + 60}
            viewBox={`-${radius + 30} -${radius + 30} ${radius * 2 + 60} ${radius * 2 + 60}`}
            style={{ position: "absolute", top: "50%", left: "50%", transform: "translate(-50%, -50%)" }}
          >
            <defs>
              <marker id="journey-arrow" markerWidth="10" markerHeight="8" refX="8" refY="4" orient="auto">
                <polygon points="0 0, 10 4, 0 8" fill={V3_THEME.gold} opacity="0.7" />
              </marker>
            </defs>
            {/* Draw arc segments between nodes with gaps for arrows */}
            {JOURNEY.map((_, i) => {
              const startAngle = (i / JOURNEY.length) * Math.PI * 2 - Math.PI / 2 + 0.12;
              const endAngle = ((i + 1) / JOURNEY.length) * Math.PI * 2 - Math.PI / 2 - 0.12;
              const x1 = Math.cos(startAngle) * radius;
              const y1 = Math.sin(startAngle) * radius;
              const x2 = Math.cos(endAngle) * radius;
              const y2 = Math.sin(endAngle) * radius;
              return (
                <path
                  key={i}
                  d={`M ${x1} ${y1} A ${radius} ${radius} 0 0 1 ${x2} ${y2}`}
                  stroke={V3_THEME.gold}
                  strokeWidth="2"
                  fill="none"
                  strokeDasharray="4 3"
                  opacity="0.5"
                  markerEnd="url(#journey-arrow)"
                />
              );
            })}
          </svg>

          {/* Center glow */}
          <div style={{
            position: "absolute", width: centerSize, height: centerSize, borderRadius: "50%",
            background: `radial-gradient(circle, rgba(234,179,8,0.15) 0%, transparent 70%)`,
            filter: "blur(20px)",
          }} />

          {/* Center label */}
          <div style={{
            position: "relative", zIndex: 2, width: centerSize * 0.7, height: centerSize * 0.7,
            borderRadius: "50%", background: "rgba(255,255,255,0.06)",
            border: "1px solid rgba(234,179,8,0.30)",
            backdropFilter: "blur(12px)", WebkitBackdropFilter: "blur(12px)",
            display: "flex", alignItems: "center", justifyContent: "center",
          }}>
            <span style={{
              fontSize: fullscreen ? 14 : 10, fontWeight: 700, fontFamily: V3_THEME.headingFont,
              color: V3_THEME.gold, textAlign: "center", lineHeight: 1.2,
            }}>
              Local
              <br />
              Economy
            </span>
          </div>

          {/* Journey nodes */}
          {JOURNEY.map((node, i) => (
            <div key={i} style={{
              position: "absolute", left: "50%", top: "50%",
              transform: `translate(calc(-50% + ${positions[i].x}px), calc(-50% + ${positions[i].y}px))`,
              display: "flex", flexDirection: "column", alignItems: "center", gap: 8, zIndex: 3,
            }}>
              <div style={{
                width: nodeSize, height: nodeSize, borderRadius: nodeSize * 0.25,
                background: i % 2 === 0
                  ? "rgba(234,179,8,0.12)"
                  : "rgba(15,92,77,0.18)",
                border: `1px solid ${i % 2 === 0 ? "rgba(234,179,8,0.30)" : "rgba(22,163,74,0.30)"}`,
                backdropFilter: "blur(12px)", WebkitBackdropFilter: "blur(12px)",
                display: "flex", alignItems: "center", justifyContent: "center",
              }}>
                <node.icon size={nodeSize * 0.4} color={i % 2 === 0 ? V3_THEME.goldLight : V3_THEME.emeraldLight} strokeWidth={1.8} />
              </div>
              <span style={{
                fontSize: fullscreen ? 14 : 11, fontWeight: 700, fontFamily: V3_THEME.headingFont,
                color: V3_THEME.textPrimary, whiteSpace: "nowrap",
                textShadow: "0 1px 4px rgba(0,0,0,0.4)",
              }}>
                {node.label}
              </span>
            </div>
          ))}
        </div>
      </div>
    </GradientBackground>
  );
}
