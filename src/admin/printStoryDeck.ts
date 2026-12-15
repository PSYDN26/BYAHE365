import { STORY_SLIDES } from "../lib/presentationDataV2";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";
const BLUE = "#0284c7";
const GOLD = "#eab308";
const DARK_BG = "#0a0f0d";

function px(v: string | number) {
  return typeof v === "number" ? `${v}px` : v;
}

function card(content: string, extra = "") {
  return `<div style="background:rgba(255,255,255,0.04);border:1px solid rgba(255,255,255,0.08);border-radius:14px;${extra}">${content}</div>`;
}

function chapterMarker(chapter: number, label: string) {
  return `
    <div style="display:flex;align-items:center;gap:10px;margin-bottom:22px;flex-shrink:0;">
      <div style="width:26px;height:26px;border-radius:7px;background:${ORANGE}30;border:1px solid ${ORANGE}50;display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:900;color:${ORANGE};text-align:center;line-height:26px;">${chapter}</div>
      <span style="font-size:10px;font-weight:800;color:rgba(255,255,255,0.35);text-transform:uppercase;letter-spacing:2px;">${label}</span>
      <div style="flex:1;height:1px;background:rgba(255,255,255,0.06);"></div>
    </div>`;
}

function slideTitle(title: string, subtitle?: string) {
  return `
    <div style="flex-shrink:0;margin-bottom:28px;">
      <h2 style="margin:0;font-size:34px;font-weight:900;color:#fff;line-height:1.12;letter-spacing:-0.5px;">${title}</h2>
      ${subtitle ? `<p style="margin:8px 0 0;font-size:18px;color:rgba(255,255,255,0.5);font-weight:600;">${subtitle}</p>` : ""}
    </div>`;
}

// ─── Slide renderers ─────────────────────────────────────────────────────────

function renderIntro(): string {
  return `
    <div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;position:relative;z-index:2;">
      <div style="width:64px;height:64px;border-radius:16px;background:${GREEN}40;display:flex;align-items:center;justify-content:center;margin-bottom:28px;">
        <div style="font-size:28px;">🚀</div>
      </div>
      <h1 style="margin:0;font-size:44px;font-weight:900;color:#fff;line-height:1.12;letter-spacing:-1px;max-width:80%;">Convenience Should Not Depend on Where You Live</h1>
      <p style="margin:20px 0 0;font-size:24px;color:${ORANGE};font-weight:700;">One App. One Account. One Platform.</p>
      <div style="margin-top:28px;display:inline-flex;align-items:center;gap:10px;padding:8px 22px;border-radius:100px;background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.12);">
        <div style="width:7px;height:7px;border-radius:50%;background:${ORANGE};"></div>
        <span style="font-size:12px;font-weight:800;color:#fff;letter-spacing:1.5px;">INNOSTAGE 2026</span>
      </div>
    </div>`;
}

function renderContrast(): string {
  const metro = [
    "Food arrives in minutes",
    "Ride arrives in minutes",
    "Everything is one tap away",
    "Seamless, certain, simple",
  ];
  const province = [
    "Message on Facebook — wait hours",
    "Call a restaurant — no answer",
    "Send GCash — hope it arrives",
    "No tracking, no certainty",
  ];

  const metroRows = metro.map(t => `
    <div style="display:flex;align-items:center;gap:10px;padding:11px 14px;border-radius:10px;background:rgba(22,163,74,0.07);border:1px solid rgba(22,163,74,0.15);margin-bottom:10px;">
      <div style="width:22px;height:22px;border-radius:6px;background:rgba(22,163,74,0.18);flex-shrink:0;display:flex;align-items:center;justify-content:center;font-size:11px;">✓</div>
      <span style="font-size:13px;color:rgba(255,255,255,0.78);font-weight:500;">${t}</span>
    </div>`).join("");

  const provinceRows = province.map(t => `
    <div style="display:flex;align-items:center;gap:10px;padding:11px 14px;border-radius:10px;background:rgba(220,38,38,0.07);border:1px solid rgba(220,38,38,0.15);margin-bottom:10px;">
      <div style="width:22px;height:22px;border-radius:6px;background:rgba(220,38,38,0.18);flex-shrink:0;display:flex;align-items:center;justify-content:center;font-size:11px;color:#ef4444;">✕</div>
      <span style="font-size:13px;color:rgba(255,255,255,0.6);font-weight:500;">${t}</span>
    </div>`).join("");

  return `
    <div style="flex:1;display:grid;grid-template-columns:1fr 48px 1fr;gap:20px;align-items:center;min-height:0;">
      <div>
        <div style="padding:8px 12px;border-radius:10px;background:rgba(22,163,74,0.12);border:1px solid rgba(22,163,74,0.28);text-align:center;margin-bottom:14px;">
          <span style="font-size:12px;font-weight:900;color:#22c55e;text-transform:uppercase;letter-spacing:1.5px;">Metro Manila</span>
        </div>
        ${metroRows}
      </div>
      <div style="display:flex;align-items:center;justify-content:center;">
        <span style="font-size:28px;color:rgba(255,255,255,0.2);">→</span>
      </div>
      <div>
        <div style="padding:8px 12px;border-radius:10px;background:rgba(220,38,38,0.12);border:1px solid rgba(220,38,38,0.28);text-align:center;margin-bottom:14px;">
          <span style="font-size:12px;font-weight:900;color:#ef4444;text-transform:uppercase;letter-spacing:1.5px;">Oriental Mindoro</span>
        </div>
        ${provinceRows}
      </div>
    </div>`;
}

function renderMvpDemo(): string {
  const steps = [
    { n: "1", label: "Browse Restaurants", desc: "Real menus from local merchants" },
    { n: "2", label: "Place an Order", desc: "Seamless cart & checkout" },
    { n: "3", label: "Track in Real-Time", desc: "Live rider location on map" },
    { n: "4", label: "Order Delivered", desc: "End-to-end, no guesswork" },
  ];
  const cards = steps.map(s => `
    <div style="flex:1;display:flex;flex-direction:column;align-items:center;text-align:center;padding:28px 18px;border-radius:14px;background:rgba(255,255,255,0.04);border:1px solid rgba(255,255,255,0.08);">
      <div style="width:44px;height:44px;border-radius:50%;background:${GREEN}25;border:2px solid ${GREEN}60;display:flex;align-items:center;justify-content:center;font-size:18px;font-weight:900;color:${GREEN};margin-bottom:14px;">${s.n}</div>
      <div style="font-size:15px;font-weight:800;color:#fff;margin-bottom:6px;">${s.label}</div>
      <div style="font-size:12px;color:rgba(255,255,255,0.45);font-weight:500;">${s.desc}</div>
    </div>`).join("");

  return `
    <div style="flex:1;display:flex;flex-direction:column;justify-content:center;gap:28px;min-height:0;">
      <div style="display:flex;gap:16px;">${cards}</div>
      <div style="text-align:center;padding:14px 24px;border-radius:12px;background:${ORANGE}15;border:1px solid ${ORANGE}40;">
        <span style="font-size:14px;font-weight:700;color:${ORANGE};">This is not a concept. This is a working product — live today.</span>
      </div>
    </div>`;
}

function renderOpportunity(): string {
  const stats = [
    { value: "212,000+", label: "Households", sub: "Oriental Mindoro", color: GREEN },
    { value: "538,000+", label: "Annual Visitors", sub: "Verified tourism data", color: ORANGE },
    { value: "10%", label: "Initial 3-Year Target", sub: "Household penetration", color: BLUE },
  ];

  const cards = stats.map(s => `
    <div style="flex:1;display:flex;flex-direction:column;align-items:center;text-align:center;padding:36px 24px;border-radius:16px;background:rgba(255,255,255,0.04);border:1px solid rgba(255,255,255,0.08);">
      <div style="width:48px;height:48px;border-radius:14px;background:${s.color}20;border:1px solid ${s.color}40;display:flex;align-items:center;justify-content:center;margin-bottom:18px;font-size:22px;">📊</div>
      <div style="font-size:46px;font-weight:900;color:#fff;line-height:1;">${s.value}</div>
      <div style="font-size:14px;color:rgba(255,255,255,0.6);font-weight:700;margin-top:10px;">${s.label}</div>
      <div style="font-size:11px;color:rgba(255,255,255,0.3);font-weight:500;margin-top:4px;">${s.sub}</div>
    </div>`).join("");

  return `<div style="flex:1;display:flex;align-items:center;justify-content:center;gap:24px;">${cards}</div>`;
}

function renderBusiness(): string {
  const fees = [
    { label: "Booking Fee", amount: "₱5", color: GREEN },
    { label: "Convenience Fee", amount: "₱5", color: ORANGE },
    { label: "Merchant Fee", amount: "₱5", color: BLUE },
  ];

  const feeCards = fees.map((f, i) => `
    ${i > 0 ? `<div style="font-size:28px;color:rgba(255,255,255,0.3);font-weight:300;align-self:center;">+</div>` : ""}
    <div style="display:flex;flex-direction:column;align-items:center;padding:24px 32px;border-radius:16px;background:${f.color}12;border:2px solid ${f.color}50;min-width:130px;text-align:center;">
      <div style="font-size:12px;color:${f.color};font-weight:700;text-transform:uppercase;letter-spacing:1px;margin-bottom:8px;">${f.label}</div>
      <div style="font-size:48px;font-weight:900;color:#fff;line-height:1;">${f.amount}</div>
    </div>`).join("");

  return `
    <div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:24px;">
      <div style="display:flex;align-items:center;gap:16px;">${feeCards}</div>
      <div style="font-size:28px;color:${ORANGE};font-weight:300;">↓</div>
      <div style="display:flex;flex-direction:column;align-items:center;padding:20px 48px;border-radius:16px;background:${ORANGE}15;border:2px solid ${ORANGE}60;text-align:center;">
        <div style="font-size:12px;color:${ORANGE};font-weight:700;text-transform:uppercase;letter-spacing:1px;margin-bottom:6px;">Platform Revenue Per Order</div>
        <div style="font-size:56px;font-weight:900;color:#fff;line-height:1;">₱15</div>
      </div>
      <p style="font-size:15px;color:rgba(255,255,255,0.4);font-style:italic;margin:0;">Simple. Fair. Predictable.</p>
    </div>`;
}

function renderEcosystem(): string {
  const nodes = [
    { label: "Food", color: GREEN, icon: "🍔", top: "8%", left: "50%", transform: "translateX(-50%)" },
    { label: "Transport", color: BLUE, icon: "🏍️", top: "36%", left: "83%", transform: "translateX(-50%)" },
    { label: "Events", color: ORANGE, icon: "🎟️", top: "72%", left: "68%", transform: "translateX(-50%)" },
    { label: "Stays", color: GOLD, icon: "🛏️", top: "72%", left: "32%", transform: "translateX(-50%)" },
    { label: "Tourism", color: "#ec4899", icon: "📍", top: "36%", left: "17%", transform: "translateX(-50%)" },
  ];

  const nodeEls = nodes.map(n => `
    <div style="position:absolute;top:${n.top};left:${n.left};transform:${n.transform};display:flex;flex-direction:column;align-items:center;gap:6px;z-index:3;">
      <div style="width:52px;height:52px;border-radius:14px;background:${n.color}20;border:1px solid ${n.color}45;display:flex;align-items:center;justify-content:center;font-size:22px;">${n.icon}</div>
      <span style="font-size:12px;font-weight:800;color:#fff;white-space:nowrap;">${n.label}</span>
    </div>`).join("");

  return `
    <div style="flex:1;position:relative;min-height:0;">
      <div style="position:absolute;top:50%;left:50%;transform:translate(-50%,-50%);z-index:4;">
        <div style="width:100px;height:100px;border-radius:50%;background:linear-gradient(135deg,${GREEN},${ORANGE});display:flex;align-items:center;justify-content:center;box-shadow:0 0 40px ${GREEN}40;">
          <div style="width:80px;height:80px;border-radius:50%;background:${DARK_BG};display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:900;color:#fff;text-align:center;line-height:1.2;">Byahe<br>365</div>
        </div>
      </div>
      ${nodeEls}
      <p style="position:absolute;bottom:0;left:0;right:0;text-align:center;font-size:13px;color:rgba(255,255,255,0.4);font-style:italic;margin:0;">Everything connected.</p>
    </div>`;
}

function renderTraction(): string {
  const items = [
    { icon: "⚡", metric: "Working MVP", label: "Real customer journey — order to delivery" },
    { icon: "🤝", metric: "15 Merchant Partners", label: "Preparing for pilot onboarding" },
    { icon: "🏛️", metric: "Pilot Preparation", label: "Initial LGU discussions underway" },
    { icon: "✅", metric: "KYC Implemented", label: "Consumer, merchant, and rider onboarding" },
  ];

  const cards = items.map(it => `
    <div style="display:flex;gap:14px;align-items:center;padding:22px 24px;border-radius:14px;background:rgba(255,255,255,0.04);border:1px solid rgba(255,255,255,0.08);">
      <div style="width:44px;height:44px;border-radius:12px;background:${GREEN}20;display:flex;align-items:center;justify-content:center;font-size:20px;flex-shrink:0;">${it.icon}</div>
      <div>
        <div style="font-size:16px;font-weight:800;color:#fff;">${it.metric}</div>
        <div style="font-size:12px;color:rgba(255,255,255,0.4);margin-top:4px;font-weight:500;">${it.label}</div>
      </div>
    </div>`).join("");

  return `<div style="flex:1;display:grid;grid-template-columns:1fr 1fr;gap:16px;align-content:center;">${cards}</div>`;
}

function renderTeam(): string {
  const members = [
    { name: "Christian Errol Mercado", role: "Founder", expertise: "Product · Technology · Operations", icon: "💻" },
    { name: "Ernan De Guzman", role: "Operations Lead", expertise: "10+ years logistics & food operations", icon: "🚚" },
    { name: "Ivy Rose Bulan", role: "Business Development", expertise: "Research · Client Relations · TESDA", icon: "🤝" },
  ];

  const cards = members.map(m => `
    <div style="flex:1;display:flex;flex-direction:column;align-items:center;text-align:center;padding:32px 20px;border-radius:16px;background:rgba(255,255,255,0.04);border:1px solid rgba(255,255,255,0.08);">
      <div style="width:60px;height:60px;border-radius:50%;background:${GREEN}22;border:1px solid ${GREEN}45;display:flex;align-items:center;justify-content:center;font-size:26px;margin-bottom:16px;">${m.icon}</div>
      <div style="font-size:16px;font-weight:800;color:#fff;line-height:1.25;">${m.name}</div>
      <div style="font-size:13px;color:${ORANGE};font-weight:700;margin-top:6px;">${m.role}</div>
      <div style="font-size:11px;color:rgba(255,255,255,0.4);margin-top:8px;line-height:1.5;font-weight:500;">${m.expertise}</div>
    </div>`).join("");

  return `<div style="flex:1;display:flex;align-items:center;justify-content:center;gap:20px;">${cards}</div>`;
}

function renderRoadmap(): string {
  const steps = [
    { phase: "Current", label: "Food Delivery", status: "LIVE", color: "#22c55e" },
    { phase: "Next", label: "Ticketing", status: "NEXT", color: ORANGE },
    { phase: "Then", label: "TNVS", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
    { phase: "Then", label: "Stays", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
    { phase: "Vision", label: "Tourism Super App", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
  ];

  const stepEls = steps.map((s, i) => {
    const isLive = s.status === "LIVE";
    const isNext = s.status === "NEXT";
    const badge = isLive
      ? `<span style="font-size:9px;font-weight:900;color:#22c55e;padding:2px 8px;border-radius:4px;background:rgba(22,163,74,0.15);">LIVE</span>`
      : isNext
        ? `<span style="font-size:9px;font-weight:900;color:${ORANGE};padding:2px 8px;border-radius:4px;background:${ORANGE}20;">NEXT</span>`
        : "";
    const borderColor = isLive ? `${s.color}45` : isNext ? `${s.color}45` : "rgba(255,255,255,0.08)";
    const arrow = i < steps.length - 1
      ? `<div style="font-size:20px;color:rgba(255,255,255,0.15);align-self:center;flex-shrink:0;">→</div>`
      : "";
    return `
      <div style="display:flex;align-items:center;flex:1;">
        <div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:8px;padding:28px 12px;border-radius:14px;background:rgba(255,255,255,0.04);border:1px solid ${borderColor};text-align:center;">
          <span style="font-size:10px;font-weight:800;color:rgba(255,255,255,0.3);text-transform:uppercase;letter-spacing:1px;">${s.phase}</span>
          <div style="width:14px;height:14px;border-radius:50%;background:${isLive || isNext ? s.color : "rgba(255,255,255,0.15)"};">${isLive || isNext ? "" : ""}</div>
          ${badge}
          <span style="font-size:13px;font-weight:800;color:${s.color};line-height:1.3;">${s.label}</span>
        </div>
        ${arrow}
      </div>`;
  }).join("");

  return `<div style="flex:1;display:flex;align-items:center;gap:8px;">${stepEls}</div>`;
}

function renderFinale(): string {
  return `
    <div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;position:relative;z-index:2;">
      <div style="width:60px;height:60px;border-radius:16px;background:${GREEN}40;display:flex;align-items:center;justify-content:center;margin-bottom:28px;font-size:26px;">🚀</div>
      <h1 style="margin:0;font-size:42px;font-weight:900;color:#fff;line-height:1.12;letter-spacing:-1px;max-width:80%;">Convenience Should Not Depend on Where You Live</h1>
      <p style="margin:20px 0 0;font-size:22px;color:${ORANGE};font-weight:700;">One App. One Account. One Platform.</p>
      <p style="margin:16px 0 0;font-size:16px;color:rgba(255,255,255,0.4);max-width:65%;line-height:1.5;font-weight:500;">Food. Travel. Activities. Everyday convenience — for every province.</p>
      <div style="margin-top:28px;display:inline-flex;align-items:center;gap:10px;padding:8px 22px;border-radius:100px;background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.12);">
        <span style="font-size:12px;font-weight:800;color:#fff;letter-spacing:1.5px;">Thank You · INNOSTAGE 2026</span>
      </div>
    </div>`;
}

// ─── Slide body router ────────────────────────────────────────────────────────

function renderSlideBody(kind: string): string {
  switch (kind) {
    case "intro":       return renderIntro();
    case "familiar":    return renderContrast();
    case "mvp_demo":    return renderMvpDemo();
    case "opportunity": return renderOpportunity();
    case "business":    return renderBusiness();
    case "ecosystem":   return renderEcosystem();
    case "traction":    return renderTraction();
    case "team":        return renderTeam();
    case "invitation":  return renderRoadmap();
    case "finale":      return renderFinale();
    default:            return "";
  }
}

function buildSlideHTML(slide: (typeof STORY_SLIDES)[number], index: number): string {
  const isIntroOrFinale = slide.kind === "intro" || slide.kind === "finale";
  const bg = isIntroOrFinale
    ? `linear-gradient(135deg, ${GREEN} 0%, #062821 55%, ${DARK_BG} 100%)`
    : `linear-gradient(165deg, ${DARK_BG} 0%, #0f1a16 50%, ${DARK_BG} 100%)`;

  const header = isIntroOrFinale ? "" : chapterMarker(slide.chapter, slide.chapterLabel) + slideTitle(slide.title, slide.subtitle);

  return `
    <section class="slide" style="background:${bg};">
      <div class="glow-tl"></div>
      <div class="glow-br"></div>
      <div class="safe">
        ${header}
        ${renderSlideBody(slide.kind)}
      </div>
      <div class="slide-num">${index + 1} / ${STORY_SLIDES.length}</div>
    </section>`;
}

// ─── Public entry point ───────────────────────────────────────────────────────

export function printStoryDeck() {
  const slidesHTML = STORY_SLIDES.map((s, i) => buildSlideHTML(s, i)).join("\n");

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <title>Byahe365 · Investor Story Deck</title>
  <style>
    @import url('https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800;900&display=swap');

    *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }

    body {
      background: #0a0f0d;
      font-family: 'Plus Jakarta Sans', sans-serif;
    }

    .slide {
      position: relative;
      width: 297mm;
      height: 167.0625mm; /* 297mm × 9/16 */
      display: flex;
      flex-direction: column;
      overflow: hidden;
      page-break-after: always;
      break-after: page;
    }

    .safe {
      position: relative;
      z-index: 2;
      flex: 1;
      display: flex;
      flex-direction: column;
      padding: 8.5mm 10mm 8mm;
      overflow: hidden;
    }

    .glow-tl {
      position: absolute;
      top: -8%; left: 8%;
      width: 28%; height: 40%;
      border-radius: 50%;
      background: ${GREEN}12;
      filter: blur(70px);
      pointer-events: none;
    }

    .glow-br {
      position: absolute;
      bottom: -8%; right: 6%;
      width: 24%; height: 36%;
      border-radius: 50%;
      background: ${ORANGE}0a;
      filter: blur(70px);
      pointer-events: none;
    }

    .slide-num {
      position: absolute;
      bottom: 4mm;
      right: 7mm;
      font-size: 9px;
      font-weight: 700;
      color: rgba(255,255,255,0.2);
      z-index: 3;
    }

    @page {
      size: A4 landscape;
      margin: 0;
    }

    @media print {
      body { background: transparent; }
      .slide { page-break-after: always; break-after: page; }
      .slide:last-child { page-break-after: avoid; break-after: avoid; }
    }
  </style>
</head>
<body>
  ${slidesHTML}
  <script>
    window.addEventListener('load', () => setTimeout(() => window.print(), 400));
  </script>
</body>
</html>`;

  const win = window.open("", "_blank", "width=1200,height=800");
  if (!win) {
    alert("Pop-up blocked. Please allow pop-ups for this site and try again.");
    return;
  }
  win.document.open();
  win.document.write(html);
  win.document.close();
}
