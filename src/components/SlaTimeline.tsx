import { SlaLog, SlaPhase } from "../lib/riderApi";

const ORANGE = "#F7941D";
const GREEN = "#0F5C4D";

interface PhaseConfig {
  key: keyof SlaLog["phases"];
  label: string;
  icon: string;
}

const PHASES: PhaseConfig[] = [
  { key: "merchant_acceptance", label: "Merchant Acceptance", icon: "fa-store" },
  { key: "preparation", label: "Preparation", icon: "fa-fire-burner" },
  { key: "rider_assignment", label: "Rider Assignment", icon: "fa-person-biking" },
  { key: "delivery", label: "Delivery", icon: "fa-truck-fast" },
];

function phaseStatus(phase: SlaPhase | undefined, now: Date): "pending" | "active" | "done" | "breached" | "at_risk" {
  if (!phase?.started_at) return "pending";
  if (phase.breached) return "breached";
  if (phase.completed_at) return "done";
  if (phase.deadline_at) {
    const deadline = new Date(phase.deadline_at);
    const minsLeft = (deadline.getTime() - now.getTime()) / 60000;
    if (minsLeft < 0) return "breached";
    if (minsLeft < 3) return "at_risk";
  }
  return "active";
}

function formatTime(iso: string | null | undefined) {
  if (!iso) return null;
  return new Date(iso).toLocaleTimeString("en-PH", { hour: "2-digit", minute: "2-digit" });
}

function minutesDiff(start: string, end: string): number {
  return Math.round((new Date(end).getTime() - new Date(start).getTime()) / 60000);
}

export default function SlaTimeline({ slaLog, compact = false }: { slaLog: SlaLog | null; compact?: boolean }) {
  const now = new Date();

  if (!slaLog || !slaLog.phases) {
    return (
      <div style={{ padding: "16px", color: "#94a3b8", fontSize: 13, textAlign: "center" }}>
        No SLA data available
      </div>
    );
  }

  const statusColor: Record<string, string> = {
    pending: "#cbd5e1",
    active: GREEN,
    done: "#16a34a",
    at_risk: ORANGE,
    breached: "#dc2626",
  };

  const statusLabel: Record<string, string> = {
    pending: "Pending",
    active: "In Progress",
    done: "Completed",
    at_risk: "At Risk",
    breached: "BREACHED",
  };

  if (compact) {
    return (
      <div style={{ display: "flex", gap: 4, alignItems: "center" }}>
        {PHASES.map(({ key, label }) => {
          const phase = slaLog.phases[key];
          const status = phaseStatus(phase, now);
          const color = statusColor[status];
          return (
            <div key={key} title={label} style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 3 }}>
              <div style={{ width: 8, height: 8, borderRadius: "50%", background: color }} />
              {key !== "delivery" && (
                <div style={{ width: 20, height: 1, background: "#e2e8f0" }} />
              )}
            </div>
          );
        })}
      </div>
    );
  }

  return (
    <div style={{ fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {PHASES.map(({ key, label, icon }, idx) => {
        const phase = slaLog.phases[key];
        const status = phaseStatus(phase, now);
        const color = statusColor[status];
        const isLast = idx === PHASES.length - 1;

        let timeLabel = "";
        if (phase?.completed_at && phase?.started_at) {
          const mins = minutesDiff(phase.started_at, phase.completed_at);
          timeLabel = `${mins}m`;
        } else if (phase?.deadline_at && !phase?.completed_at && phase?.started_at) {
          const deadline = new Date(phase.deadline_at);
          const minsLeft = Math.round((deadline.getTime() - now.getTime()) / 60000);
          if (minsLeft < 0) {
            timeLabel = `${Math.abs(minsLeft)}m overdue`;
          } else {
            timeLabel = `${minsLeft}m left`;
          }
        } else if (phase?.sla_minutes) {
          timeLabel = `SLA: ${phase.sla_minutes}m`;
        }

        return (
          <div key={key} style={{ display: "flex", gap: 14, position: "relative" }}>
            {/* Line + dot */}
            <div style={{ display: "flex", flexDirection: "column", alignItems: "center", flexShrink: 0 }}>
              <div
                style={{
                  width: 34,
                  height: 34,
                  borderRadius: "50%",
                  background: status === "pending" ? "#f1f5f9" : `${color}18`,
                  border: `2px solid ${color}`,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  flexShrink: 0,
                  transition: "all 0.2s",
                }}
              >
                <i className={`fa-solid ${icon}`} style={{ fontSize: 13, color }} />
              </div>
              {!isLast && (
                <div
                  style={{
                    width: 2,
                    flex: 1,
                    minHeight: 24,
                    background: status === "done" ? "#16a34a40" : "#e2e8f0",
                    margin: "4px 0",
                  }}
                />
              )}
            </div>

            {/* Content */}
            <div style={{ flex: 1, paddingBottom: isLast ? 0 : 16, paddingTop: 6 }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                <div style={{ fontSize: 13, fontWeight: 700, color: status === "pending" ? "#94a3b8" : "#0f172a" }}>
                  {label}
                </div>
                <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                  {timeLabel && (
                    <span style={{ fontSize: 11, fontWeight: 600, color }}>
                      {timeLabel}
                    </span>
                  )}
                  <span
                    style={{
                      fontSize: 10,
                      fontWeight: 700,
                      color,
                      background: `${color}15`,
                      padding: "2px 7px",
                      borderRadius: 20,
                      textTransform: "uppercase",
                      letterSpacing: 0.3,
                    }}
                  >
                    {statusLabel[status]}
                  </span>
                </div>
              </div>

              {phase?.started_at && (
                <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 3 }}>
                  {formatTime(phase.started_at)}
                  {phase.deadline_at && ` → ${formatTime(phase.deadline_at)}`}
                  {phase.completed_at && ` · Done ${formatTime(phase.completed_at)}`}
                </div>
              )}
            </div>
          </div>
        );
      })}

      {slaLog.cycle_completed_at && slaLog.total_cycle_minutes != null && (
        <div
          style={{
            marginTop: 12,
            padding: "10px 14px",
            background: "#f0fdf4",
            border: "1px solid #bbf7d0",
            borderRadius: 10,
            fontSize: 12,
            fontWeight: 600,
            color: "#16a34a",
            display: "flex",
            justifyContent: "space-between",
          }}
        >
          <span>Total cycle time</span>
          <span>{slaLog.total_cycle_minutes}m {slaLog.total_eta_minutes ? `(est. ${slaLog.total_eta_minutes}m)` : ""}</span>
        </div>
      )}
    </div>
  );
}
