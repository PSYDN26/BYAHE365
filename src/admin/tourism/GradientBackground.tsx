import { CSSProperties, ReactNode } from "react";
import { V3_THEME } from "../../lib/presentationDataV3";

interface GlowOrb {
  top?: string;
  bottom?: string;
  left?: string;
  right?: string;
  size?: number;
  color?: string;
  blur?: number;
}

interface GradientBackgroundProps {
  children?: ReactNode;
  style?: CSSProperties;
  orbs?: GlowOrb[];
  variant?: "default" | "emerald" | "gold";
}

export default function GradientBackground({
  children,
  style,
  orbs = DEFAULT_ORBS,
  variant = "default",
}: GradientBackgroundProps) {
  const gradient =
    variant === "emerald"
      ? `linear-gradient(135deg, ${V3_THEME.navy} 0%, ${V3_THEME.emerald} 60%, ${V3_THEME.navyDeep} 100%)`
      : variant === "gold"
        ? `linear-gradient(135deg, ${V3_THEME.navyDeep} 0%, ${V3_THEME.navy} 50%, #1a1a0a 100%)`
        : V3_THEME.gradient;

  return (
    <div
      style={{
        flex: 1,
        display: "flex",
        flexDirection: "column",
        background: gradient,
        fontFamily: V3_THEME.bodyFont,
        color: V3_THEME.textPrimary,
        position: "relative",
        overflow: "hidden",
        ...style,
      }}
    >
      {orbs.map((orb, i) => (
        <div
          key={i}
          style={{
            position: "absolute",
            top: orb.top,
            bottom: orb.bottom,
            left: orb.left,
            right: orb.right,
            width: orb.size ?? 280,
            height: orb.size ?? 280,
            borderRadius: "50%",
            background: orb.color ?? "rgba(15,92,77,0.25)",
            filter: `blur(${orb.blur ?? 60}px)`,
            pointerEvents: "none",
            zIndex: 0,
          }}
        />
      ))}
      <div style={{ position: "relative", zIndex: 1, flex: 1, display: "flex", flexDirection: "column" }}>
        {children}
      </div>
    </div>
  );
}

const DEFAULT_ORBS: GlowOrb[] = [
  { top: "-80px", right: "-60px", size: 280, color: "rgba(15,92,77,0.25)", blur: 60 },
  { bottom: "-100px", left: "-40px", size: 320, color: "rgba(234,179,8,0.10)", blur: 70 },
];
