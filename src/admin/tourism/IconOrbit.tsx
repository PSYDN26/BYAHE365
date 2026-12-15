import { CSSProperties, useMemo } from "react";
import { LucideIcon } from "lucide-react";
import { V3_THEME } from "../../lib/presentationDataV3";

export interface OrbitItem {
  icon: LucideIcon;
  label: string;
  color?: "gold" | "emerald" | "white";
}

interface IconOrbitProps {
  items: OrbitItem[];
  center: React.ReactNode;
  radius?: number;
  itemSize?: number;
  style?: CSSProperties;
  /** Direction of label text: below the icon (default) or above */
  labelBelow?: boolean;
}

const COLORS: Record<string, { bg: string; border: string; icon: string }> = {
  gold: { bg: "rgba(234,179,8,0.12)", border: "rgba(234,179,8,0.30)", icon: V3_THEME.goldLight },
  emerald: { bg: "rgba(15,92,77,0.18)", border: "rgba(22,163,74,0.30)", icon: V3_THEME.emeraldLight },
  white: { bg: "rgba(255,255,255,0.08)", border: "rgba(255,255,255,0.18)", icon: "#ffffff" },
};

export default function IconOrbit({
  items,
  center,
  radius = 160,
  itemSize = 64,
  style,
  labelBelow = true,
}: IconOrbitProps) {
  const positions = useMemo(
    () =>
      items.map((_, i) => {
        const angle = (i / items.length) * Math.PI * 2 - Math.PI / 2;
        return {
          x: Math.cos(angle) * radius,
          y: Math.sin(angle) * radius,
        };
      }),
    [items.length, radius],
  );

  return (
    <div
      style={{
        position: "relative",
        width: radius * 2 + itemSize,
        height: radius * 2 + itemSize,
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        ...style,
      }}
    >
      {/* Orbit ring */}
      <div
        style={{
          position: "absolute",
          width: radius * 2,
          height: radius * 2,
          borderRadius: "50%",
          border: "1px dashed rgba(255,255,255,0.10)",
        }}
      />

      {/* Center */}
      <div style={{ position: "relative", zIndex: 2 }}>{center}</div>

      {/* Orbiting items */}
      {items.map((item, i) => {
        const c = COLORS[item.color ?? "white"];
        const Icon = item.icon;
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: "50%",
              top: "50%",
              transform: `translate(calc(-50% + ${positions[i].x}px), calc(-50% + ${positions[i].y}px))`,
              display: "flex",
              flexDirection: labelBelow ? "column" : "column-reverse",
              alignItems: "center",
              gap: 8,
              zIndex: 3,
            }}
          >
            <div
              style={{
                width: itemSize,
                height: itemSize,
                borderRadius: itemSize * 0.25,
                background: c.bg,
                border: `1px solid ${c.border}`,
                backdropFilter: "blur(12px)",
                WebkitBackdropFilter: "blur(12px)",
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
              }}
            >
              <Icon size={itemSize * 0.4} color={c.icon} strokeWidth={1.8} />
            </div>
            <span
              style={{
                fontSize: 12,
                fontWeight: 600,
                color: V3_THEME.textPrimary,
                whiteSpace: "nowrap",
                textShadow: "0 1px 4px rgba(0,0,0,0.4)",
              }}
            >
              {item.label}
            </span>
          </div>
        );
      })}
    </div>
  );
}
