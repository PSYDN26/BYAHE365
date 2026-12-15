import { CSSProperties, useState } from "react";
import { V3_THEME } from "../../lib/presentationDataV3";

interface HeroImageProps {
  src: string;
  alt?: string;
  overlay?: "navy" | "emerald" | "navy-bottom" | "none";
  style?: CSSProperties;
  imgStyle?: CSSProperties;
  children?: React.ReactNode;
}

export default function HeroImage({
  src,
  alt = "",
  overlay = "navy-bottom",
  style,
  imgStyle,
  children,
}: HeroImageProps) {
  const [loaded, setLoaded] = useState(false);

  const overlayGradient: Record<string, string> = {
    navy: `linear-gradient(135deg, rgba(30,58,95,0.7) 0%, rgba(15,31,53,0.5) 100%)`,
    emerald: `linear-gradient(135deg, rgba(15,92,77,0.65) 0%, rgba(15,31,53,0.4) 100%)`,
    "navy-bottom": `linear-gradient(to top, rgba(15,31,53,0.92) 0%, rgba(15,31,53,0.4) 40%, rgba(15,31,53,0) 70%)`,
    none: "none",
  };

  return (
    <div
      style={{
        position: "relative",
        overflow: "hidden",
        borderRadius: 16,
        background: V3_THEME.navyDeep,
        ...style,
      }}
    >
      <img
        src={src}
        alt={alt}
        loading="lazy"
        onLoad={() => setLoaded(true)}
        style={{
          width: "100%",
          height: "100%",
          objectFit: "cover",
          opacity: loaded ? 1 : 0,
          transition: "opacity 0.6s ease",
          ...imgStyle,
        }}
      />
      {overlay !== "none" && (
        <div
          style={{
            position: "absolute",
            inset: 0,
            background: overlayGradient[overlay],
            pointerEvents: "none",
          }}
        />
      )}
      {children && (
        <div style={{ position: "absolute", inset: 0, display: "flex", flexDirection: "column", zIndex: 1 }}>
          {children}
        </div>
      )}
    </div>
  );
}
