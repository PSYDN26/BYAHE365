import { CSSProperties } from "react";
import { LucideIcon } from "lucide-react";
import { V3_THEME } from "../../lib/presentationDataV3";

interface IconBadgeProps {
  icon: LucideIcon;
  size?: number;
  iconSize?: number;
  color?: "gold" | "emerald" | "white" | "navy";
  variant?: "solid" | "glass" | "outline";
  style?: CSSProperties;
}

const COLORS: Record<string, { bg: string; border: string; icon: string }> = {
  gold: { bg: "rgba(234,179,8,0.15)", border: "rgba(234,179,8,0.35)", icon: V3_THEME.goldLight },
  emerald: { bg: "rgba(15,92,77,0.20)", border: "rgba(22,163,74,0.35)", icon: V3_THEME.emeraldLight },
  white: { bg: "rgba(255,255,255,0.10)", border: "rgba(255,255,255,0.25)", icon: "#ffffff" },
  navy: { bg: "rgba(30,58,95,0.20)", border: "rgba(30,58,95,0.35)", icon: V3_THEME.navy },
};

export default function IconBadge({
  icon: Icon,
  size = 48,
  iconSize,
  color = "gold",
  variant = "glass",
  style,
}: IconBadgeProps) {
  const c = COLORS[color];
  const iSize = iconSize ?? Math.round(size * 0.45);

  const bg = variant === "solid" ? c.icon : variant === "outline" ? "transparent" : c.bg;
  const iconColor = variant === "solid" ? V3_THEME.navyDeep : c.icon;
  const border = variant === "outline" ? c.border : variant === "solid" ? "none" : c.border;

  return (
    <div
      style={{
        width: size,
        height: size,
        borderRadius: size * 0.22,
        background: bg,
        border: `1px solid ${border}`,
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        flexShrink: 0,
        backdropFilter: variant === "glass" ? "blur(12px)" : "none",
        WebkitBackdropFilter: variant === "glass" ? "blur(12px)" : "none",
        ...style,
      }}
    >
      <Icon size={iSize} color={iconColor} strokeWidth={1.8} />
    </div>
  );
}
