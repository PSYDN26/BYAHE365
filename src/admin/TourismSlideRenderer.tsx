import { MapPinned, GitCompareArrows, Smartphone, QrCode, Ticket, Network, HeartHandshake, BarChart3, Repeat, Sunset, type LucideIcon } from "lucide-react";
import { TourismSlide, V3_THEME } from "../lib/presentationDataV3";
import GradientBackground from "./tourism/GradientBackground";
import GlassCard from "./tourism/GlassCard";
import OpportunitySlide from "./tourism/slides/OpportunitySlide";
import ChallengeSlide from "./tourism/slides/ChallengeSlide";
import ExploreSlide from "./tourism/slides/ExploreSlide";
import TicketingSlide from "./tourism/slides/TicketingSlide";
import ExplorerPassSlide from "./tourism/slides/ExplorerPassSlide";
import EcosystemSlide from "./tourism/slides/EcosystemSlide";
import CommunitySlide from "./tourism/slides/CommunitySlide";
import AnalyticsSlide from "./tourism/slides/AnalyticsSlide";
import EconomicImpactSlide from "./tourism/slides/EconomicImpactSlide";
import ClosingSlide from "./tourism/slides/ClosingSlide";

const ICONS: Record<string, LucideIcon> = {
  MapPinned,
  GitCompareArrows,
  Smartphone,
  QrCode,
  Ticket,
  Network,
  HeartHandshake,
  BarChart3,
  Repeat,
  Sunset,
};

export default function TourismSlideRenderer({
  slide,
  fullscreen = false,
}: {
  slide: TourismSlide;
  fullscreen?: boolean;
}) {
  // Route to dedicated slide renderers for slides 1-3
  if (slide.kind === "opportunity") return <OpportunitySlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "challenge") return <ChallengeSlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "explore") return <ExploreSlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "ticketing") return <TicketingSlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "explorer_pass") return <ExplorerPassSlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "ecosystem") return <EcosystemSlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "community") return <CommunitySlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "analytics") return <AnalyticsSlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "economic_impact") return <EconomicImpactSlide slide={slide} fullscreen={fullscreen} />;
  if (slide.kind === "closing") return <ClosingSlide slide={slide} fullscreen={fullscreen} />;

  // Fallback placeholder (should not be reached — all 10 slides have dedicated renderers)
  return <PlaceholderSlide slide={slide} fullscreen={fullscreen} />;
}

function PlaceholderSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const Icon = ICONS[slide.icon] ?? MapPinned;
  const pad = fullscreen ? "48px 64px" : "32px 40px";

  return (
    <GradientBackground style={{ padding: pad }}>
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 28 : 20 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <Icon size={18} color={V3_THEME.goldLight} />
        </div>
        <div>
          <div style={{ fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold, textTransform: "uppercase", letterSpacing: 2 }}>
            {slide.chapterLabel}
          </div>
          <div style={{ fontSize: fullscreen ? 11 : 9, color: V3_THEME.textMuted, marginTop: 1 }}>
            Slide {slide.chapter} of 10
          </div>
        </div>
      </div>

      <h1 className="v3-anim-fade-up" style={{
        fontFamily: V3_THEME.headingFont, fontWeight: 700,
        fontSize: fullscreen ? 44 : 30, lineHeight: 1.15,
        margin: 0, marginBottom: 12, animationDelay: "0.1s", maxWidth: 800,
      }}>
        {slide.title}
      </h1>

      {slide.subtitle && (
        <p className="v3-anim-fade-up" style={{
          fontSize: fullscreen ? 20 : 15, fontWeight: 500,
          color: V3_THEME.textSecondary, margin: 0, marginBottom: 28,
          maxWidth: 700, lineHeight: 1.4, animationDelay: "0.2s",
        }}>
          {slide.subtitle}
        </p>
      )}

      {slide.keywords && slide.keywords.length > 0 && (
        <div className="v3-anim-fade-up" style={{ display: "flex", gap: 12, flexWrap: "wrap", marginBottom: 32, animationDelay: "0.3s" }}>
          {slide.keywords.map((kw, i) => (
            <div key={i} style={{
              padding: "10px 20px", borderRadius: 12,
              background: V3_THEME.surface, border: `1px solid ${V3_THEME.surfaceBorder}`,
              backdropFilter: "blur(12px)", WebkitBackdropFilter: "blur(12px)",
              fontSize: fullscreen ? 15 : 13, fontWeight: 600, color: V3_THEME.textPrimary,
            }}>
              {kw}
            </div>
          ))}
        </div>
      )}

      <div className="v3-anim-fade-up" style={{ flex: 1, animationDelay: "0.4s" }}>
        <GlassCard padding={fullscreen ? "40px 48px" : "28px 32px"} style={{ minHeight: fullscreen ? 200 : 140 }}>
          <div style={{
            fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold,
            textTransform: "uppercase", letterSpacing: 2, marginBottom: 14,
          }}>
            Visual Concept
          </div>
          <p style={{
            fontSize: fullscreen ? 17 : 14, lineHeight: 1.6,
            color: V3_THEME.textSecondary, margin: 0, maxWidth: 750,
          }}>
            {slide.visual}
          </p>
        </GlassCard>
      </div>
    </GradientBackground>
  );
}
