import { CSSProperties, ReactNode } from "react";
import { V3_THEME } from "../../lib/presentationDataV3";

interface GlassCardProps {
  children: ReactNode;
  style?: CSSProperties;
  padding?: string | number;
  radius?: number;
  borderOpacity?: number;
  backgroundOpacity?: number;
  glow?: boolean;
  onClick?: () => void;
}

export default function GlassCard({
  children,
  style,
  padding = "32px 40px",
  radius = 16,
  borderOpacity = 0.12,
  backgroundOpacity = 0.08,
  glow = false,
  onClick,
}: GlassCardProps) {
  return (
    <div
      onClick={onClick}
      style={{
        background: `rgba(255,255,255,${backgroundOpacity})`,
        border: `1px solid rgba(255,255,255,${borderOpacity})`,
        borderRadius: radius,
        backdropFilter: "blur(12px)",
        WebkitBackdropFilter: "blur(12px)",
        padding,
        boxShadow: glow
          ? `0 8px 32px rgba(0,0,0,0.3), 0 0 60px rgba(234,179,8,0.08)`
          : "0 8px 32px rgba(0,0,0,0.25)",
        position: "relative",
        cursor: onClick ? "pointer" : "default",
        transition: onClick ? "transform 0.2s ease, box-shadow 0.2s ease" : "none",
        ...style,
      }}
    >
      {children}
    </div>
  );
}
