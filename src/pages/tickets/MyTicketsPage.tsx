import { useState, useEffect } from "react";
import { useNavigate } from "../../lib/router";
import * as ticketsApi from "../../lib/ticketsApi";

const GREEN = "#0F5C4D";

const STATUS_META: Record<string, { label: string; color: string; bg: string }> = {
  confirmed: { label: "Confirmed", color: "#2563eb", bg: "#dbeafe" },
  used: { label: "Used", color: "#16a34a", bg: "#dcfce7" },
  cancelled: { label: "Cancelled", color: "#dc2626", bg: "#fee2e2" },
};

export default function MyTicketsPage() {
  const navigate = useNavigate();
  const [bookings, setBookings] = useState<ticketsApi.Booking[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [tab, setTab] = useState<"upcoming" | "past">("upcoming");

  useEffect(() => {
    ticketsApi.getMyTickets()
      .then(({ bookings: b }) => setBookings(b))
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, []);

  const now = new Date();
  const upcoming = bookings.filter((b) => b.status === "confirmed" && b.event && new Date(b.event.date) >= now);
  const past = bookings.filter((b) => b.status === "used" || (b.event && new Date(b.event.date) < now));

  const displayed = tab === "upcoming" ? upcoming : past;

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, padding: "28px 16px 44px" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 12, marginBottom: 4 }}>
          <button onClick={() => navigate("/home")} style={{ background: "rgba(255,255,255,0.15)", border: "none", width: 36, height: 36, borderRadius: 10, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
            <i className="fa-solid fa-arrow-left" style={{ fontSize: 14, color: "#fff" }} />
          </button>
          <h1 style={{ color: "#fff", fontSize: 22, fontWeight: 900, margin: 0 }}>My Tickets</h1>
        </div>
        <p style={{ color: "rgba(255,255,255,0.6)", fontSize: 13, margin: "4px 0 0 48px" }}>{bookings.length} booking{bookings.length !== 1 ? "s" : ""}</p>
      </div>

      {/* Tabs */}
      <div style={{ margin: "-20px 16px 0", position: "relative", zIndex: 10, background: "#fff", borderRadius: 16, boxShadow: "0 4px 20px rgba(0,0,0,0.1)", padding: "4px", display: "flex", gap: 4 }}>
        {(["upcoming", "past"] as const).map((t) => (
          <button
            key={t}
            onClick={() => setTab(t)}
            style={{
              flex: 1, padding: "10px", borderRadius: 12, border: "none",
              background: tab === t ? GREEN : "transparent",
              color: tab === t ? "#fff" : "#64748b",
              fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit",
              transition: "all 0.15s",
            }}
          >
            {t.charAt(0).toUpperCase() + t.slice(1)}
          </button>
        ))}
      </div>

      <div style={{ padding: "24px 16px 0" }}>
        {error && (
          <div style={{ background: "#fee2e2", border: "1.5px solid #fca5a5", borderRadius: 16, padding: 14, marginBottom: 16, fontSize: 13, color: "#dc2626", fontWeight: 700 }}>
            {error}
          </div>
        )}

        {loading ? (
          <SkeletonCards />
        ) : displayed.length === 0 ? (
          <div style={{ textAlign: "center", padding: "56px 16px" }}>
            <i className={`fa-solid ${tab === "upcoming" ? "fa-ticket" : "fa-clock-rotate-left"}`} style={{ fontSize: 36, color: "#cbd5e1", marginBottom: 12, display: "block" }} />
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>
              {tab === "upcoming" ? "No upcoming tickets" : "No past tickets"}
            </div>
            {tab === "upcoming" && (
              <button onClick={() => navigate("/tickets")} style={{ marginTop: 8, padding: "10px 22px", borderRadius: 12, border: "none", background: GREEN, color: "#fff", fontSize: 13, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>
                Browse Events
              </button>
            )}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
            {displayed.map((b) => (
              <TicketCard key={b.id} booking={b} onViewQR={() => navigate(`/tickets/booking/${b.id}/qr`)} />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

function TicketCard({ booking, onViewQR }: { booking: ticketsApi.Booking; onViewQR: () => void }) {
  const meta = STATUS_META[booking.status] ?? STATUS_META.confirmed;

  return (
    <div style={{ background: "#fff", borderRadius: 20, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", overflow: "hidden" }}>
      {booking.event?.cover_url && (
        <div style={{ height: 80, background: `url(${booking.event.cover_url}) center/cover no-repeat` }} />
      )}
      <div style={{ padding: 16 }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", marginBottom: 8 }}>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>{booking.event?.title ?? "Event"}</div>
            <div style={{ fontSize: 12, color: "#64748b", marginTop: 3 }}>
              {booking.event?.date && new Date(booking.event.date).toLocaleDateString("en-PH", { month: "short", day: "numeric", year: "numeric" })}
              {booking.event?.venue && ` · ${booking.event.venue}`}
            </div>
          </div>
          <span style={{ fontSize: 10, fontWeight: 700, padding: "3px 9px", borderRadius: 6, background: meta.bg, color: meta.color, flexShrink: 0, marginLeft: 8 }}>{meta.label}</span>
        </div>

        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", padding: "10px 0", borderTop: "1px solid #f1f5f9" }}>
          <div style={{ fontSize: 12, color: "#64748b" }}>
            {booking.ticket_type?.name ?? "Ticket"} · {booking.quantity}x
          </div>
          <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>₱{Number(booking.total).toFixed(2)}</div>
        </div>

        {booking.status === "confirmed" && (
          <button
            onClick={onViewQR}
            style={{ width: "100%", marginTop: 10, padding: "11px", borderRadius: 12, border: "none", background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: "#fff", fontSize: 13, fontWeight: 800, cursor: "pointer", fontFamily: "inherit", boxShadow: `0 3px 10px ${GREEN}30` }}
          >
            <i className="fa-solid fa-qrcode" style={{ marginRight: 6 }} />
            Show QR Code
          </button>
        )}
      </div>
    </div>
  );
}

function SkeletonCards() {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
      {[1, 2, 3].map((i) => (
        <div key={i} style={{ background: "#fff", borderRadius: 20, overflow: "hidden" }}>
          <div style={{ height: 80, background: "#f1f5f9" }} />
          <div style={{ padding: 16 }}>
            <div style={{ height: 14, background: "#f1f5f9", borderRadius: 6, marginBottom: 8, width: "60%" }} />
            <div style={{ height: 11, background: "#f8fafc", borderRadius: 6, width: "40%" }} />
          </div>
        </div>
      ))}
    </div>
  );
}
