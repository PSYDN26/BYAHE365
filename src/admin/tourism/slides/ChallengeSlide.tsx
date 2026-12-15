import { Ticket as TicketIcon, Clock, ClipboardCheck, TrendingDown, QrCode, Zap, Smile } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";
import GlassCard from "../GlassCard";

export default function ChallengeSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";
  const iconSize = fullscreen ? 28 : 22;
  const titleFont = fullscreen ? 18 : 14;

  return (
    <GradientBackground style={{ padding: pad }}>
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 24 : 18 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <ClipboardCheck size={18} color={V3_THEME.goldLight} />
        </div>
        <div style={{ fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold, textTransform: "uppercase", letterSpacing: 2 }}>
          {slide.chapterLabel} · Slide {slide.chapter} of 10
        </div>
      </div>

      <h1 className="v3-anim-fade-up" style={{
        fontFamily: V3_THEME.headingFont, fontWeight: 700,
        fontSize: fullscreen ? 40 : 28, margin: 0, marginBottom: 8, animationDelay: "0.1s",
      }}>
        {slide.title}
      </h1>
      <p className="v3-anim-fade-up" style={{
        fontSize: fullscreen ? 18 : 13, color: V3_THEME.textSecondary, margin: 0, marginBottom: 28, animationDelay: "0.2s",
      }}>
        {slide.subtitle}
      </p>

      {/* Split comparison */}
      <div style={{ display: "flex", flex: 1, gap: 0, alignItems: "stretch", position: "relative" }}>
        {/* Left: Current state */}
        <div className="v3-anim-fade-up" style={{
          flex: 1, display: "flex", flexDirection: "column", gap: 12,
          padding: fullscreen ? "28px 32px" : "20px 24px",
          borderRadius: "16px 0 0 16px",
          background: "rgba(255,255,255,0.03)",
          border: "1px solid rgba(255,255,255,0.06)",
          borderRight: "none",
          animationDelay: "0.3s",
        }}>
          <div style={{
            fontSize: fullscreen ? 12 : 10, fontWeight: 700,
            color: V3_THEME.textMuted, textTransform: "uppercase", letterSpacing: 2, marginBottom: 8,
          }}>
            Today
          </div>
          {[
            { icon: TicketIcon, label: "Paper Tickets", desc: "Easily lost, easily faked" },
            { icon: Clock, label: "Long Queues", desc: "Visitors wait, frustration builds" },
            { icon: ClipboardCheck, label: "Manual Validation", desc: "Slow, error-prone, no data" },
            { icon: TrendingDown, label: "Lost Spending", desc: "Visitors leave, revenue walks away" },
          ].map((item, i) => (
            <div key={i} style={{ display: "flex", alignItems: "center", gap: 14 }}>
              <div style={{
                width: fullscreen ? 44 : 36, height: fullscreen ? 44 : 36, borderRadius: 10,
                background: "rgba(255,255,255,0.05)", border: "1px solid rgba(255,255,255,0.08)",
                display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
              }}>
                <item.icon size={iconSize} color="rgba(255,255,255,0.5)" strokeWidth={1.8} />
              </div>
              <div>
                <div style={{ fontSize: titleFont, fontWeight: 600, color: "rgba(255,255,255,0.7)" }}>{item.label}</div>
                <div style={{ fontSize: fullscreen ? 12 : 10, color: V3_THEME.textMuted }}>{item.desc}</div>
              </div>
            </div>
          ))}
        </div>

        {/* Gold divider */}
        <div style={{
          width: 2, background: `linear-gradient(to bottom, transparent, ${V3_THEME.gold}, transparent)`,
          flexShrink: 0, zIndex: 1,
        }} />

        {/* Right: With Byahe365 */}
        <div className="v3-anim-fade-up" style={{
          flex: 1, display: "flex", flexDirection: "column", gap: 12,
          padding: fullscreen ? "28px 32px" : "20px 24px",
          borderRadius: "0 16px 16px 0",
          background: "rgba(234,179,8,0.06)",
          border: "1px solid rgba(234,179,8,0.15)",
          borderLeft: "none",
          animationDelay: "0.4s",
        }}>
          <div style={{
            fontSize: fullscreen ? 12 : 10, fontWeight: 700,
            color: V3_THEME.gold, textTransform: "uppercase", letterSpacing: 2, marginBottom: 8,
          }}>
            With Byahe365
          </div>
          {[
            { icon: QrCode, label: "QR Tickets", desc: "Digital, secure, always in pocket" },
            { icon: Zap, label: "Instant Entry", desc: "Scan and go — seconds, not minutes" },
            { icon: Smile, label: "Happy Visitors", desc: "Frictionless experience, more spending" },
            { icon: TrendingDown, label: "Revenue Captured", desc: "Every transaction tracked and logged" },
          ].map((item, i) => (
            <div key={i} style={{ display: "flex", alignItems: "center", gap: 14 }}>
              <div style={{
                width: fullscreen ? 44 : 36, height: fullscreen ? 44 : 36, borderRadius: 10,
                background: "rgba(234,179,8,0.12)", border: "1px solid rgba(234,179,8,0.25)",
                display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
              }}>
                <item.icon size={iconSize} color={V3_THEME.goldLight} strokeWidth={1.8} />
              </div>
              <div>
                <div style={{ fontSize: titleFont, fontWeight: 600, color: V3_THEME.textPrimary }}>{item.label}</div>
                <div style={{ fontSize: fullscreen ? 12 : 10, color: "rgba(255,255,255,0.5)" }}>{item.desc}</div>
              </div>
            </div>
          ))}
        </div>
      </div>
    </GradientBackground>
  );
}
