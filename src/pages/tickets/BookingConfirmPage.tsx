import { useEffect, useState } from "react";
import { useNavigate, useRouter } from "../../lib/router";
import * as ticketsApi from "../../lib/ticketsApi";

const GREEN = "#0F5C4D";

export default function BookingConfirmPage() {
  const { path } = useRouter();
  const navigate = useNavigate();
  const bookingId = path.split("/tickets/booking/")[1]?.split("/")[0] ?? "";

  const [booking, setBooking] = useState<ticketsApi.Booking | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const cached = sessionStorage.getItem("booking_confirm");
    if (cached) {
      try {
        setBooking(JSON.parse(cached));
        setLoading(false);
        return;
      } catch { /* fall through to API */ }
    }
    if (!bookingId) { setLoading(false); return; }
    ticketsApi.getTicketDetail(bookingId)
      .then(({ booking: b }) => setBooking(b))
      .catch(() => {})
      .finally(() => setLoading(false));
  }, [bookingId]);

  if (loading) {
    return (
      <div style={{ minHeight: "100vh", background: "#f8fafc", display: "flex", alignItems: "center", justifyContent: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 28, color: GREEN }} />
      </div>
    );
  }

  return (
    <div style={{ minHeight: "100vh", background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", padding: "32px 20px" }}>
      <div style={{ width: "100%", maxWidth: 360 }}>
        {/* Success badge */}
        <div style={{ textAlign: "center", marginBottom: 28 }}>
          <div style={{ width: 72, height: 72, borderRadius: "50%", background: "rgba(255,255,255,0.2)", display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 14px" }}>
            <i className="fa-solid fa-circle-check" style={{ fontSize: 36, color: "#fff" }} />
          </div>
          <h1 style={{ color: "#fff", fontSize: 24, fontWeight: 900, margin: "0 0 4px" }}>Booking Confirmed!</h1>
          <p style={{ color: "rgba(255,255,255,0.7)", fontSize: 14, margin: 0 }}>
            Your ticket is ready. Enjoy the event!
          </p>
        </div>

        {booking ? (
          <div style={{ background: "#fff", borderRadius: 24, padding: 24, boxShadow: "0 20px 60px rgba(0,0,0,0.2)" }}>
            {/* QR preview */}
            <div style={{ display: "flex", justifyContent: "center", marginBottom: 16 }}>
              <img
                src={`https://api.qrserver.com/v1/create-qr-code/?size=150x150&data=${encodeURIComponent(booking.qr_code)}`}
                alt="Ticket QR"
                style={{ width: 150, height: 150, borderRadius: 12 }}
              />
            </div>

            {booking.event && (
              <div style={{ textAlign: "center", marginBottom: 16 }}>
                <div style={{ fontSize: 16, fontWeight: 800, color: "#0f172a" }}>{booking.event.title}</div>
                <div style={{ fontSize: 12, color: "#64748b", marginTop: 4 }}>
                  {new Date(booking.event.date).toLocaleDateString("en-PH", { month: "long", day: "numeric", year: "numeric" })}
                </div>
              </div>
            )}

            <div style={{ display: "flex", justifyContent: "space-between", padding: "10px 0", borderTop: "1px solid #f1f5f9", borderBottom: "1px solid #f1f5f9", marginBottom: 16 }}>
              <span style={{ fontSize: 12, color: "#94a3b8", fontWeight: 600 }}>Qty</span>
              <span style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{booking.quantity}x {booking.ticket_type?.name}</span>
            </div>

            <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
              <button
                onClick={() => navigate(`/tickets/booking/${booking.id}/qr`)}
                style={{ width: "100%", padding: "13px", borderRadius: 14, border: "none", background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: "#fff", fontSize: 14, fontWeight: 800, cursor: "pointer", fontFamily: "inherit", boxShadow: `0 4px 16px ${GREEN}40` }}
              >
                <i className="fa-solid fa-qrcode" style={{ marginRight: 8 }} />
                View Full QR
              </button>
              <button
                onClick={() => navigate("/tickets/my")}
                style={{ width: "100%", padding: "12px", borderRadius: 14, border: `1.5px solid ${GREEN}30`, background: `${GREEN}08`, color: GREEN, fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}
              >
                My Tickets
              </button>
            </div>
          </div>
        ) : (
          <div style={{ background: "#fff", borderRadius: 24, padding: 24, textAlign: "center" }}>
            <div style={{ fontSize: 14, color: "#64748b" }}>Booking details not found.</div>
            <button onClick={() => navigate("/tickets/my")} style={{ marginTop: 14, padding: "10px 20px", borderRadius: 10, border: "none", background: GREEN, color: "#fff", fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>
              My Tickets
            </button>
          </div>
        )}
      </div>
    </div>
  );
}
