import { CSSProperties } from "react";
import { V3_THEME } from "../../lib/presentationDataV3";

interface MetricCardProps {
  value: string | number;
  label: string;
  sublabel?: string;
  color?: "gold" | "emerald" | "white";
  size?: "sm" | "md" | "lg";
  style?: CSSProperties;
}

const COLORS: Record<string, string> = {
  gold: V3_THEME.goldLight,
  emerald: V3_THEME.emeraldLight,
  white: "#ffffff",
};

const SIZES: Record<string, { value: number; label: number; sub: number }> = {
  sm: { value: 32, label: 12, sub: 10 },
  md: { value: 48, label: 14, sub: 11 },
  lg: { value: 64, label: 16, sub: 12 },
};

export default function MetricCard({
  value,
  label,
  sublabel,
  color = "white",
  size = "md",
  style,
}: MetricCardProps) {
  const s = SIZES[size];
  const c = COLORS[color];

  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 4,
        padding: "20px 24px",
        borderRadius: 14,
        background: "rgba(255,255,255,0.06)",
        border: "1px solid rgba(255,255,255,0.10)",
        backdropFilter: "blur(12px)",
        WebkitBackdropFilter: "blur(12px)",
        ...style,
      }}
    >
      <div
        style={{
          fontSize: s.value,
          fontWeight: 700,
          fontFamily: V3_THEME.headingFont,
          color: c,
          lineHeight: 1.1,
        }}
      >
        {value}
      </div>
      <div
        style={{
          fontSize: s.label,
          fontWeight: 600,
          color: V3_THEME.textPrimary,
          lineHeight: 1.3,
        }}
      >
        {label}
      </div>
      {sublabel && (
        <div
          style={{
            fontSize: s.sub,
            color: V3_THEME.textMuted,
            lineHeight: 1.3,
          }}
        >
          {sublabel}
        </div>
      )}
    </div>
  );
}
