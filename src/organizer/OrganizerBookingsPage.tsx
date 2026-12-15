import { useState, useEffect } from "react";
import { useNavigate } from "../lib/router";
import * as ticketsApi from "../lib/ticketsApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

export default function OrganizerBookingsPage() {
  const navigate = useNavigate();
  const [events, setEvents] = useState<ticketsApi.TicketEvent[]>([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState("");

  const apiMissing = !import.meta.env.VITE_TICKETS_API;

  useEffect(() => {
    if (apiMissing) { setLoading(false); return; }
    ticketsApi.getOrganizerEvents()
      .then(({ events: evts }) => setEvents(evts))
      .catch(() => {})
      .finally(() => setLoading(false));
  }, []);

  const filtered = events.filter((e) =>
    !search || e.title.toLowerCase().includes(search.toLowerCase()) || e.municipality.toLowerCase().includes(search.toLowerCase())
  );

  const totalSold = events.reduce((s, e) => s + ticketsApi.eventSoldCount(e), 0);
  const totalRevenue = events.reduce((s, e) => s + ticketsApi.eventRevenue(e), 0);

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ background: "#fff", borderBottom: "1px solid #e2e8f0", padding: "20px 16px 16px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 12 }}>
          <div>
            <h1 style={{ fontSize: 20, fontWeight: 900, color: "#0f172a", margin: 0 }}>Bookings</h1>
            <p style={{ fontSize: 12, color: "#64748b", margin: "3px 0 0" }}>Sales across all events</p>
          </div>
          <button
            onClick={() => navigate("/organizer/scanner")}
            style={{
              display: "flex", alignItems: "center", gap: 6,
              padding: "10px 14px", borderRadius: 12, border: "none",
              background: `${GREEN}14`, color: GREEN, fontSize: 12, fontWeight: 800,
              cursor: "pointer", fontFamily: "inherit",
            }}
          >
            <i className="fa-solid fa-qrcode" style={{ fontSize: 11 }} />
            Scan
          </button>
        </div>

        <div style={{ position: "relative" }}>
          <i className="fa-solid fa-magnifying-glass" style={{ position: "absolute", left: 12, top: "50%", transform: "translateY(-50%)", fontSize: 13, color: "#94a3b8" }} />
          <input
            type="text"
            placeholder="Search events…"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            style={{ width: "100%", padding: "10px 12px 10px 36px", borderRadius: 12, border: "1.5px solid #e2e8f0", fontSize: 13, fontFamily: "inherit", outline: "none", boxSizing: "border-box" }}
          />
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {apiMissing && (
          <div style={{ background: "#fefce8", border: "1.5px solid #fde68a", borderRadius: 16, padding: 14, marginBottom: 16 }}>
            <div style={{ fontSize: 13, fontWeight: 700, color: "#92400e" }}>
              <i className="fa-solid fa-triangle-exclamation" style={{ marginRight: 6 }} />
              Tickets API not connected
            </div>
          </div>
        )}

        {!loading && !apiMissing && (
          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10, marginBottom: 16 }}>
            <SummaryCard icon="fa-ticket" label="Total Sold" value={String(totalSold)} color={ORANGE} />
            <SummaryCard icon="fa-peso-sign" label="Revenue" value={formatPeso(totalRevenue)} color={GREEN} />
          </div>
        )}

        {loading ? (
          <SkeletonRows />
        ) : filtered.length === 0 ? (
          <div style={{ textAlign: "center", padding: "48px 16px" }}>
            <i className="fa-solid fa-inbox" style={{ fontSize: 32, color: "#cbd5e1", display: "block", marginBottom: 12 }} />
            <div style={{ fontSize: 14, fontWeight: 700, color: "#94a3b8" }}>No events found</div>
          </div>
        ) : (
          <div style={{ background: "#fff", borderRadius: 18, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", overflow: "hidden" }}>
            {filtered.map((ev, i) => (
              <EventBookingRow
                key={ev.id}
                event={ev}
                last={i === filtered.length - 1}
                onView={() => navigate(`/organizer/events/${ev.id}/bookings`)}
              />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

function SummaryCard({ icon, label, value, color }: { icon: string; label: string; value: string; color: string }) {
  return (
    <div style={{ background: "#fff", borderRadius: 16, padding: "16px 14px", boxShadow: "0 4px 16px rgba(0,0,0,0.07)", display: "flex", alignItems: "center", gap: 12 }}>
      <div style={{ width: 40, height: 40, borderRadius: 12, background: `${color}14`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 16, color }} />
      </div>
      <div>
        <div style={{ fontSize: 19, fontWeight: 900, color: "#0f172a", lineHeight: 1 }}>{value}</div>
        <div style={{ fontSize: 11, color: "#94a3b8", fontWeight: 600, marginTop: 2 }}>{label}</div>
      </div>
    </div>
  );
}

function EventBookingRow({ event, last, onView }: { event: ticketsApi.TicketEvent; last: boolean; onView: () => void }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 12, padding: "13px 16px", borderBottom: last ? "none" : "1px solid #f1f5f9" }}>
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
        <div style={{ fontSize: 11, color: ORANGE, fontWeight: 700, marginTop: 2 }}>
          <i className="fa-solid fa-ticket" style={{ marginRight: 3, fontSize: 10 }} />
          {ticketsApi.eventSoldCount(event)} sold
        </div>
      </div>
      <button onClick={onView} style={{ padding: "7px 12px", borderRadius: 8, border: `1.5px solid ${GREEN}30`, background: `${GREEN}08`, color: GREEN, fontSize: 11, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", flexShrink: 0 }}>
        View
      </button>
    </div>
  );
}

function SkeletonRows() {
  return (
    <div style={{ background: "#fff", borderRadius: 18, overflow: "hidden" }}>
      {[1, 2, 3, 4].map((i) => (
        <div key={i} style={{ display: "flex", gap: 12, padding: "13px 16px", borderBottom: "1px solid #f1f5f9" }}>
          <div style={{ width: 44, height: 44, borderRadius: 10, background: "#f1f5f9", flexShrink: 0 }} />
          <div style={{ flex: 1 }}>
            <div style={{ height: 12, background: "#f1f5f9", borderRadius: 6, marginBottom: 6, width: "55%" }} />
            <div style={{ height: 10, background: "#f8fafc", borderRadius: 6, width: "35%" }} />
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
