import { STORY_SLIDES, StorySlide } from "../lib/presentationDataV2";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";
const BLUE = "#0284c7";
const GOLD = "#eab308";
const DARK = "#0a0f0d";

// ─── Slide HTML renderers ─────────────────────────────────────────────────────

function chapterMarker(slide: StorySlide): string {
  if (slide.kind === "intro" || slide.kind === "finale") return "";
  return `
    <div class="chapter-marker">
      <div class="chapter-badge">${slide.chapter}</div>
      <span class="chapter-label">${slide.chapterLabel}</span>
      <div class="chapter-line"></div>
    </div>`;
}

function slideTitle(slide: StorySlide): string {
  if (slide.kind === "intro" || slide.kind === "finale") return "";
  return `
    <div class="slide-title-block">
      <h2 class="slide-title">${slide.title}</h2>
      ${slide.subtitle ? `<p class="slide-subtitle">${slide.subtitle}</p>` : ""}
    </div>`;
}

function renderSlideBody(slide: StorySlide): string {
  switch (slide.kind) {
    case "intro": return renderIntro();
    case "familiar": return renderContrast();
    case "mvp_demo": return renderMvpDemo();
    case "opportunity": return renderOpportunity();
    case "business": return renderBusiness();
    case "ecosystem": return renderEcosystem();
    case "traction": return renderTraction();
    case "team": return renderTeam();
    case "invitation": return renderRoadmap();
    case "finale": return renderFinale();
    default: return "";
  }
}

function renderIntro(): string {
  return `
    <div class="slide-body intro-body">
      <div class="icon-badge">🚀</div>
      <h1 class="hero-title">Convenience Should Not Depend on Where You Live</h1>
      <p class="hero-accent">One App. One Account. One Platform.</p>
      <div class="badge-pill"><span class="badge-dot"></span>INNOSTAGE 2026</div>
    </div>`;
}

function renderContrast(): string {
  const metro = ["Food arrives in minutes", "Ride arrives in minutes", "Everything is one tap away", "Seamless, certain, simple"];
  const province = ["Message on Facebook — wait hours", "Call a restaurant — no answer", "Send GCash — hope it arrives", "No tracking, no certainty"];
  const metroRows = metro.map(t => `<div class="contrast-row ok"><div class="contrast-icon ok">✓</div><span>${t}</span></div>`).join("");
  const provinceRows = province.map(t => `<div class="contrast-row bad"><div class="contrast-icon bad">✕</div><span>${t}</span></div>`).join("");
  return `
    <div class="slide-body contrast-body">
      <div class="contrast-col">
        <div class="contrast-header ok">Metro Manila</div>
        ${metroRows}
      </div>
      <div class="contrast-arrow">→</div>
      <div class="contrast-col">
        <div class="contrast-header bad">Oriental Mindoro</div>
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
    <div class="mvp-card">
      <div class="mvp-num">${s.n}</div>
      <div class="mvp-label">${s.label}</div>
      <div class="mvp-desc">${s.desc}</div>
    </div>`).join("");
  return `
    <div class="slide-body mvp-body">
      <div class="mvp-row">${cards}</div>
      <div class="mvp-banner">This is not a concept. This is a working product — live today.</div>
    </div>`;
}

function renderOpportunity(): string {
  const stats = [
    { value: "212,000+", label: "Households", sub: "Oriental Mindoro", color: GREEN, icon: "🏠" },
    { value: "538,000+", label: "Annual Visitors", sub: "Verified tourism data", color: ORANGE, icon: "✈️" },
    { value: "10%", label: "Initial 3-Year Target", sub: "Household penetration", color: BLUE, icon: "🎯" },
  ];
  const cards = stats.map(s => `
    <div class="stat-card" style="--c:${s.color}">
      <div class="stat-icon">${s.icon}</div>
      <div class="stat-value">${s.value}</div>
      <div class="stat-label">${s.label}</div>
      <div class="stat-sub">${s.sub}</div>
    </div>`).join("");
  return `<div class="slide-body stats-body">${cards}</div>`;
}

function renderBusiness(): string {
  const fees = [
    { label: "Booking Fee", amount: "₱5", color: GREEN },
    { label: "Convenience Fee", amount: "₱5", color: ORANGE },
    { label: "Merchant Fee", amount: "₱5", color: BLUE },
  ];
  const feeCards = fees.map((f, i) => `${i > 0 ? '<span class="plus">+</span>' : ""}<div class="fee-card" style="--c:${f.color}"><div class="fee-label">${f.label}</div><div class="fee-amount">${f.amount}</div></div>`).join("");
  return `
    <div class="slide-body business-body">
      <div class="fee-row">${feeCards}</div>
      <span class="arrow-down">↓</span>
      <div class="revenue-box"><div class="revenue-label">Platform Revenue Per Order</div><div class="revenue-amount">₱15</div></div>
      <p class="business-tagline">Simple. Fair. Predictable.</p>
    </div>`;
}

function renderEcosystem(): string {
  const nodes = [
    { label: "Food", color: GREEN, icon: "🍔", top: "8%", left: "50%" },
    { label: "Transport", color: BLUE, icon: "🏍️", top: "36%", left: "83%" },
    { label: "Events", color: ORANGE, icon: "🎟️", top: "72%", left: "68%" },
    { label: "Stays", color: GOLD, icon: "🛏️", top: "72%", left: "32%" },
    { label: "Tourism", color: "#ec4899", icon: "📍", top: "36%", left: "17%" },
  ];
  const nodeEls = nodes.map(n => `<div class="eco-node" style="top:${n.top};left:${n.left};--c:${n.color}"><div class="eco-icon">${n.icon}</div><span class="eco-label">${n.label}</span></div>`).join("");
  return `
    <div class="slide-body eco-body">
      <div class="eco-center"><div class="eco-ring"><div class="eco-core">Byahe<br>365</div></div></div>
      ${nodeEls}
      <p class="eco-caption">Everything connected.</p>
    </div>`;
}

function renderTraction(): string {
  const items = [
    { icon: "⚡", metric: "Working MVP", label: "Real customer journey — order to delivery" },
    { icon: "🤝", metric: "15 Merchant Partners", label: "Preparing for pilot onboarding" },
    { icon: "🏛️", metric: "Pilot Preparation", label: "Initial LGU discussions underway" },
    { icon: "✅", metric: "KYC Implemented", label: "Consumer, merchant, and rider onboarding" },
  ];
  const cards = items.map(it => `<div class="traction-card"><div class="traction-icon">${it.icon}</div><div><div class="traction-metric">${it.metric}</div><div class="traction-label">${it.label}</div></div></div>`).join("");
  return `<div class="slide-body traction-body">${cards}</div>`;
}

function renderTeam(): string {
  const members = [
    { name: "Christian Errol Mercado", role: "Founder", expertise: "Product · Technology · Operations", icon: "💻" },
    { name: "Ernan De Guzman", role: "Operations Lead", expertise: "10+ years logistics & food operations", icon: "🚚" },
    { name: "Ivy Rose Bulan", role: "Business Development", expertise: "Research · Client Relations · TESDA", icon: "🤝" },
  ];
  const cards = members.map(m => `<div class="team-card"><div class="team-avatar">${m.icon}</div><div class="team-name">${m.name}</div><div class="team-role">${m.role}</div><div class="team-exp">${m.expertise}</div></div>`).join("");
  return `<div class="slide-body team-body">${cards}</div>`;
}

function renderRoadmap(): string {
  const steps = [
    { phase: "Current", label: "Food Delivery", status: "LIVE", color: "#22c55e" },
    { phase: "Next", label: "Ticketing", status: "NEXT", color: ORANGE },
    { phase: "Then", label: "TNVS", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
    { phase: "Then", label: "Stays", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
    { phase: "Vision", label: "Tourism Super App", status: "PLANNED", color: "rgba(255,255,255,0.3)" },
  ];
  const els = steps.map((s, i) => {
    const isLive = s.status === "LIVE";
    const isNext = s.status === "NEXT";
    const badge = isLive ? '<span class="rm-badge live">LIVE</span>' : isNext ? '<span class="rm-badge next">NEXT</span>' : "";
    const border = isLive || isNext ? `${s.color}45` : "rgba(255,255,255,0.08)";
    const arrow = i < steps.length - 1 ? '<span class="rm-arrow">→</span>' : "";
    return `<div class="rm-step-wrap"><div class="rm-step" style="border-color:${border}"><span class="rm-phase">${s.phase}</span><div class="rm-dot" style="background:${isLive || isNext ? s.color : "rgba(255,255,255,0.15)"}"></div>${badge}<span class="rm-label" style="color:${s.color}">${s.label}</span></div>${arrow}</div>`;
  }).join("");
  return `<div class="slide-body roadmap-body">${els}</div>`;
}

function renderFinale(): string {
  return `
    <div class="slide-body intro-body">
      <div class="icon-badge">🚀</div>
      <h1 class="hero-title">Convenience Should Not Depend on Where You Live</h1>
      <p class="hero-accent">One App. One Account. One Platform.</p>
      <p class="hero-sub">Food. Travel. Activities. Everyday convenience — for every province.</p>
      <div class="badge-pill">Thank You · INNOSTAGE 2026</div>
    </div>`;
}

// ─── Build complete HTML ──────────────────────────────────────────────────────

function buildSlideSection(slide: StorySlide, index: number): string {
  const isIntroOrFinale = slide.kind === "intro" || slide.kind === "finale";
  const bgClass = isIntroOrFinale ? "slide-intro" : "slide-standard";
  return `
    <section class="slide ${bgClass}" data-index="${index}" ${index === 0 ? 'data-active="true"' : ""}>
      <div class="glow-tl"></div>
      <div class="glow-br"></div>
      <div class="safe">
        ${chapterMarker(slide)}
        ${slideTitle(slide)}
        ${renderSlideBody(slide)}
      </div>
      <div class="slide-num">${index + 1} / ${STORY_SLIDES.length}</div>
    </section>`;
}

function buildNotesSection(slide: StorySlide, index: number): string {
  return `<div class="notes-page" data-index="${index}"><h3>Slide ${index + 1}: ${slide.title}</h3><p>${slide.notes}</p></div>`;
}

export function downloadOfflineDeck() {
  const slidesHTML = STORY_SLIDES.map((s, i) => buildSlideSection(s, i)).join("\n");
  const notesHTML = STORY_SLIDES.map((s, i) => buildNotesSection(s, i)).join("\n");

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>Byahe365 · Investor Story Deck</title>
<style>
*,*::before,*::after{box-sizing:border-box;margin:0;padding:0}
:root{--green:#0F5C4D;--orange:#F7941D;--blue:#0284c7;--gold:#eab308;--dark:#0a0f0d}
html,body{height:100%;overflow:hidden;background:var(--dark);font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,"Helvetica Neue",Arial,sans-serif;font-weight:400}

/* ── Toolbar ── */
.toolbar{position:fixed;top:0;left:0;right:0;height:44px;background:#0f172a;border-bottom:1px solid rgba(255,255,255,0.06);display:flex;align-items:center;gap:12px;padding:0 16px;z-index:100;transition:opacity .3s}
.toolbar.hidden{opacity:0;pointer-events:none}
.toolbar-brand{display:flex;align-items:center;gap:8px;font-size:13px;font-weight:900;color:#fff}
.toolbar-logo{width:24px;height:24px;border-radius:6px;background:var(--green);display:flex;align-items:center;justify-content:center;font-size:12px}
.toolbar-tag{font-size:10px;color:rgba(255,255,255,0.4);font-weight:600}
.toolbar-spacer{flex:1}
.toolbar-btn{display:flex;align-items:center;gap:6px;padding:5px 12px;border:1px solid rgba(255,255,255,0.1);background:transparent;color:rgba(255,255,255,0.5);font-size:11px;font-weight:700;border-radius:8;cursor:pointer;font-family:inherit;transition:all .15s}
.toolbar-btn:hover{background:rgba(255,255,255,0.06);color:#fff}

/* ── Slide container ── */
.deck{position:fixed;inset:0}
.slide{position:absolute;inset:0;display:none;flex-direction:column;overflow:hidden}
.slide[data-active="true"]{display:flex}
.slide-intro{background:linear-gradient(135deg,var(--green) 0%,#062821 55%,var(--dark) 100%)}
.slide-standard{background:linear-gradient(165deg,var(--dark) 0%,#0f1a16 50%,var(--dark) 100%)}
.glow-tl{position:absolute;top:-8%;left:8%;width:28%;height:40%;border-radius:50%;background:rgba(15,92,77,.12);filter:blur(70px);pointer-events:none}
.glow-br{position:absolute;bottom:-8%;right:6%;width:24%;height:36%;border-radius:50%;background:rgba(247,148,29,.04);filter:blur(70px);pointer-events:none}
.safe{position:relative;z-index:2;flex:1;display:flex;flex-direction:column;padding:24px 36px;overflow:hidden}
.slide-num{position:absolute;bottom:12px;right:20px;font-size:10px;font-weight:700;color:rgba(255,255,255,0.2)}

/* ── Chapter marker ── */
.chapter-marker{display:flex;align-items:center;gap:10px;margin-bottom:22px;flex-shrink:0}
.chapter-badge{width:26px;height:26px;border-radius:7px;background:rgba(247,148,29,.18);border:1px solid rgba(247,148,29,.3);display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:900;color:var(--orange)}
.chapter-label{font-size:10px;font-weight:800;color:rgba(255,255,255,.35);text-transform:uppercase;letter-spacing:2px}
.chapter-line{flex:1;height:1px;background:rgba(255,255,255,.06)}

/* ── Slide title ── */
.slide-title-block{flex-shrink:0;margin-bottom:28px}
.slide-title{font-size:34px;font-weight:900;color:#fff;line-height:1.12;letter-spacing:-.5px}
.slide-subtitle{margin:8px 0 0;font-size:18px;color:rgba(255,255,255,.5);font-weight:600}

/* ── Slide body ── */
.slide-body{flex:1;display:flex;flex-direction:column;min-height:0;overflow:hidden}

/* ── Intro / finale ── */
.intro-body{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;position:relative;z-index:2}
.icon-badge{width:64px;height:64px;border-radius:16px;background:rgba(15,92,77,.4);display:flex;align-items:center;justify-content:center;margin-bottom:28px;font-size:28px}
.hero-title{font-size:44px;font-weight:900;color:#fff;line-height:1.12;letter-spacing:-1px;max-width:80%}
.hero-accent{margin:20px 0 0;font-size:24px;color:var(--orange);font-weight:700}
.hero-sub{margin:16px 0 0;font-size:16px;color:rgba(255,255,255,.4);max-width:65%;line-height:1.5;font-weight:500}
.badge-pill{margin-top:28px;display:inline-flex;align-items:center;gap:10px;padding:8px 22px;border-radius:100px;background:rgba(255,255,255,.08);border:1px solid rgba(255,255,255,.12);font-size:12px;font-weight:800;color:#fff;letter-spacing:1.5px}
.badge-dot{width:7px;height:7px;border-radius:50%;background:var(--orange)}

/* ── Contrast ── */
.contrast-body{display:grid;grid-template-columns:1fr 48px 1fr;gap:20px;align-items:center;min-height:0}
.contrast-col{display:flex;flex-direction:column}
.contrast-header{text-align:center;padding:8px 12px;border-radius:10;margin-bottom:14px;font-size:12px;font-weight:900;text-transform:uppercase;letter-spacing:1.5px}
.contrast-header.ok{background:rgba(22,163,74,.12);border:1px solid rgba(22,163,74,.28);color:#22c55e}
.contrast-header.bad{background:rgba(220,38,38,.12);border:1px solid rgba(220,38,38,.28);color:#ef4444}
.contrast-row{display:flex;align-items:center;gap:10px;padding:11px 14px;border-radius:10;margin-bottom:10px}
.contrast-row.ok{background:rgba(22,163,74,.07);border:1px solid rgba(22,163,74,.15)}
.contrast-row.bad{background:rgba(220,38,38,.07);border:1px solid rgba(220,38,38,.15)}
.contrast-icon{width:22px;height:22px;border-radius:6px;flex-shrink:0;display:flex;align-items:center;justify-content:center;font-size:11px}
.contrast-icon.ok{background:rgba(22,163,74,.18);color:#22c55e}
.contrast-icon.bad{background:rgba(220,38,38,.18);color:#ef4444}
.contrast-row span{font-size:13px;font-weight:500}
.contrast-row.ok span{color:rgba(255,255,255,.78)}
.contrast-row.bad span{color:rgba(255,255,255,.6)}
.contrast-arrow{display:flex;align-items:center;justify-content:center;font-size:28px;color:rgba(255,255,255,.2)}

/* ── MVP demo ── */
.mvp-body{justify-content:center;gap:28px}
.mvp-row{display:flex;gap:16px}
.mvp-card{flex:1;display:flex;flex-direction:column;align-items:center;text-align:center;padding:28px 18px;border-radius:14;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08)}
.mvp-num{width:44px;height:44px;border-radius:50%;background:rgba(15,92,77,.25);border:2px solid rgba(15,92,77,.6);display:flex;align-items:center;justify-content:center;font-size:18px;font-weight:900;color:var(--green);margin-bottom:14px}
.mvp-label{font-size:15px;font-weight:800;color:#fff;margin-bottom:6px}
.mvp-desc{font-size:12px;color:rgba(255,255,255,.45);font-weight:500}
.mvp-banner{text-align:center;padding:14px 24px;border-radius:12;background:rgba(247,148,29,.15);border:1px solid rgba(247,148,29,.4);font-size:14px;font-weight:700;color:var(--orange)}

/* ── Opportunity ── */
.stats-body{flex-direction:row;align-items:center;justify-content:center;gap:24px}
.stat-card{flex:1;display:flex;flex-direction:column;align-items:center;text-align:center;padding:36px 24px;border-radius:16;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08)}
.stat-icon{width:48px;height:48px;border-radius:14;background:color-mix(in srgb,var(--c) 20%,transparent);border:1px solid color-mix(in srgb,var(--c) 40%,transparent);display:flex;align-items:center;justify-content:center;margin-bottom:18px;font-size:22px}
.stat-value{font-size:46px;font-weight:900;color:#fff;line-height:1}
.stat-label{font-size:14px;color:rgba(255,255,255,.6);font-weight:700;margin-top:10px}
.stat-sub{font-size:11px;color:rgba(255,255,255,.3);font-weight:500;margin-top:4px}

/* ── Business ── */
.business-body{align-items:center;justify-content:center;gap:24px}
.fee-row{display:flex;align-items:center;gap:16px}
.fee-card{display:flex;flex-direction:column;align-items:center;padding:24px 32px;border-radius:16;background:color-mix(in srgb,var(--c) 12%,transparent);border:2px solid color-mix(in srgb,var(--c) 50%,transparent);min-width:130px;text-align:center}
.fee-label{font-size:12px;color:var(--c);font-weight:700;text-transform:uppercase;letter-spacing:1px;margin-bottom:8px}
.fee-amount{font-size:48px;font-weight:900;color:#fff;line-height:1}
.plus{font-size:28px;color:rgba(255,255,255,.3);font-weight:300}
.arrow-down{font-size:28px;color:var(--orange);font-weight:300}
.revenue-box{display:flex;flex-direction:column;align-items:center;padding:20px 48px;border-radius:16;background:rgba(247,148,29,.15);border:2px solid rgba(247,148,29,.6);text-align:center}
.revenue-label{font-size:12px;color:var(--orange);font-weight:700;text-transform:uppercase;letter-spacing:1px;margin-bottom:6px}
.revenue-amount{font-size:56px;font-weight:900;color:#fff;line-height:1}
.business-tagline{font-size:15px;color:rgba(255,255,255,.4);font-style:italic}

/* ── Ecosystem ── */
.eco-body{position:relative;min-height:0}
.eco-center{position:absolute;top:50%;left:50%;transform:translate(-50%,-50%);z-index:4}
.eco-ring{width:100px;height:100px;border-radius:50%;background:linear-gradient(135deg,var(--green),var(--orange));display:flex;align-items:center;justify-content:center;box-shadow:0 0 40px rgba(15,92,77,.4)}
.eco-core{width:80px;height:80px;border-radius:50%;background:var(--dark);display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:900;color:#fff;text-align:center;line-height:1.2}
.eco-node{position:absolute;transform:translateX(-50%);display:flex;flex-direction:column;align-items:center;gap:6px;z-index:3}
.eco-icon{width:52px;height:52px;border-radius:14px;background:color-mix(in srgb,var(--c) 20%,transparent);border:1px solid color-mix(in srgb,var(--c) 40%,transparent);display:flex;align-items:center;justify-content:center;font-size:22px}
.eco-label{font-size:12px;font-weight:800;color:#fff;white-space:nowrap}
.eco-caption{position:absolute;bottom:0;left:0;right:0;text-align:center;font-size:13px;color:rgba(255,255,255,.4);font-style:italic}

/* ── Traction ── */
.traction-body{display:grid;grid-template-columns:1fr 1fr;gap:16px;align-content:center}
.traction-card{display:flex;gap:14px;align-items:center;padding:22px 24px;border-radius:14;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08)}
.traction-icon{width:44px;height:44px;border-radius:12px;background:rgba(15,92,77,.2);display:flex;align-items:center;justify-content:center;font-size:20px;flex-shrink:0}
.traction-metric{font-size:16px;font-weight:800;color:#fff}
.traction-label{font-size:12px;color:rgba(255,255,255,.4);margin-top:4px;font-weight:500}

/* ── Team ── */
.team-body{flex-direction:row;align-items:center;justify-content:center;gap:20px}
.team-card{flex:1;display:flex;flex-direction:column;align-items:center;text-align:center;padding:32px 20px;border-radius:16;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08)}
.team-avatar{width:60px;height:60px;border-radius:50%;background:rgba(15,92,77,.22);border:1px solid rgba(15,92,77,.45);display:flex;align-items:center;justify-content:center;font-size:26px;margin-bottom:16px}
.team-name{font-size:16px;font-weight:800;color:#fff;line-height:1.25}
.team-role{font-size:13px;color:var(--orange);font-weight:700;margin-top:6px}
.team-exp{font-size:11px;color:rgba(255,255,255,.4);margin-top:8px;line-height:1.5;font-weight:500}

/* ── Roadmap ── */
.roadmap-body{flex-direction:row;align-items:center;gap:8px}
.rm-step-wrap{display:flex;align-items:center;flex:1}
.rm-step{flex:1;display:flex;flex-direction:column;align-items:center;gap:8px;padding:28px 12px;border-radius:14;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08);text-align:center}
.rm-phase{font-size:10px;font-weight:800;color:rgba(255,255,255,.3);text-transform:uppercase;letter-spacing:1px}
.rm-dot{width:14px;height:14px;border-radius:50%}
.rm-badge{font-size:9px;font-weight:900;padding:2px 8px;border-radius:4px}
.rm-badge.live{color:#22c55e;background:rgba(22,163,74,.15)}
.rm-badge.next{color:var(--orange);background:rgba(247,148,29,.2)}
.rm-label{font-size:13px;font-weight:800;line-height:1.3}
.rm-arrow{font-size:20px;color:rgba(255,255,255,.15);flex-shrink:0}

/* ── Nav dots ── */
.nav-dots{position:fixed;bottom:12px;left:50%;transform:translateX(-50%);display:flex;gap:6px;z-index:100;transition:opacity .3s}
.nav-dots.hidden{opacity:0;pointer-events:none}
.nav-dot{width:8px;height:8px;border-radius:50%;background:rgba(255,255,255,.2);cursor:pointer;transition:all .2s;border:none;padding:0}
.nav-dot.active{background:var(--orange);width:24px;border-radius:4px}

/* ── Progress bar ── */
.progress{position:fixed;top:44px;left:0;height:2px;background:var(--orange);z-index:99;transition:width .3s}

/* ── Notes (hidden, for print only) ── */
.notes-page{display:none}

/* ── Print ── */
@media print{
  html,body{height:auto;overflow:visible;background:transparent}
  .toolbar,.nav-dots,.progress{display:none!important}
  .slide{position:relative;inset:auto;display:flex!important;page-break-after:always;break-after:page}
  .slide[data-active="true"]{}
  .slide:last-child{page-break-after:avoid}
  @page{size:A4 landscape;margin:0}
}
</style>
</head>
<body>

<div class="toolbar" id="toolbar">
  <div class="toolbar-brand"><div class="toolbar-logo">🚀</div>Byahe365</div>
  <span class="toolbar-tag">Investor Story Deck · Offline</span>
  <div class="toolbar-spacer"></div>
  <button class="toolbar-btn" onclick="toggleFullscreen()">⛶ Fullscreen</button>
  <button class="toolbar-btn" onclick="window.print()">🖨 Print / PDF</button>
  <button class="toolbar-btn" onclick="toggleNotes()">📝 Notes</button>
</div>

<div class="progress" id="progress" style="width:10%"></div>

<div class="deck" id="deck">
${slidesHTML}
</div>

<div class="nav-dots" id="navDots">
${STORY_SLIDES.map((_, i) => `<button class="nav-dot${i === 0 ? " active" : ""}" onclick="goTo(${i})"></button>`).join("\n")}
</div>

<div id="notesPanel" style="display:none">
${notesHTML}
</div>

<script>
(function(){
  var current=0;
  var total=${STORY_SLIDES.length};
  var slides=document.querySelectorAll('.slide');
  var dots=document.querySelectorAll('.nav-dot');
  var progress=document.getElementById('progress');
  var toolbar=document.getElementById('toolbar');
  var navDots=document.getElementById('navDots');
  var notesPanel=document.getElementById('notesPanel');
  var hideTimer;

  function show(i){
    if(i<0)i=0;if(i>=total)i=total-1;
    slides.forEach(function(s,idx){s.removeAttribute('data-active')});
    slides[i].setAttribute('data-active','true');
    dots.forEach(function(d,idx){d.classList.toggle('active',idx===i)});
    progress.style.width=((i+1)/total*100)+'%';
    current=i;
  }

  window.goNext=function(){show(current+1)};
  window.goPrev=function(){show(current-1)};
  window.goTo=function(i){show(i)};

  window.toggleFullscreen=function(){
    if(!document.fullscreenElement){document.documentElement.requestFullscreen()}
    else{document.exitFullscreen()}
  };

  window.toggleNotes=function(){
    if(notesPanel.style.display==='none'){
      notesPanel.style.display='block';
      notesPanel.style.cssText='position:fixed;bottom:0;left:0;right:0;max-height:240px;overflow-y:auto;background:#1e293b;border-top:1px solid rgba(255,255,255,.1);padding:16px 36px;z-index:101';
      var active=notesPanel.querySelector('[data-index="'+current+'"]');
      if(active){active.style.display='block';active.style.cssText='padding:12px 0;border-bottom:1px solid rgba(255,255,255,.06)'}
      notesPanel.querySelectorAll('.notes-page').forEach(function(n){
        if(n.getAttribute('data-index')!=String(current)){n.style.display='none'}
      });
    }else{notesPanel.style.display='none'}
  };

  function showUI(){
    toolbar.classList.remove('hidden');
    navDots.classList.remove('hidden');
    clearTimeout(hideTimer);
    hideTimer=setTimeout(function(){
      if(document.fullscreenElement){toolbar.classList.add('hidden');navDots.classList.add('hidden')}
    },2500);
  }

  document.addEventListener('keydown',function(e){
    var tag=e.target.tagName;
    if(tag==='INPUT'||tag==='TEXTAREA')return;
    if(e.key==='ArrowRight'||e.key==='PageDown'||e.key===' '){e.preventDefault();window.goNext()}
    else if(e.key==='ArrowLeft'||e.key==='PageUp'){e.preventDefault();window.goPrev()}
    else if(e.key==='f'||e.key==='F'){window.toggleFullscreen()}
    else if(e.key==='Home'){e.preventDefault();show(0)}
    else if(e.key==='End'){e.preventDefault();show(total-1)}
    else if(e.key==='n'||e.key==='N'){window.toggleNotes()}
    showUI();
  });

  document.addEventListener('mousemove',showUI);
  document.addEventListener('click',function(e){
    if(e.target.closest('.toolbar')||e.target.closest('.nav-dots')||e.target.closest('#notesPanel'))return;
    var w=window.innerWidth;
    if(e.clientX>w*0.65){window.goNext()}
    else if(e.clientX<w*0.35){window.goPrev()}
    showUI();
  });

  document.addEventListener('fullscreenchange',showUI);
  showUI();
})();
</script>
</body>
</html>`;

  const blob = new Blob([html], { type: "text/html" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = "Byahe365-Investor-Story-Deck.html";
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
