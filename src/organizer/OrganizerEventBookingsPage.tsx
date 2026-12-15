import { useState, useEffect } from "react";
import { useNavigate, useRouter } from "../lib/router";
import * as ticketsApi from "../lib/ticketsApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

export default function OrganizerEventBookingsPage() {
  const { path } = useRouter();
  const navigate = useNavigate();
  const eventId = path.split("/")[3];

  const [event, setEvent] = useState<ticketsApi.TicketEvent | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    if (!eventId) return;
    ticketsApi.getOrganizerEvents()
      .then(({ events }) => {
        const ev = events.find((e) => e.id === eventId);
        setEvent(ev ?? null);
      })
      .catch(() => {})
      .finally(() => setLoading(false));
  }, [eventId]);

  if (loading) {
    return (
      <div style={{ minHeight: "100vh", background: "#f8fafc", display: "flex", alignItems: "center", justifyContent: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 28, color: GREEN }} />
      </div>
    );
  }

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #e2e8f0", padding: "16px 16px" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
          <button
            onClick={() => navigate("/organizer/bookings")}
            style={{ width: 36, height: 36, borderRadius: 10, border: "1.5px solid #e2e8f0", background: "#fff", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
          >
            <i className="fa-solid fa-arrow-left" style={{ fontSize: 14, color: "#475569" }} />
          </button>
          <div style={{ flex: 1, minWidth: 0 }}>
            <h1 style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", margin: 0 }}>Event Bookings</h1>
            {event && <p style={{ fontSize: 12, color: "#64748b", margin: 0, whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>{event.title}</p>}
          </div>
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {event ? (
          <>
            {/* Event summary card */}
            <div style={{ background: "#fff", borderRadius: 18, padding: 20, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", marginBottom: 16 }}>
              {event.cover_url && (
                <div style={{ height: 100, borderRadius: 12, overflow: "hidden", marginBottom: 14 }}>
                  <img src={event.cover_url} alt="" style={{ width: "100%", height: "100%", objectFit: "cover" }} />
                </div>
              )}
              <div style={{ fontSize: 16, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>{event.title}</div>
              <div style={{ fontSize: 12, color: "#64748b", marginBottom: 12 }}>
                <i className="fa-solid fa-location-dot" style={{ marginRight: 4, color: GREEN, fontSize: 10 }} />
                {event.municipality}
                {event.venue && ` · ${event.venue}`}
                &nbsp;·&nbsp;
                <i className="fa-regular fa-calendar" style={{ marginRight: 4, color: GREEN, fontSize: 10 }} />
                {new Date(event.date).toLocaleDateString("en-PH", { month: "long", day: "numeric", year: "numeric" })}
              </div>

              <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
                <StatBox icon="fa-ticket" label="Tickets Sold" value={String(ticketsApi.eventSoldCount(event))} color={ORANGE} />
                <StatBox icon="fa-peso-sign" label="Revenue" value={formatPeso(ticketsApi.eventRevenue(event))} color={GREEN} />
              </div>
            </div>

            {/* Ticket tier breakdown */}
            {event.ticket_types && event.ticket_types.length > 0 && (
              <div style={{ background: "#fff", borderRadius: 18, padding: 20, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", marginBottom: 16 }}>
                <h3 style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", margin: "0 0 14px", textTransform: "uppercase", letterSpacing: 0.4 }}>Ticket Tiers</h3>
                <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
                  {event.ticket_types.map((tt) => (
                    <TierRow key={tt.id} tier={tt} />
                  ))}
                </div>
              </div>
            )}

            {/* Scanner CTA */}
            <div style={{ background: `${GREEN}08`, borderRadius: 18, border: `1.5px dashed ${GREEN}30`, padding: 20, textAlign: "center" }}>
              <i className="fa-solid fa-qrcode" style={{ fontSize: 32, color: GREEN, marginBottom: 10, display: "block" }} />
              <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a", marginBottom: 4 }}>Validate tickets at the door</div>
              <div style={{ fontSize: 12, color: "#64748b", marginBottom: 14 }}>Use the QR scanner to check in attendees and mark tickets as used.</div>
              <button
                onClick={() => navigate("/organizer/scanner")}
                style={{ padding: "11px 24px", borderRadius: 12, border: "none", background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: "#fff", fontSize: 13, fontWeight: 800, cursor: "pointer", fontFamily: "inherit", boxShadow: `0 4px 12px ${GREEN}40` }}
              >
                <i className="fa-solid fa-camera" style={{ marginRight: 6 }} />
                Open Scanner
              </button>
            </div>
          </>
        ) : (
          <div style={{ textAlign: "center", padding: "56px 16px" }}>
            <i className="fa-solid fa-calendar-xmark" style={{ fontSize: 36, color: "#cbd5e1", marginBottom: 12, display: "block" }} />
            <div style={{ fontSize: 14, fontWeight: 700, color: "#94a3b8" }}>Event not found</div>
          </div>
        )}
      </div>
    </div>
  );
}

function StatBox({ icon, label, value, color }: { icon: string; label: string; value: string; color: string }) {
  return (
    <div style={{ background: "#f8fafc", borderRadius: 12, padding: "12px 14px", display: "flex", alignItems: "center", gap: 10 }}>
      <div style={{ width: 36, height: 36, borderRadius: 10, background: `${color}14`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 14, color }} />
      </div>
      <div>
        <div style={{ fontSize: 17, fontWeight: 900, color: "#0f172a" }}>{value}</div>
        <div style={{ fontSize: 10, color: "#94a3b8", fontWeight: 600 }}>{label}</div>
      </div>
    </div>
  );
}

function TierRow({ tier }: { tier: ticketsApi.TicketType }) {
  const pct = tier.capacity > 0 ? Math.round((tier.sold_count / tier.capacity) * 100) : 0;
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 12, padding: "8px 0", borderBottom: "1px solid #f1f5f9" }}>
      <div style={{ flex: 1 }}>
        <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{tier.name}</div>
        <div style={{ fontSize: 11, color: "#64748b" }}>₱{tier.price} · {tier.sold_count}/{tier.capacity} sold ({pct}%)</div>
      </div>
      <div style={{ fontSize: 13, fontWeight: 800, color: ORANGE }}>{tier.sold_count}</div>
    </div>
  );
}

function formatPeso(amount: number) {
  if (amount >= 1000) return `₱${(amount / 1000).toFixed(1)}k`;
  return `₱${amount}`;
}
