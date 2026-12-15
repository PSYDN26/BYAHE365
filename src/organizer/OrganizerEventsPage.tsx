import { useState, useEffect } from "react";
import { useNavigate } from "../lib/router";
import * as ticketsApi from "../lib/ticketsApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const STATUS_META: Record<string, { label: string; color: string; bg: string }> = {
  published: { label: "Published", color: "#16a34a", bg: "#dcfce7" },
  draft: { label: "Draft", color: "#64748b", bg: "#f1f5f9" },
  cancelled: { label: "Cancelled", color: "#dc2626", bg: "#fee2e2" },
};

export default function OrganizerEventsPage() {
  const navigate = useNavigate();
  const [events, setEvents] = useState<ticketsApi.TicketEvent[]>([]);
  const [loading, setLoading] = useState(true);
  const [filter, setFilter] = useState<"all" | "draft" | "published" | "cancelled">("all");
  const [toggling, setToggling] = useState<string | null>(null);

  const apiMissing = !import.meta.env.VITE_TICKETS_API;

  useEffect(() => {
    if (apiMissing) { setLoading(false); return; }
    ticketsApi.getOrganizerEvents()
      .then(({ events: evts }) => setEvents(evts))
      .catch(() => {})
      .finally(() => setLoading(false));
  }, []);

  async function toggleStatus(event: ticketsApi.TicketEvent) {
    if (apiMissing || toggling) return;
    const action = event.status === "published" ? "unpublish" : "publish";
    setToggling(event.id);
    try {
      const { event: updated } = await ticketsApi.setEventStatus(event.id, action);
      setEvents((prev) => prev.map((e) => (e.id === event.id ? { ...e, status: updated.status } : e)));
    } catch {
      // silent
    } finally {
      setToggling(null);
    }
  }

  const filtered = filter === "all" ? events : events.filter((e) => e.status === filter);

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ background: "#fff", borderBottom: "1px solid #e2e8f0", padding: "20px 16px 16px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 16 }}>
          <div>
            <h1 style={{ fontSize: 20, fontWeight: 900, color: "#0f172a", margin: 0 }}>My Events</h1>
            <p style={{ fontSize: 12, color: "#64748b", margin: "3px 0 0" }}>{events.length} total</p>
          </div>
          <button
            onClick={() => navigate("/organizer/events/new")}
            style={{
              display: "flex", alignItems: "center", gap: 6,
              padding: "10px 16px", borderRadius: 12, border: "none",
              background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`,
              color: "#fff", fontSize: 12, fontWeight: 800, cursor: "pointer", fontFamily: "inherit",
              boxShadow: `0 4px 12px ${GREEN}40`,
            }}
          >
            <i className="fa-solid fa-plus" style={{ fontSize: 11 }} />
            New Event
          </button>
        </div>

        <div style={{ display: "flex", gap: 6, overflowX: "auto", paddingBottom: 2 }}>
          {(["all", "published", "draft", "cancelled"] as const).map((f) => (
            <button
              key={f}
              onClick={() => setFilter(f)}
              style={{
                padding: "6px 14px", borderRadius: 999, border: "none", cursor: "pointer",
                fontFamily: "inherit", fontWeight: 700, fontSize: 11, whiteSpace: "nowrap",
                background: filter === f ? GREEN : "#f1f5f9",
                color: filter === f ? "#fff" : "#64748b",
                flexShrink: 0,
              }}
            >
              {f.charAt(0).toUpperCase() + f.slice(1)}
            </button>
          ))}
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {apiMissing && (
          <div style={{ background: "#fefce8", border: "1.5px solid #fde68a", borderRadius: 16, padding: 16, marginBottom: 16 }}>
            <div style={{ fontSize: 13, fontWeight: 700, color: "#92400e" }}>
              <i className="fa-solid fa-triangle-exclamation" style={{ marginRight: 6 }} />
              Tickets API not connected — set VITE_TICKETS_API in .env
            </div>
          </div>
        )}

        {loading ? (
          <SkeletonCards />
        ) : filtered.length === 0 ? (
          <EmptyState
            icon={filter === "all" ? "fa-calendar-xmark" : "fa-filter-circle-xmark"}
            title={filter === "all" ? "No events yet" : `No ${filter} events`}
            sub={filter === "all" ? "Create your first event to start selling tickets" : "Try a different filter"}
            action={filter === "all" ? { label: "Create Event", onClick: () => navigate("/organizer/events/new") } : undefined}
          />
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
            {filtered.map((ev) => (
              <EventCard
                key={ev.id}
                event={ev}
                toggling={toggling === ev.id}
                onEdit={() => navigate(`/organizer/events/${ev.id}/edit`)}
                onTickets={() => navigate(`/organizer/events/${ev.id}/tickets`)}
                onBookings={() => navigate(`/organizer/events/${ev.id}/bookings`)}
                onToggle={() => toggleStatus(ev)}
              />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

function EventCard({ event, toggling, onEdit, onTickets, onBookings, onToggle }: {
  event: ticketsApi.TicketEvent;
  toggling: boolean;
  onEdit: () => void;
  onTickets: () => void;
  onBookings: () => void;
  onToggle: () => void;
}) {
  const meta = STATUS_META[event.status] ?? STATUS_META.draft;
  return (
    <div style={{ background: "#fff", borderRadius: 18, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", overflow: "hidden" }}>
      <div style={{
        height: 80, background: event.cover_url ? `url(${event.cover_url}) center/cover no-repeat` : `linear-gradient(135deg, ${GREEN}20 0%, ${ORANGE}20 100%)`,
        display: "flex", alignItems: "center", justifyContent: "center", position: "relative",
      }}>
        {!event.cover_url && <i className="fa-solid fa-calendar-check" style={{ fontSize: 28, color: GREEN, opacity: 0.4 }} />}
        <span style={{ position: "absolute", top: 10, right: 10, fontSize: 10, fontWeight: 700, padding: "3px 9px", borderRadius: 6, background: meta.bg, color: meta.color }}>
          {meta.label}
        </span>
      </div>

      <div style={{ padding: "14px 16px" }}>
        <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 3 }}>{event.title}</div>
        <div style={{ fontSize: 12, color: "#64748b" }}>
          <i className="fa-solid fa-location-dot" style={{ marginRight: 4, color: GREEN, fontSize: 10 }} />
          {event.municipality} &nbsp;·&nbsp;
          <i className="fa-regular fa-calendar" style={{ marginRight: 4, color: GREEN, fontSize: 10 }} />
          {new Date(event.date).toLocaleDateString("en-PH", { month: "short", day: "numeric", year: "numeric" })}
        </div>
        {ticketsApi.eventSoldCount(event) > 0 && (
          <div style={{ fontSize: 11, color: ORANGE, fontWeight: 700, marginTop: 4 }}>
            <i className="fa-solid fa-ticket" style={{ marginRight: 4, fontSize: 10 }} />
            {ticketsApi.eventSoldCount(event)} tickets sold
          </div>
        )}

        <div style={{ display: "flex", gap: 6, marginTop: 12, flexWrap: "wrap" }}>
          <ActionBtn label="Edit" icon="fa-pen" onClick={onEdit} />
          <ActionBtn label="Tickets" icon="fa-tags" onClick={onTickets} />
          <ActionBtn label="Bookings" icon="fa-list" onClick={onBookings} />
          <button
            onClick={onToggle}
            disabled={toggling}
            style={{
              marginLeft: "auto", padding: "7px 12px", borderRadius: 8, border: "none",
              background: event.status === "published" ? "#fee2e2" : `${GREEN}14`,
              color: event.status === "published" ? "#dc2626" : GREEN,
              fontSize: 11, fontWeight: 700, cursor: toggling ? "wait" : "pointer", fontFamily: "inherit",
              opacity: toggling ? 0.6 : 1,
            }}
          >
            <i className={`fa-solid ${event.status === "published" ? "fa-eye-slash" : "fa-eye"}`} style={{ marginRight: 4, fontSize: 10 }} />
            {event.status === "published" ? "Unpublish" : "Publish"}
          </button>
        </div>
      </div>
    </div>
  );
}

function ActionBtn({ label, icon, onClick }: { label: string; icon: string; onClick: () => void }) {
  return (
    <button
      onClick={onClick}
      style={{
        display: "flex", alignItems: "center", gap: 5,
        padding: "7px 12px", borderRadius: 8, border: "1.5px solid #e2e8f0",
        background: "#fff", color: "#475569", fontSize: 11, fontWeight: 700,
        cursor: "pointer", fontFamily: "inherit",
      }}
    >
      <i className={`fa-solid ${icon}`} style={{ fontSize: 10 }} />
      {label}
    </button>
  );
}

function EmptyState({ icon, title, sub, action }: { icon: string; title: string; sub: string; action?: { label: string; onClick: () => void } }) {
  return (
    <div style={{ textAlign: "center", padding: "48px 16px" }}>
      <div style={{ width: 64, height: 64, borderRadius: 18, background: `${GREEN}10`, display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 14px" }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 26, color: `${GREEN}70` }} />
      </div>
      <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>{title}</div>
      <div style={{ fontSize: 13, color: "#64748b" }}>{sub}</div>
      {action && (
        <button onClick={action.onClick} style={{ marginTop: 16, padding: "10px 24px", borderRadius: 12, border: "none", background: GREEN, color: "#fff", fontSize: 13, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>
          {action.label}
        </button>
      )}
    </div>
  );
}

function SkeletonCards() {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
      {[1, 2, 3].map((i) => (
        <div key={i} style={{ background: "#fff", borderRadius: 18, overflow: "hidden" }}>
          <div style={{ height: 80, background: "#f1f5f9" }} />
          <div style={{ padding: "14px 16px" }}>
            <div style={{ height: 14, background: "#f1f5f9", borderRadius: 6, marginBottom: 8, width: "60%" }} />
            <div style={{ height: 11, background: "#f8fafc", borderRadius: 6, width: "40%" }} />
          </div>
        </div>
      ))}
    </div>
  );
}
