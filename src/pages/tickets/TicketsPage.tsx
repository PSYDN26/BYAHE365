import { useState, useEffect } from "react";
import { useNavigate } from "../../lib/router";
import * as ticketsApi from "../../lib/ticketsApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const CATEGORIES = ["all", "music", "sports", "arts", "food", "tech", "community", "charity", "general", "other"];

export default function TicketsPage() {
  const navigate = useNavigate();
  const [events, setEvents] = useState<ticketsApi.TicketEvent[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [search, setSearch] = useState("");
  const [category, setCategory] = useState("all");
  const [page, setPage] = useState(1);

  const apiMissing = !import.meta.env.VITE_TICKETS_API;

  function fetchEvents(q: string, cat: string, pg: number) {
    setLoading(true);
    ticketsApi.getEvents({ q: q || undefined, category: cat !== "all" ? cat : undefined, page: pg })
      .then(({ events: evts, total: t }) => {
        setEvents(pg === 1 ? evts : (prev) => [...prev, ...evts]);
        setTotal(t);
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }

  useEffect(() => {
    if (apiMissing) { setLoading(false); return; }
    setPage(1);
    fetchEvents(search, category, 1);
  }, [search, category]);

  function loadMore() {
    const next = page + 1;
    setPage(next);
    fetchEvents(search, category, next);
  }

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, padding: "28px 16px 36px" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 12, marginBottom: 16 }}>
          <button onClick={() => navigate("/services")} style={{ background: "rgba(255,255,255,0.15)", border: "none", width: 36, height: 36, borderRadius: 10, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
            <i className="fa-solid fa-arrow-left" style={{ fontSize: 14, color: "#fff" }} />
          </button>
          <div>
            <h1 style={{ color: "#fff", fontSize: 22, fontWeight: 900, margin: 0 }}>Tickets</h1>
            <p style={{ color: "rgba(255,255,255,0.6)", fontSize: 12, margin: 0 }}>Events, concerts & shows</p>
          </div>
        </div>

        {/* Search */}
        <div style={{ position: "relative" }}>
          <i className="fa-solid fa-magnifying-glass" style={{ position: "absolute", left: 14, top: "50%", transform: "translateY(-50%)", fontSize: 14, color: "rgba(255,255,255,0.5)" }} />
          <input
            type="text"
            placeholder="Search events…"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            style={{ width: "100%", padding: "12px 14px 12px 40px", borderRadius: 14, border: "none", fontSize: 14, fontFamily: "inherit", background: "rgba(255,255,255,0.15)", color: "#fff", outline: "none", boxSizing: "border-box" }}
          />
        </div>
      </div>

      {/* Category pills */}
      <div style={{ padding: "14px 16px 0", display: "flex", gap: 6, overflowX: "auto", paddingBottom: 2 }}>
        {CATEGORIES.map((c) => (
          <button
            key={c}
            onClick={() => setCategory(c)}
            style={{
              padding: "6px 14px", borderRadius: 999, border: "none", cursor: "pointer",
              fontFamily: "inherit", fontWeight: 700, fontSize: 11, whiteSpace: "nowrap",
              background: category === c ? GREEN : "#f1f5f9",
              color: category === c ? "#fff" : "#64748b",
              flexShrink: 0, marginTop: 8,
            }}
          >
            {c.charAt(0).toUpperCase() + c.slice(1)}
          </button>
        ))}
      </div>

      <div style={{ padding: "16px" }}>
        {apiMissing && (
          <div style={{ background: "#fefce8", border: "1.5px solid #fde68a", borderRadius: 16, padding: 16, marginBottom: 16 }}>
            <div style={{ fontSize: 13, fontWeight: 700, color: "#92400e" }}>
              <i className="fa-solid fa-triangle-exclamation" style={{ marginRight: 6 }} />
              Tickets service is not yet connected.
            </div>
          </div>
        )}
        {error && (
          <div style={{ background: "#fee2e2", border: "1.5px solid #fca5a5", borderRadius: 16, padding: 14, marginBottom: 16, fontSize: 13, color: "#dc2626", fontWeight: 700 }}>
            {error}
          </div>
        )}

        {loading && events.length === 0 ? (
          <SkeletonCards />
        ) : events.length === 0 ? (
          <div style={{ textAlign: "center", padding: "56px 16px" }}>
            <i className="fa-solid fa-calendar-xmark" style={{ fontSize: 36, color: "#cbd5e1", marginBottom: 12, display: "block" }} />
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No events found</div>
            <div style={{ fontSize: 13, color: "#64748b" }}>Try a different search or category</div>
          </div>
        ) : (
          <>
            <div style={{ fontSize: 12, color: "#64748b", fontWeight: 600, marginBottom: 12 }}>{total} event{total !== 1 ? "s" : ""}</div>
            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, 1fr)", gap: 12 }}>
              {events.map((ev) => (
                <EventCard key={ev.id} event={ev} onClick={() => navigate(`/tickets/event/${ev.slug}`)} />
              ))}
            </div>
            {events.length < total && (
              <button
                onClick={loadMore}
                disabled={loading}
                style={{ width: "100%", marginTop: 16, padding: "12px", borderRadius: 14, border: `1.5px solid ${GREEN}30`, background: "#fff", color: GREEN, fontSize: 13, fontWeight: 700, cursor: loading ? "wait" : "pointer", fontFamily: "inherit" }}
              >
                {loading ? "Loading…" : "Load More"}
              </button>
            )}
          </>
        )}
      </div>
    </div>
  );
}

function EventCard({ event, onClick }: { event: ticketsApi.TicketEvent; onClick: () => void }) {
  return (
    <div onClick={onClick} style={{ background: "#fff", borderRadius: 16, boxShadow: "0 4px 16px rgba(0,0,0,0.08)", overflow: "hidden", cursor: "pointer", display: "flex", flexDirection: "column" }}>
      {/* Poster image — 2:3 aspect ratio shows the entire uploaded picture without cropping */}
      <div style={{ position: "relative", width: "100%", paddingTop: "150%", background: event.cover_url ? "#0f172a" : `linear-gradient(135deg, ${GREEN}20 0%, ${ORANGE}20 100%)` }}>
        {event.cover_url && (
          <img
            src={event.cover_url}
            alt={event.title}
            style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "contain" }}
          />
        )}
        {!event.cover_url && <i className="fa-solid fa-calendar-check" style={{ position: "absolute", top: "50%", left: "50%", transform: "translate(-50%,-50%)", fontSize: 32, color: GREEN, opacity: 0.3 }} />}
        <div style={{ position: "absolute", top: 8, left: 8 }}>
          <span style={{ background: "rgba(15,92,77,0.92)", color: "#fff", fontSize: 9, fontWeight: 700, padding: "3px 8px", borderRadius: 6, letterSpacing: 0.3 }}>
            {event.category.charAt(0).toUpperCase() + event.category.slice(1)}
          </span>
        </div>
      </div>
      <div style={{ padding: "10px 12px 12px" }}>
        <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 4, lineHeight: 1.25, display: "-webkit-box", WebkitLineClamp: 2, WebkitBoxOrient: "vertical", overflow: "hidden" }}>{event.title}</div>
        <div style={{ fontSize: 10.5, color: "#64748b", display: "flex", flexDirection: "column", gap: 3 }}>
          <span style={{ display: "flex", alignItems: "center" }}><i className="fa-regular fa-calendar" style={{ marginRight: 4, color: GREEN, fontSize: 9 }} />
            {new Date(event.date).toLocaleDateString("en-PH", { month: "short", day: "numeric", year: "numeric" })}
          </span>
          <span style={{ display: "flex", alignItems: "center" }}><i className="fa-solid fa-location-dot" style={{ marginRight: 4, color: GREEN, fontSize: 9 }} />
            {event.municipality}{event.venue ? ` · ${event.venue}` : ""}
          </span>
        </div>
      </div>
    </div>
  );
}

function SkeletonCards() {
  return (
    <div style={{ display: "grid", gridTemplateColumns: "repeat(2, 1fr)", gap: 12 }}>
      {[1, 2, 3, 4].map((i) => (
        <div key={i} style={{ background: "#fff", borderRadius: 16, overflow: "hidden" }}>
          <div style={{ position: "relative", width: "100%", paddingTop: "150%", background: "#f1f5f9" }} />
          <div style={{ padding: "10px 12px 12px" }}>
            <div style={{ height: 12, background: "#f1f5f9", borderRadius: 6, marginBottom: 6, width: "85%" }} />
            <div style={{ height: 10, background: "#f8fafc", borderRadius: 6, width: "60%" }} />
          </div>
        </div>
      ))}
    </div>
  );
}
