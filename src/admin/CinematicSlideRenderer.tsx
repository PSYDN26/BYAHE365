import { Slide, BRAND } from "../lib/presentationData";
import { MODULES } from "../lib/architectureRegistry";

const GREEN = BRAND.primary;
const ORANGE = BRAND.secondary;
const BLUE = BRAND.accent;
const DARK = "#0a0f0d";

export default function CinematicSlideRenderer({
  slide,
  fullscreen = false,
}: {
  slide: Slide;
  fullscreen?: boolean;
}) {
  const bg = `linear-gradient(165deg, ${DARK} 0%, #0f1a16 50%, ${DARK} 100%)`;

  return (
    <div
      style={{
        position: "relative",
        flex: 1,
        background: bg,
        overflow: "hidden",
        display: "flex",
        flexDirection: "column",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
      }}
    >
      <div style={{ position: "absolute", top: "-8%", left: "8%", width: "28%", height: "40%", borderRadius: "50%", background: `${GREEN}12`, filter: "blur(70px)", pointerEvents: "none" }} />
      <div style={{ position: "absolute", bottom: "-8%", right: "6%", width: "24%", height: "36%", borderRadius: "50%", background: `${ORANGE}0a`, filter: "blur(70px)", pointerEvents: "none" }} />

      <div style={{ position: "relative", zIndex: 2, flex: 1, display: "flex", flexDirection: "column", padding: fullscreen ? "24px 36px" : "16px 24px", overflow: "hidden" }}>
        {slide.kind === "cover" ? <CoverSlide slide={slide} /> : <StandardSlide slide={slide} />}
      </div>
    </div>
  );
}

function CoverSlide({ slide }: { slide: Slide }) {
  return (
    <div style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", textAlign: "center", position: "relative", zIndex: 2 }}>
      <div style={{ width: 64, height: 64, borderRadius: 16, background: `${GREEN}40`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 28, fontSize: 28 }}>🚀</div>
      <h1 style={{ margin: 0, fontSize: 52, fontWeight: 900, color: "#fff", lineHeight: 1.1, letterSpacing: "-1px" }}>{slide.title}</h1>
      {slide.subtitle && <p style={{ margin: "16px 0 0", fontSize: 22, color: ORANGE, fontWeight: 700, maxWidth: "80%" }}>{slide.subtitle}</p>}
      {slide.body && <p style={{ margin: "12px 0 0", fontSize: 15, color: "rgba(255,255,255,0.4)", fontWeight: 500 }}>{slide.body}</p>}
    </div>
  );
}

function StandardSlide({ slide }: { slide: Slide }) {
  return (
    <>
      <div style={{ flexShrink: 0, marginBottom: 24 }}>
        <h2 style={{ margin: 0, fontSize: 32, fontWeight: 900, color: "#fff", lineHeight: 1.12, letterSpacing: "-0.5px" }}>{slide.title}</h2>
        {slide.subtitle && <p style={{ margin: "8px 0 0", fontSize: 17, color: "rgba(255,255,255,0.5)", fontWeight: 600 }}>{slide.subtitle}</p>}
      </div>
      <div style={{ flex: 1, display: "flex", flexDirection: "column", minHeight: 0, overflow: "hidden", gap: 16 }}>
        <SlideContent slide={slide} />
      </div>
    </>
  );
}

function SlideContent({ slide }: { slide: Slide }) {
  switch (slide.kind) {
    case "problem":
    case "situation":
    case "solution":
    case "market":
    case "competition":
    case "technology":
    case "roadmap":
    case "team":
    case "closing":
      if (slide.chartData) return <ChartSlide slide={slide} />;
      if (slide.bullets) return <BulletsSlide slide={slide} />;
      return null;
    case "mvp_demo":
      return <MvpSlide slide={slide} />;
    case "features":
      return <FeaturesSlide slide={slide} />;
    default:
      return null;
  }
}

function BulletsSlide({ slide }: { slide: Slide }) {
  if (!slide.bullets) return null;
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10, justifyContent: "center", flex: 1 }}>
      {slide.bullets.map((b, i) => (
        <div key={i} style={{ display: "flex", alignItems: "flex-start", gap: 12, padding: "14px 18px", borderRadius: 12, background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)" }}>
          <div style={{ width: 24, height: 24, borderRadius: 6, background: `${GREEN}25`, border: `1px solid ${GREEN}50`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 12, fontWeight: 900, color: GREEN, flexShrink: 0 }}>{i + 1}</div>
          <span style={{ fontSize: 14, color: "rgba(255,255,255,0.75)", fontWeight: 500, lineHeight: 1.5 }}>{b}</span>
        </div>
      ))}
    </div>
  );
}

function ChartSlide({ slide }: { slide: Slide }) {
  if (!slide.chartData) return null;
  if (slide.chartType === "table") {
    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 10, justifyContent: "center", flex: 1 }}>
        {slide.chartData.map((d, i) => (
          <div key={i} style={{ display: "flex", alignItems: "center", gap: 14, padding: "16px 20px", borderRadius: 12, background: `${d.color}12`, border: `1px solid ${d.color}30` }}>
            <div style={{ width: 10, height: 10, borderRadius: "50%", background: d.color, flexShrink: 0 }} />
            <div style={{ fontSize: 15, fontWeight: 800, color: "#fff", minWidth: 200 }}>{d.label}</div>
            <div style={{ fontSize: 13, color: "rgba(255,255,255,0.6)", fontWeight: 500 }}>{String(d.value)}</div>
          </div>
        ))}
      </div>
    );
  }
  if (slide.chartType === "funnel") {
    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 8, justifyContent: "center", alignItems: "center", flex: 1 }}>
        {slide.chartData.map((d, i) => {
          const width = 100 - i * 18;
          return (
            <div key={i} style={{ width: `${width}%`, padding: "14px 20px", borderRadius: 10, background: `${d.color}18`, border: `1px solid ${d.color}40`, textAlign: "center" }}>
              <div style={{ fontSize: 22, fontWeight: 900, color: d.color }}>{String(d.value)}</div>
              <div style={{ fontSize: 12, color: "rgba(255,255,255,0.5)", marginTop: 2, fontWeight: 600 }}>{d.label}</div>
            </div>
          );
        })}
      </div>
    );
  }
  if (slide.chartType === "donut") {
    const total = slide.chartData.reduce((sum, d) => sum + Number(d.value), 0);
    return (
      <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 32, flex: 1 }}>
        <div style={{ position: "relative", width: 140, height: 140 }}>
          <svg width="140" height="140" viewBox="0 0 140 140">
            {(() => {
              let offset = 0;
              return slide.chartData!.map((d, i) => {
                const pct = Number(d.value) / total;
                const dash = pct * 440;
                const el = (
                  <circle key={i} cx="70" cy="70" r="70" fill="none" stroke={d.color} strokeWidth="14" strokeDasharray={`${dash} 440`} strokeDashoffset={-offset} transform="rotate(-90 70 70)" />
                );
                offset += dash;
                return el;
              });
            })()}
          </svg>
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {slide.chartData.map((d, i) => (
            <div key={i} style={{ display: "flex", alignItems: "center", gap: 10 }}>
              <div style={{ width: 12, height: 12, borderRadius: 4, background: d.color }} />
              <span style={{ fontSize: 13, color: "#fff", fontWeight: 700 }}>{d.value}</span>
              <span style={{ fontSize: 12, color: "rgba(255,255,255,0.4)" }}>{d.label}</span>
            </div>
          ))}
        </div>
      </div>
    );
  }
  // bar
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 12, justifyContent: "center", flex: 1 }}>
      {slide.chartData.map((d, i) => (
        <div key={i}>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 6 }}>
            <span style={{ fontSize: 13, color: "rgba(255,255,255,0.7)", fontWeight: 600 }}>{d.label}</span>
            <span style={{ fontSize: 13, fontWeight: 900, color: d.color }}>{String(d.value)}</span>
          </div>
          <div style={{ height: 10, borderRadius: 5, background: "rgba(255,255,255,0.06)", overflow: "hidden" }}>
            <div style={{ height: "100%", width: `${typeof d.value === "string" ? parseFloat(d.value) : d.value}%`, background: d.color, borderRadius: 5 }} />
          </div>
        </div>
      ))}
    </div>
  );
}

function MvpSlide({ slide }: { slide: Slide }) {
  const steps = ["Browse restaurants", "Add to cart", "Set GPS address", "Pay with GCash", "Track live", "Delivered"];
  return (
    <div style={{ flex: 1, display: "flex", flexDirection: "column", justifyContent: "center", gap: 24 }}>
      {slide.body && <p style={{ fontSize: 15, color: "rgba(255,255,255,0.6)", textAlign: "center", fontWeight: 500, margin: 0 }}>{slide.body}</p>}
      <div style={{ display: "flex", gap: 12 }}>
        {steps.map((s, i) => (
          <div key={i} style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", textAlign: "center", padding: "20px 12px", borderRadius: 12, background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)" }}>
            <div style={{ width: 36, height: 36, borderRadius: "50%", background: `${GREEN}25`, border: `2px solid ${GREEN}60`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 15, fontWeight: 900, color: GREEN, marginBottom: 10 }}>{i + 1}</div>
            <span style={{ fontSize: 12, color: "rgba(255,255,255,0.6)", fontWeight: 600 }}>{s}</span>
          </div>
        ))}
      </div>
    </div>
  );
}

function FeaturesSlide({ slide }: { slide: Slide }) {
  if (!slide.features) return null;
  return (
    <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(180px, 1fr))", gap: 12, flex: 1, alignContent: "center" }}>
      {slide.features.map((f, i) => (
        <div key={i} style={{ padding: "16px", borderRadius: 12, background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)" }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8, marginBottom: 10 }}>
            <div style={{ width: 30, height: 30, borderRadius: 8, background: `${f.color}20`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 14 }}>{f.icon}</div>
            <span style={{ fontSize: 13, fontWeight: 800, color: f.color }}>{f.persona}</span>
          </div>
          {f.features.map((feat, j) => (
            <div key={j} style={{ marginBottom: 8 }}>
              <div style={{ fontSize: 12, fontWeight: 700, color: "#fff" }}>{feat.title}</div>
              <div style={{ fontSize: 11, color: "rgba(255,255,255,0.4)", marginTop: 2 }}>{feat.benefit}</div>
            </div>
          ))}
        </div>
      ))}
    </div>
  );
}
