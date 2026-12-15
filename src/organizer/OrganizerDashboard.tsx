import { useState, useEffect } from "react";
import { useNavigate } from "../lib/router";
import { useAuth } from "../lib/AuthContext";
import * as ticketsApi from "../lib/ticketsApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const STATUS_META: Record<string, { label: string; color: string; bg: string }> = {
  published: { label: "Published", color: "#16a34a", bg: "#dcfce7" },
  draft: { label: "Draft", color: "#64748b", bg: "#f1f5f9" },
  cancelled: { label: "Cancelled", color: "#dc2626", bg: "#fee2e2" },
};

export default function OrganizerDashboard() {
  const { user } = useAuth();
  const navigate = useNavigate();
  const [events, setEvents] = useState<ticketsApi.TicketEvent[]>([]);
  const [totalRevenue, setTotalRevenue] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const apiMissing = !import.meta.env.VITE_TICKETS_API;

  useEffect(() => {
    if (apiMissing) { setLoading(false); return; }
    ticketsApi.getOrganizerEvents()
      .then(({ events: evts, total_revenue }) => {
        setEvents(evts);
        setTotalRevenue(total_revenue ?? evts.reduce((s, e) => s + ticketsApi.eventRevenue(e), 0));
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  const totalSold = events.reduce((s, e) => s + ticketsApi.eventSoldCount(e), 0);

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, padding: "32px 20px 44px" }}>
        <p style={{ color: "rgba(255,255,255,0.65)", fontSize: 12, fontWeight: 600, margin: "0 0 4px", textTransform: "uppercase", letterSpacing: 0.6 }}>
          Organizer Dashboard
        </p>
        <h1 style={{ color: "#fff", fontSize: 22, fontWeight: 900, margin: 0 }}>
          Hello, {user?.display_name?.split(" ")[0]}
        </h1>
        <p style={{ color: "rgba(255,255,255,0.6)", fontSize: 13, margin: "4px 0 0" }}>
          Manage your events and tickets
        </p>
      </div>

      <div style={{ padding: "0 16px", marginTop: -28, position: "relative", zIndex: 10 }}>
        {apiMissing && (
          <div style={{ background: "#fefce8", border: "1.5px solid #fde68a", borderRadius: 16, padding: 16, marginBottom: 16, display: "flex", gap: 12, alignItems: "flex-start" }}>
            <i className="fa-solid fa-triangle-exclamation" style={{ color: "#d97706", fontSize: 18, flexShrink: 0, marginTop: 1 }} />
            <div>
              <div style={{ fontSize: 13, fontWeight: 800, color: "#92400e" }}>Tickets API not connected</div>
              <div style={{ fontSize: 12, color: "#b45309", marginTop: 2, lineHeight: 1.5 }}>
                Set <code style={{ background: "#fef3c7", padding: "0 4px", borderRadius: 4 }}>VITE_TICKETS_API</code> in .env
              </div>
            </div>
          </div>
        )}
        {error && (
          <div style={{ background: "#fee2e2", border: "1.5px solid #fca5a5", borderRadius: 16, padding: 14, marginBottom: 16, fontSize: 13, color: "#dc2626", fontWeight: 700 }}>
            <i className="fa-solid fa-circle-exclamation" style={{ marginRight: 6 }} />
            {error}
          </div>
        )}

        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr 1fr", gap: 10, marginBottom: 16 }}>
          <StatCard icon="fa-calendar-check" label="Events" value={loading ? "—" : String(events.length)} color={GREEN} />
          <StatCard icon="fa-ticket" label="Sold" value={loading ? "—" : String(totalSold)} color={ORANGE} />
          <StatCard icon="fa-peso-sign" label="Revenue" value={loading ? "—" : formatPeso(totalRevenue)} color="#2563eb" />
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10, marginBottom: 20 }}>
          <ActionCard icon="fa-plus" label="Create Event" sub="New event or activity" onClick={() => navigate("/organizer/events/new")} primary />
          <ActionCard icon="fa-qrcode" label="Scan Ticket" sub="Validate at the door" onClick={() => navigate("/organizer/scanner")} />
        </div>

        <div style={{ background: "#fff", borderRadius: 20, padding: 20, boxShadow: "0 4px 24px rgba(0,0,0,0.07)" }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 16 }}>
            <h2 style={{ fontSize: 14, fontWeight: 800, color: "#0f172a", margin: 0 }}>Recent Events</h2>
            <button
              onClick={() => navigate("/organizer/events")}
              style={{ fontSize: 12, fontWeight: 700, color: GREEN, background: "none", border: "none", cursor: "pointer", fontFamily: "inherit" }}
            >
              See all
            </button>
          </div>

          {loading ? (
            <SkeletonList />
          ) : events.length === 0 ? (
            <EmptyState
              icon="fa-calendar-xmark"
              title="No events yet"
              sub="Create your first event to get started"
              action={{ label: "Create Event", onClick: () => navigate("/organizer/events/new") }}
            />
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
              {events.slice(0, 5).map((ev) => (
                <EventRow key={ev.id} event={ev} onEdit={() => navigate(`/organizer/events/${ev.id}/edit`)} />
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

function StatCard({ icon, label, value, color }: { icon: string; label: string; value: string; color: string }) {
  return (
    <div style={{ background: "#fff", borderRadius: 16, padding: "14px 12px", boxShadow: "0 4px 16px rgba(0,0,0,0.07)", textAlign: "center" }}>
      <div style={{ width: 36, height: 36, borderRadius: 10, background: `${color}14`, display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 8px" }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 15, color }} />
      </div>
      <div style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", lineHeight: 1 }}>{value}</div>
      <div style={{ fontSize: 10, fontWeight: 600, color: "#94a3b8", marginTop: 3, textTransform: "uppercase", letterSpacing: 0.4 }}>{label}</div>
    </div>
  );
}

function ActionCard({ icon, label, sub, onClick, primary }: { icon: string; label: string; sub: string; onClick: () => void; primary?: boolean }) {
  return (
    <button
      onClick={onClick}
      style={{
        display: "flex", flexDirection: "column", alignItems: "flex-start", gap: 6,
        padding: "16px 14px", borderRadius: 16, border: "none", cursor: "pointer",
        background: primary ? `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)` : "#fff",
        boxShadow: primary ? `0 6px 20px ${GREEN}40` : "0 4px 16px rgba(0,0,0,0.07)",
        fontFamily: "inherit", textAlign: "left",
      }}
    >
      <div style={{ width: 36, height: 36, borderRadius: 10, background: primary ? "rgba(255,255,255,0.2)" : `${GREEN}12`, display: "flex", alignItems: "center", justifyContent: "center" }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 16, color: primary ? "#fff" : GREEN }} />
      </div>
      <div>
        <div style={{ fontSize: 13, fontWeight: 800, color: primary ? "#fff" : "#0f172a" }}>{label}</div>
        <div style={{ fontSize: 11, color: primary ? "rgba(255,255,255,0.7)" : "#94a3b8", marginTop: 1 }}>{sub}</div>
      </div>
    </button>
  );
}

function EventRow({ event, onEdit }: { event: ticketsApi.TicketEvent; onEdit: () => void }) {
  const meta = STATUS_META[event.status] ?? STATUS_META.draft;
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 12, padding: "10px 0", borderBottom: "1px solid #f1f5f9" }}>
      <div style={{ width: 44, height: 44, borderRadius: 10, background: `${GREEN}12`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0, overflow: "hidden" }}>
        {event.cover_url
          ? <img src={event.cover_url} alt="" style={{ width: "100%", height: "100%", objectFit: "cover" }} />
          : <i className="fa-solid fa-calendar-check" style={{ fontSize: 18, color: GREEN }} />}
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>{event.title}</div>
        <div style={{ fontSize: 11, color: "#64748b", marginTop: 2 }}>
          {new Date(event.date).toLocaleDateString("en-PH", { month: "short", day: "numeric" })} · {event.municipality}
        </div>
      </div>
      <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-end", gap: 4, flexShrink: 0 }}>
        <span style={{ fontSize: 10, fontWeight: 700, padding: "2px 8px", borderRadius: 6, background: meta.bg, color: meta.color }}>{meta.label}</span>
        <button onClick={onEdit} style={{ fontSize: 11, fontWeight: 700, color: GREEN, background: "none", border: "none", cursor: "pointer", fontFamily: "inherit" }}>Edit</button>
      </div>
    </div>
  );
}

function EmptyState({ icon, title, sub, action }: { icon: string; title: string; sub: string; action?: { label: string; onClick: () => void } }) {
  return (
    <div style={{ textAlign: "center", padding: "32px 16px" }}>
      <div style={{ width: 56, height: 56, borderRadius: 16, background: `${GREEN}10`, display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 12px" }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 24, color: `${GREEN}80` }} />
      </div>
      <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a", marginBottom: 4 }}>{title}</div>
      <div style={{ fontSize: 12, color: "#64748b" }}>{sub}</div>
      {action && (
        <button onClick={action.onClick} style={{ marginTop: 14, padding: "9px 20px", borderRadius: 10, border: "none", background: GREEN, color: "#fff", fontSize: 12, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>
          {action.label}
        </button>
      )}
    </div>
  );
}

function SkeletonList() {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
      {[1, 2, 3].map((i) => (
        <div key={i} style={{ display: "flex", gap: 12, alignItems: "center", padding: "10px 0", borderBottom: "1px solid #f1f5f9" }}>
          <div style={{ width: 44, height: 44, borderRadius: 10, background: "#f1f5f9" }} />
          <div style={{ flex: 1 }}>
            <div style={{ height: 12, background: "#f1f5f9", borderRadius: 6, marginBottom: 6, width: "70%" }} />
            <div style={{ height: 10, background: "#f8fafc", borderRadius: 6, width: "40%" }} />
          </div>
        </div>
      ))}
    </div>
  );
}

function formatPeso(amount: number) {
  if (amount >= 1000) return `₱${(amount / 1000).toFixed(1)}k`;
  return `₱${amount}`;
}
