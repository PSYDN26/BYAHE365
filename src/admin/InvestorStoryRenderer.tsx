import { StorySlide } from "../lib/presentationDataV2";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";
const BLUE = "#0284c7";
const GOLD = "#eab308";
const DARK = "#0a0f0d";

export default function InvestorStoryRenderer({
  slide,
  fullscreen = false,
}: {
  slide: StorySlide;
  fullscreen?: boolean;
}) {
  const isIntroOrFinale = slide.kind === "intro" || slide.kind === "finale";
  const bg = isIntroOrFinale
    ? `linear-gradient(135deg, ${GREEN} 0%, #062821 55%, ${DARK} 100%)`
    : `linear-gradient(165deg, ${DARK} 0%, #0f1a16 50%, ${DARK} 100%)`;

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
      {/* Ambient glows */}
      <div style={{ position: "absolute", top: "-8%", left: "8%", width: "28%", height: "40%", borderRadius: "50%", background: `${GREEN}12`, filter: "blur(70px)", pointerEvents: "none" }} />
      <div style={{ position: "absolute", bottom: "-8%", right: "6%", width: "24%", height: "36%", borderRadius: "50%", background: `${ORANGE}0a`, filter: "blur(70px)", pointerEvents: "none" }} />

      {/* Content safe area */}
      <div style={{ position: "relative", zIndex: 2, flex: 1, display: "flex", flexDirection: "column", padding: fullscreen ? "24px 36px" : "16px 24px", overflow: "hidden" }}>
        {!isIntroOrFinale && <ChapterMarker chapter={slide.chapter} label={slide.chapterLabel} />}
        {!isIntroOrFinale && <SlideTitle title={slide.title} subtitle={slide.subtitle} />}
        <div style={{ flex: 1, display: "flex", flexDirection: "column", minHeight: 0, overflow: "hidden" }}>
          <SlideBody kind={slide.kind} />
        </div>
      </div>
    </div>
  );
}

function ChapterMarker({ chapter, label }: { chapter: number; label: string }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: 22, flexShrink: 0 }}>
      <div style={{ width: 26, height: 26, borderRadius: 7, background: `${ORANGE}30`, border: `1px solid ${ORANGE}50`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 11, fontWeight: 900, color: ORANGE }}>
        {chapter}
      </div>
      <span style={{ fontSize: 10, fontWeight: 800, color: "rgba(255,255,255,0.35)", textTransform: "uppercase", letterSpacing: 2 }}>{label}</span>
      <div style={{ flex: 1, height: 1, background: "rgba(255,255,255,0.06)" }} />
    </div>
  );
}

function SlideTitle({ title, subtitle }: { title: string; subtitle?: string }) {
  return (
    <div style={{ flexShrink: 0, marginBottom: 28 }}>
      <h2 style={{ margin: 0, fontSize: 34, fontWeight: 900, color: "#fff", lineHeight: 1.12, letterSpacing: "-0.5px" }}>{title}</h2>
      {subtitle && <p style={{ margin: "8px 0 0", fontSize: 18, color: "rgba(255,255,255,0.5)", fontWeight: 600 }}>{subtitle}</p>}
    </div>
  );
}

// ─── Slide bodies ─────────────────────────────────────────────────────────────

function SlideBody({ kind }: { kind: StorySlide["kind"] }) {
  switch (kind) {
    case "intro": return <IntroSlide />;
    case "familiar": return <ContrastSlide />;
    case "mvp_demo": return <MvpDemoSlide />;
    case "opportunity": return <OpportunitySlide />;
    case "business": return <BusinessSlide />;
    case "ecosystem": return <EcosystemSlide />;
    case "traction": return <TractionSlide />;
    case "team": return <TeamSlide />;
    case "invitation": return <RoadmapSlide />;
    case "finale": return <FinaleSlide />;
    default: return null;
  }
}

function GlassCard({ children, style }: { children: React.ReactNode; style?: React.CSSProperties }) {
  return <div style={{ background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)", borderRadius: 14, ...style }}>{children}</div>;
}

function IntroSlide() {
  return (
    <div style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", textAlign: "center", position: "relative", zIndex: 2 }}>
      <div style={{ width: 64, height: 64, borderRadius: 16, background: `${GREEN}40`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 28 }}>
        <span style={{ fontSize: 28 }}>🚀</span>
      </div>
      <h1 style={{ margin: 0, fontSize: 44, fontWeight: 900, color: "#fff", lineHeight: 1.12, letterSpacing: "-1px", maxWidth: "80%" }}>
        Convenience Should Not Depend on Where You Live
      </h1>
      <p style={{ margin: "20px 0 0", fontSize: 24, color: ORANGE, fontWeight: 700 }}>One App. One Account. One Platform.</p>
      <div style={{ marginTop: 28, display: "inline-flex", alignItems: "center", gap: 10, padding: "8px 22px", borderRadius: 100, background: "rgba(255,255,255,0.08)", border: "1px solid rgba(255,255,255,0.12)" }}>
        <div style={{ width: 7, height: 7, borderRadius: "50%", background: ORANGE }} />
        <span style={{ fontSize: 12, fontWeight: 800, color: "#fff", letterSpacing: 1.5 }}>INNOSTAGE 2026</span>
      </div>
    </div>
  );
}

function ContrastSlide() {
  const metro = ["Food arrives in minutes", "Ride arrives in minutes", "Everything is one tap away", "Seamless, certain, simple"];
  const province = ["Message on Facebook — wait hours", "Call a restaurant — no answer", "Send GCash — hope it arrives", "No tracking, no certainty"];
  const row = (t: string, ok: boolean) => (
    <div style={{ display: "flex", alignItems: "center", gap: 10, padding: "11px 14px", borderRadius: 10, background: ok ? "rgba(22,163,74,0.07)" : "rgba(220,38,38,0.07)", border: `1px solid ${ok ? "rgba(22,163,74,0.15)" : "rgba(220,38,38,0.15)"}`, marginBottom: 10 }}>
      <div style={{ width: 22, height: 22, borderRadius: 6, background: ok ? "rgba(22,163,74,0.18)" : "rgba(220,38,38,0.18)", flexShrink: 0, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 11, color: ok ? "#22c55e" : "#ef4444" }}>{ok ? "✓" : "✕"}</div>
      <span style={{ fontSize: 13, color: ok ? "rgba(255,255,255,0.78)" : "rgba(255,255,255,0.6)", fontWeight: 500 }}>{t}</span>
    </div>
  );
  return (
    <div style={{ flex: 1, display: "grid", gridTemplateColumns: "1fr 48px 1fr", gap: 20, alignItems: "center", minHeight: 0 }}>
      <div>
        <div style={{ padding: "8px 12px", borderRadius: 10, background: "rgba(22,163,74,0.12)", border: "1px solid rgba(22,163,74,0.28)", textAlign: "center", marginBottom: 14 }}>
          <span style={{ fontSize: 12, fontWeight: 900, color: "#22c55e", textTransform: "uppercase", letterSpacing: 1.5 }}>Metro Manila</span>
        </div>
        {metro.map((t) => row(t, true))}
      </div>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "center" }}>
        <span style={{ fontSize: 28, color: "rgba(255,255,255,0.2)" }}>→</span>
      </div>
      <div>
        <div style={{ padding: "8px 12px", borderRadius: 10, background: "rgba(220,38,38,0.12)", border: "1px solid rgba(220,38,38,0.28)", textAlign: "center", marginBottom: 14 }}>
          <span style={{ fontSize: 12, fontWeight: 900, color: "#ef4444", textTransform: "uppercase", letterSpacing: 1.5 }}>Oriental Mindoro</span>
        </div>
        {province.map((t) => row(t, false))}
      </div>
    </div>
  );
}

function MvpDemoSlide() {
  const steps = [
    { n: "1", label: "Browse Restaurants", desc: "Real menus from local merchants" },
    { n: "2", label: "Place an Order", desc: "Seamless cart & checkout" },
    { n: "3", label: "Track in Real-Time", desc: "Live rider location on map" },
    { n: "4", label: "Order Delivered", desc: "End-to-end, no guesswork" },
  ];
  return (
    <div style={{ flex: 1, display: "flex", flexDirection: "column", justifyContent: "center", gap: 28, minHeight: 0 }}>
      <div style={{ display: "flex", gap: 16 }}>
        {steps.map((s) => (
          <div key={s.n} style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", textAlign: "center", padding: "28px 18px", borderRadius: 14, background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)" }}>
            <div style={{ width: 44, height: 44, borderRadius: "50%", background: `${GREEN}25`, border: `2px solid ${GREEN}60`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 18, fontWeight: 900, color: GREEN, marginBottom: 14 }}>{s.n}</div>
            <div style={{ fontSize: 15, fontWeight: 800, color: "#fff", marginBottom: 6 }}>{s.label}</div>
            <div style={{ fontSize: 12, color: "rgba(255,255,255,0.45)", fontWeight: 500 }}>{s.desc}</div>
          </div>
        ))}
      </div>
      <div style={{ textAlign: "center", padding: "14px 24px", borderRadius: 12, background: `${ORANGE}15`, border: `1px solid ${ORANGE}40` }}>
        <span style={{ fontSize: 14, fontWeight: 700, color: ORANGE }}>This is not a concept. This is a working product — live today.</span>
      </div>
    </div>
  );
}

function OpportunitySlide() {
  const stats = [
    { value: "212,000+", label: "Households", sub: "Oriental Mindoro", color: GREEN, icon: "🏠" },
    { value: "538,000+", label: "Annual Visitors", sub: "Verified tourism data", color: ORANGE, icon: "✈️" },
    { value: "10%", label: "Initial 3-Year Target", sub: "Household penetration", color: BLUE, icon: "🎯" },
  ];
  return (
    <div style={{ flex: 1, display: "flex", alignItems: "center", justifyContent: "center", gap: 24 }}>
      {stats.map((s) => (
        <GlassCard key={s.label} style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", textAlign: "center", padding: "36px 24px" }}>
          <div style={{ width: 48, height: 48, borderRadius: 14, background: `${s.color}20`, border: `1px solid ${s.color}40`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 18, fontSize: 22 }}>{s.icon}</div>
          <div style={{ fontSize: 46, fontWeight: 900, color: "#fff", lineHeight: 1 }}>{s.value}</div>
          <div style={{ fontSize: 14, color: "rgba(255,255,255,0.6)", fontWeight: 700, marginTop: 10 }}>{s.label}</div>
          <div style={{ fontSize: 11, color: "rgba(255,255,255,0.3)", fontWeight: 500, marginTop: 4 }}>{s.sub}</div>
        </GlassCard>
      ))}
    </div>
  );
}

function BusinessSlide() {
  const fees = [
    { label: "Booking Fee", amount: "₱5", color: GREEN },
    { label: "Convenience Fee", amount: "₱5", color: ORANGE },
    { label: "Merchant Fee", amount: "₱5", color: BLUE },
  ];
  return (
    <div style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 24 }}>
      <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
        {fees.map((f, i) => (
          <div key={f.label} style={{ display: "flex", alignItems: "center", gap: 16 }}>
            {i > 0 && <span style={{ fontSize: 28, color: "rgba(255,255,255,0.3)", fontWeight: 300 }}>+</span>}
            <div style={{ display: "flex", flexDirection: "column", alignItems: "center", padding: "24px 32px", borderRadius: 16, background: `${f.color}12`, border: `2px solid ${f.color}50`, minWidth: 130, textAlign: "center" }}>
              <div style={{ fontSize: 12, color: f.color, fontWeight: 700, textTransform: "uppercase", letterSpacing: 1, marginBottom: 8 }}>{f.label}</div>
              <div style={{ fontSize: 48, fontWeight: 900, color: "#fff", lineHeight: 1 }}>{f.amount}</div>
            </div>
          </div>
        ))}
      </div>
      <span style={{ fontSize: 28, color: ORANGE, fontWeight: 300 }}>↓</span>
      <div style={{ display: "flex", flexDirection: "column", alignItems: "center", padding: "20px 48px", borderRadius: 16, background: `${ORANGE}15`, border: `2px solid ${ORANGE}60`, textAlign: "center" }}>
        <div style={{ fontSize: 12, color: ORANGE, fontWeight: 700, textTransform: "uppercase", letterSpacing: 1, marginBottom: 6 }}>Platform Revenue Per Order</div>
        <div style={{ fontSize: 56, fontWeight: 900, color: "#fff", lineHeight: 1 }}>₱15</div>
      </div>
      <p style={{ fontSize: 15, color: "rgba(255,255,255,0.4)", fontStyle: "italic", margin: 0 }}>Simple. Fair. Predictable.</p>
    </div>
  );
}

function EcosystemSlide() {
  const nodes = [
    { label: "Food", color: GREEN, icon: "🍔", top: "8%", left: "50%" },
    { label: "Transport", color: BLUE, icon: "🏍️", top: "36%", left: "83%" },
    { label: "Events", color: ORANGE, icon: "🎟️", top: "72%", left: "68%" },
    { label: "Stays", color: GOLD, icon: "🛏️", top: "72%", left: "32%" },
    { label: "Tourism", color: "#ec4899", icon: "📍", top: "36%", left: "17%" },
  ];
  return (
    <div style={{ flex: 1, position: "relative", minHeight: 0 }}>
      <div style={{ position: "absolute", top: "50%", left: "50%", transform: "translate(-50%,-50%)", zIndex: 4 }}>
        <div style={{ width: 100, height: 100, borderRadius: "50%", background: `linear-gradient(135deg, ${GREEN}, ${ORANGE})`, display: "flex", alignItems: "center", justifyContent: "center", boxShadow: `0 0 40px ${GREEN}40` }}>
          <div style={{ width: 80, height: 80, borderRadius: "50%", background: DARK, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 11, fontWeight: 900, color: "#fff", textAlign: "center", lineHeight: 1.2 }}>Byahe<br />365</div>
        </div>
      </div>
      {nodes.map((n) => (
        <div key={n.label} style={{ position: "absolute", top: n.top, left: n.left, transform: "translateX(-50%)", display: "flex", flexDirection: "column", alignItems: "center", gap: 6, zIndex: 3 }}>
          <div style={{ width: 52, height: 52, borderRadius: 14, background: `${n.color}20`, border: `1px solid ${n.color}45`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 22 }}>{n.icon}</div>
          <span style={{ fontSize: 12, fontWeight: 800, color: "#fff", whiteSpace: "nowrap" }}>{n.label}</span>
        </div>
      ))}
      <p style={{ position: "absolute", bottom: 0, left: 0, right: 0, textAlign: "center", fontSize: 13, color: "rgba(255,255,255,0.4)", fontStyle: "italic", margin: 0 }}>Everything connected.</p>
    </div>
  );
}

function TractionSlide() {
  const items = [
    { icon: "⚡", metric: "Working MVP", label: "Real customer journey — order to delivery" },
    { icon: "🤝", metric: "15 Merchant Partners", label: "Preparing for pilot onboarding" },
    { icon: "🏛️", metric: "Pilot Preparation", label: "Initial LGU discussions underway" },
    { icon: "✅", metric: "KYC Implemented", label: "Consumer, merchant, and rider onboarding" },
  ];
  return (
    <div style={{ flex: 1, display: "grid", gridTemplateColumns: "1fr 1fr", gap: 16, alignContent: "center" }}>
      {items.map((it) => (
        <div key={it.metric} style={{ display: "flex", gap: 14, alignItems: "center", padding: "22px 24px", borderRadius: 14, background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)" }}>
          <div style={{ width: 44, height: 44, borderRadius: 12, background: `${GREEN}20`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 20, flexShrink: 0 }}>{it.icon}</div>
          <div>
            <div style={{ fontSize: 16, fontWeight: 800, color: "#fff" }}>{it.metric}</div>
            <div style={{ fontSize: 12, color: "rgba(255,255,255,0.4)", marginTop: 4, fontWeight: 500 }}>{it.label}</div>
          </div>
        </div>
      ))}
    </div>
  );
}

function TeamSlide() {
  const members = [
    { name: "Christian Errol Mercado", role: "Founder", expertise: "Product · Technology · Operations", icon: "💻" },
    { name: "Ernan De Guzman", role: "Operations Lead", expertise: "10+ years logistics & food operations", icon: "🚚" },
    { name: "Ivy Rose Bulan", role: "Business Development", expertise: "Research · Client Relations · TESDA", icon: "🤝" },
  ];
  return (
    <div style={{ flex: 1, display: "flex", alignItems: "center", justifyContent: "center", gap: 20 }}>
      {members.map((m) => (
        <div key={m.name} style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", textAlign: "center", padding: "32px 20px", borderRadius: 16, background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)" }}>
          <div style={{ width: 60, height: 60, borderRadius: "50%", background: `${GREEN}22`, border: `1px solid ${GREEN}45`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 26, marginBottom: 16 }}>{m.icon}</div>
          <div style={{ fontSize: 16, fontWeight: 800, color: "#fff", lineHeight: 1.25 }}>{m.name}</div>
          <div style={{ fontSize: 13, color: ORANGE, fontWeight: 700, marginTop: 6 }}>{m.role}</div>
          <div style={{ fontSize: 11, color: "rgba(255,255,255,0.4)", marginTop: 8, lineHeight: 1.5, fontWeight: 500 }}>{m.expertise}</div>
        </div>
      ))}
    </div>
  );
}

function RoadmapSlide() {
  const steps = [
    { phase: "Current", label: "Food Delivery", status: "LIVE", color: "#22c55e" },
    { phase: "Next", label: "Ticketing", status: "NEXT", color: ORANGE },
    { phase: "Then", label: "TNVS", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
    { phase: "Then", label: "Stays", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
    { phase: "Vision", label: "Tourism Super App", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
  ];
  return (
    <div style={{ flex: 1, display: "flex", alignItems: "center", gap: 8 }}>
      {steps.map((s, i) => {
        const isLive = s.status === "LIVE";
        const isNext = s.status === "NEXT";
        const badge = isLive ? <span style={{ fontSize: 9, fontWeight: 900, color: "#22c55e", padding: "2px 8px", borderRadius: 4, background: "rgba(22,163,74,0.15)" }}>LIVE</span> : isNext ? <span style={{ fontSize: 9, fontWeight: 900, color: ORANGE, padding: "2px 8px", borderRadius: 4, background: `${ORANGE}20` }}>NEXT</span> : null;
        const borderColor = isLive || isNext ? `${s.color}45` : "rgba(255,255,255,0.08)";
        return (
          <div key={s.label} style={{ display: "flex", alignItems: "center", flex: 1 }}>
            <div style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", gap: 8, padding: "28px 12px", borderRadius: 14, background: "rgba(255,255,255,0.04)", border: `1px solid ${borderColor}`, textAlign: "center" }}>
              <span style={{ fontSize: 10, fontWeight: 800, color: "rgba(255,255,255,0.3)", textTransform: "uppercase", letterSpacing: 1 }}>{s.phase}</span>
              <div style={{ width: 14, height: 14, borderRadius: "50%", background: isLive || isNext ? s.color : "rgba(255,255,255,0.15)" }} />
              {badge}
              <span style={{ fontSize: 13, fontWeight: 800, color: s.color, lineHeight: 1.3 }}>{s.label}</span>
            </div>
            {i < steps.length - 1 && <span style={{ fontSize: 20, color: "rgba(255,255,255,0.15)", flexShrink: 0 }}>→</span>}
          </div>
        );
      })}
    </div>
  );
}

function FinaleSlide() {
  return (
    <div style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", textAlign: "center", position: "relative", zIndex: 2 }}>
      <div style={{ width: 60, height: 60, borderRadius: 16, background: `${GREEN}40`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 28, fontSize: 26 }}>🚀</div>
      <h1 style={{ margin: 0, fontSize: 42, fontWeight: 900, color: "#fff", lineHeight: 1.12, letterSpacing: "-1px", maxWidth: "80%" }}>Convenience Should Not Depend on Where You Live</h1>
      <p style={{ margin: "20px 0 0", fontSize: 22, color: ORANGE, fontWeight: 700 }}>One App. One Account. One Platform.</p>
      <p style={{ margin: "16px 0 0", fontSize: 16, color: "rgba(255,255,255,0.4)", maxWidth: "65%", lineHeight: 1.5, fontWeight: 500 }}>Food. Travel. Activities. Everyday convenience — for every province.</p>
      <div style={{ marginTop: 28, display: "inline-flex", alignItems: "center", gap: 10, padding: "8px 22px", borderRadius: 100, background: "rgba(255,255,255,0.08)", border: "1px solid rgba(255,255,255,0.12)" }}>
        <span style={{ fontSize: 12, fontWeight: 800, color: "#fff", letterSpacing: 1.5 }}>Thank You · INNOSTAGE 2026</span>
      </div>
    </div>
  );
}
