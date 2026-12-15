import { CSSProperties, ReactNode } from "react";
import { V3_THEME } from "../../lib/presentationDataV3";

interface PhoneMockupProps {
  children?: ReactNode;
  width?: number;
  style?: CSSProperties;
}

export default function PhoneMockup({ children, width = 280, style }: PhoneMockupProps) {
  const height = width * 2.05;
  const radius = width * 0.14;

  return (
    <div
      style={{
        width,
        height,
        borderRadius: radius,
        background: "#0a0a0a",
        border: `3px solid rgba(255,255,255,0.10)`,
        boxShadow: `0 20px 60px rgba(0,0,0,0.5), 0 0 80px rgba(234,179,8,0.06)`,
        padding: 8,
        position: "relative",
        flexShrink: 0,
        ...style,
      }}
    >
      {/* Notch */}
      <div
        style={{
          position: "absolute",
          top: 8,
          left: "50%",
          transform: "translateX(-50%)",
          width: width * 0.3,
          height: 22,
          background: "#0a0a0a",
          borderRadius: "0 0 12px 12px",
          zIndex: 2,
        }}
      />
      {/* Screen */}
      <div
        style={{
          width: "100%",
          height: "100%",
          borderRadius: radius - 6,
          background: V3_THEME.gradient,
          overflow: "hidden",
          position: "relative",
          display: "flex",
          flexDirection: "column",
        }}
      >
        {children}
      </div>
    </div>
  );
}
