import { TrendingUp, MapPin, DollarSign, Users, BarChart3 } from "lucide-react";
import { TourismSlide, V3_THEME } from "../../../lib/presentationDataV3";
import GradientBackground from "../GradientBackground";

export default function AnalyticsSlide({ slide, fullscreen }: { slide: TourismSlide; fullscreen: boolean }) {
  const pad = fullscreen ? "48px 64px" : "28px 36px";
  const small = !fullscreen;

  // Bar chart data (monthly visitors)
  const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug"];
  const values = [42, 38, 55, 61, 73, 85, 92, 88];
  const maxVal = 100;

  return (
    <GradientBackground
      style={{ padding: pad }}
      variant="emerald"
      orbs={[{ bottom: "-60px", right: "15%", size: 280, color: "rgba(234,179,8,0.06)", blur: 60 }]}
    >
      {/* Chapter label */}
      <div className="v3-anim-fade-up" style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: fullscreen ? 18 : 14 }}>
        <div style={{
          width: 36, height: 36, borderRadius: 10,
          background: "rgba(234,179,8,0.15)", border: "1px solid rgba(234,179,8,0.30)",
          display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
        }}>
          <BarChart3 size={18} color={V3_THEME.goldLight} />
        </div>
        <div style={{ fontSize: fullscreen ? 11 : 9, fontWeight: 700, color: V3_THEME.gold, textTransform: "uppercase", letterSpacing: 2 }}>
          {slide.chapterLabel} · Slide {slide.chapter} of 10
        </div>
      </div>

      <h1 className="v3-anim-fade-up" style={{
        fontFamily: V3_THEME.headingFont, fontWeight: 700,
        fontSize: fullscreen ? 36 : 24, margin: 0, marginBottom: 4, animationDelay: "0.1s",
      }}>
        {slide.title}
      </h1>
      <p className="v3-anim-fade-up" style={{
        fontSize: fullscreen ? 16 : 12, color: V3_THEME.textSecondary, margin: 0, marginBottom: 20, animationDelay: "0.2s",
      }}>
        {slide.subtitle}
      </p>

      {/* Dashboard mockup */}
      <div className="v3-anim-scale-in" style={{
        flex: 1, display: "flex", gap: small ? 12 : 20, borderRadius: 16, overflow: "hidden",
        background: "rgba(0,0,0,0.30)", border: "1px solid rgba(255,255,255,0.08)",
        animationDelay: "0.3s",
      }}>
        {/* Sidebar */}
        <div style={{
          width: small ? 44 : 60, flexShrink: 0,
          background: "rgba(0,0,0,0.35)", borderRight: "1px solid rgba(255,255,255,0.06)",
          display: "flex", flexDirection: "column", alignItems: "center", gap: small ? 12 : 18,
          padding: "20px 0",
        }}>
          {[BarChart3, MapPin, DollarSign, Users, TrendingUp].map((Icon, i) => (
            <div key={i} style={{
              width: small ? 28 : 36, height: small ? 28 : 36, borderRadius: 8,
              background: i === 0 ? "rgba(234,179,8,0.15)" : "transparent",
              border: i === 0 ? "1px solid rgba(234,179,8,0.25)" : "none",
              display: "flex", alignItems: "center", justifyContent: "center",
            }}>
              <Icon size={small ? 14 : 18} color={i === 0 ? V3_THEME.goldLight : "rgba(255,255,255,0.35)"} strokeWidth={1.8} />
            </div>
          ))}
        </div>

        {/* Main content area */}
        <div style={{ flex: 1, display: "flex", flexDirection: "column", gap: small ? 12 : 16, padding: small ? 16 : 24 }}>
          {/* Top row: 3 stat cards */}
          <div style={{ display: "flex", gap: small ? 10 : 16 }}>
            {[
              { icon: Users, label: "Visitors", value: "12,847", change: "+18%" },
              { icon: DollarSign, label: "Revenue", value: "₱2.3M", change: "+24%" },
              { icon: TrendingUp, label: "Avg Spend", value: "₱487", change: "+9%" },
            ].map((stat, i) => (
              <div key={i} style={{
                flex: 1, padding: small ? "12px 14px" : "18px 20px", borderRadius: 12,
                background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)",
              }}>
                <div style={{ display: "flex", alignItems: "center", gap: 8, marginBottom: 8 }}>
                  <stat.icon size={small ? 14 : 18} color={V3_THEME.goldLight} strokeWidth={1.8} />
                  <span style={{ fontSize: small ? 9 : 11, color: "rgba(255,255,255,0.5)", fontWeight: 600, textTransform: "uppercase", letterSpacing: 1 }}>
                    {stat.label}
                  </span>
                </div>
                <div style={{ fontSize: small ? 18 : 26, fontWeight: 700, fontFamily: V3_THEME.headingFont, color: V3_THEME.textPrimary }}>
                  {stat.value}
                </div>
                <div style={{ fontSize: small ? 9 : 11, color: V3_THEME.emeraldLight, fontWeight: 600 }}>
                  {stat.change} vs last month
                </div>
              </div>
            ))}
          </div>

          {/* Bottom row: bar chart + heatmap */}
          <div style={{ flex: 1, display: "flex", gap: small ? 10 : 16 }}>
            {/* Bar chart */}
            <div style={{
              flex: 1, padding: small ? "14px 16px" : "20px 24px", borderRadius: 12,
              background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)",
              display: "flex", flexDirection: "column",
            }}>
              <div style={{ fontSize: small ? 10 : 12, fontWeight: 700, color: V3_THEME.textSecondary, marginBottom: small ? 12 : 20 }}>
                Monthly Visitors
              </div>
              <div style={{ flex: 1, display: "flex", alignItems: "flex-end", justifyContent: "space-between", gap: small ? 4 : 8 }}>
                {months.map((m, i) => (
                  <div key={i} style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 6, flex: 1 }}>
                    <div style={{
                      width: "100%", borderRadius: "4px 4px 0 0",
                      height: `${(values[i] / maxVal) * 100}%`,
                      background: i >= 5
                        ? `linear-gradient(to top, ${V3_THEME.gold}, ${V3_THEME.goldLight})`
                        : `linear-gradient(to top, ${V3_THEME.emerald}, ${V3_THEME.emeraldLight})`,
                      opacity: 0.85,
                      minHeight: 4,
                    }} />
                    <span style={{ fontSize: small ? 7 : 9, color: "rgba(255,255,255,0.35)", fontWeight: 600 }}>{m}</span>
                  </div>
                ))}
              </div>
            </div>

            {/* Heatmap */}
            <div style={{
              flex: small ? "0 0 120px" : "0 0 200px",
              padding: small ? "14px 14px" : "20px 20px", borderRadius: 12,
              background: "rgba(255,255,255,0.04)", border: "1px solid rgba(255,255,255,0.08)",
              display: "flex", flexDirection: "column",
            }}>
              <div style={{ fontSize: small ? 10 : 12, fontWeight: 700, color: V3_THEME.textSecondary, marginBottom: small ? 10 : 14 }}>
                Visitor Heatmap
              </div>
              <div style={{
                flex: 1, borderRadius: 8, position: "relative", overflow: "hidden",
                background: `linear-gradient(135deg, rgba(15,92,77,0.3), rgba(30,58,95,0.3))`,
              }}>
                {/* Heatmap blobs */}
                {[
                  { top: "15%", left: "20%", size: 50, opacity: 0.7 },
                  { top: "40%", left: "50%", size: 70, opacity: 0.85 },
                  { top: "60%", left: "25%", size: 40, opacity: 0.5 },
                  { top: "30%", left: "70%", size: 45, opacity: 0.6 },
                  { top: "70%", left: "65%", size: 55, opacity: 0.75 },
                ].map((blob, i) => (
                  <div key={i} style={{
                    position: "absolute", top: blob.top, left: blob.left,
                    width: blob.size, height: blob.size, borderRadius: "50%",
                    background: `radial-gradient(circle, ${V3_THEME.gold} 0%, transparent 70%)`,
                    opacity: blob.opacity, filter: "blur(8px)",
                  }} />
                ))}
                {/* City label */}
                <div style={{
                  position: "absolute", bottom: 6, left: 6,
                  fontSize: small ? 7 : 9, fontWeight: 600, color: "rgba(255,255,255,0.5)",
                }}>
                  Calapan City
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </GradientBackground>
  );
}
