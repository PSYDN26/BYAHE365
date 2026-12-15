import { CSSProperties, useEffect, useRef, useState } from "react";
import { V3_THEME } from "../../lib/presentationDataV3";

interface QRCardProps {
  title?: string;
  subtitle?: string;
  price?: string;
  animate?: boolean;
  style?: CSSProperties;
}

/**
 * Stylized QR ticket card with an animated scan line.
 * The QR grid is generated deterministically — it is decorative,
 * not a scannable code. Replace with a real QR image when needed.
 */
export default function QRCard({
  title = "Calapan Explorer Pass",
  subtitle = "All-Access · Valid 3 Days",
  price,
  animate = true,
  style,
}: QRCardProps) {
  const [scanPos, setScanPos] = useState(0);
  const rafRef = useRef<number | undefined>(undefined);

  useEffect(() => {
    if (!animate) return;
    let start: number | null = null;
    const tick = (ts: number) => {
      if (start === null) start = ts;
      const elapsed = (ts - start) / 1000;
      const cycle = 2.5;
      const progress = (elapsed % cycle) / cycle;
      setScanPos(progress);
      rafRef.current = requestAnimationFrame(tick);
    };
    rafRef.current = requestAnimationFrame(tick);
    return () => {
      if (rafRef.current) cancelAnimationFrame(rafRef.current);
    };
  }, [animate]);

  // Deterministic pseudo-random QR grid
  const gridSize = 21;
  const cells: boolean[][] = [];
  let seed = 42;
  const rand = () => {
    seed = (seed * 9301 + 49297) % 233280;
    return seed / 233280;
  };
  for (let r = 0; r < gridSize; r++) {
    const row: boolean[] = [];
    for (let c = 0; c < gridSize; c++) {
      // Position squares in corners
      const isCorner =
        (r < 7 && c < 7) ||
        (r < 7 && c >= gridSize - 7) ||
        (r >= gridSize - 7 && c < 7);
      const isCornerBorder =
        isCorner &&
        (r === 0 || r === 6 || c === 0 || c === 6 || r === gridSize - 1 || c === gridSize - 1 ||
          (r < 7 && c === 6) || (r < 7 && c === gridSize - 7) ||
          (r === 6 && c < 7) || (r === gridSize - 7 && c < 7));
      const isCornerInner =
        isCorner && r >= 2 && r <= 4 && ((c >= 2 && c <= 4) || (c >= gridSize - 5 && c <= gridSize - 3));
      row.push(isCornerBorder || isCornerInner || (!isCorner && rand() > 0.55));
    }
    cells.push(row);
  }

  const cellSize = 8;
  const qrSize = gridSize * cellSize;

  return (
    <div
      style={{
        borderRadius: 20,
        background: "rgba(255,255,255,0.95)",
        border: `2px solid ${V3_THEME.gold}`,
        boxShadow: `0 12px 40px rgba(0,0,0,0.35), 0 0 60px rgba(234,179,8,0.12)`,
        padding: "28px 32px",
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        gap: 16,
        position: "relative",
        ...style,
      }}
    >
      {/* Header */}
      <div style={{ textAlign: "center", width: "100%" }}>
        <div
          style={{
            fontSize: 18,
            fontWeight: 700,
            fontFamily: V3_THEME.headingFont,
            color: V3_THEME.navy,
          }}
        >
          {title}
        </div>
        <div style={{ fontSize: 12, color: "#64748b", marginTop: 2 }}>{subtitle}</div>
      </div>

      {/* QR area */}
      <div
        style={{
          position: "relative",
          width: qrSize,
          height: qrSize,
          borderRadius: 10,
          background: "#fff",
          overflow: "hidden",
          padding: 6,
        }}
      >
        <svg width={qrSize} height={qrSize} viewBox={`0 0 ${qrSize} ${qrSize}`}>
          {cells.map((row, r) =>
            row.map((on, c) =>
              on ? (
                <rect
                  key={`${r}-${c}`}
                  x={c * cellSize}
                  y={r * cellSize}
                  width={cellSize}
                  height={cellSize}
                  fill="#0f1f35"
                  rx={1}
                />
              ) : null,
            ),
          )}
        </svg>
        {/* Scan line */}
        {animate && (
          <div
            style={{
              position: "absolute",
              left: 0,
              right: 0,
              top: `${scanPos * 100}%`,
              height: 2,
              background: `linear-gradient(90deg, transparent, ${V3_THEME.gold}, transparent)`,
              boxShadow: `0 0 8px ${V3_THEME.gold}`,
              transition: "top 0.05s linear",
            }}
          />
        )}
      </div>

      {/* Price badge */}
      {price && (
        <div
          style={{
            padding: "6px 16px",
            borderRadius: 20,
            background: V3_THEME.gold,
            color: V3_THEME.navyDeep,
            fontSize: 16,
            fontWeight: 700,
            fontFamily: V3_THEME.headingFont,
          }}
        >
          {price}
        </div>
      )}
    </div>
  );
}
