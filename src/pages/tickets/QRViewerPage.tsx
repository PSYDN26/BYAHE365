import { useState, useEffect } from "react";
import { useNavigate, useRouter } from "../../lib/router";
import * as ticketsApi from "../../lib/ticketsApi";

const GREEN = "#0F5C4D";

export default function QRViewerPage() {
  const { path } = useRouter();
  const navigate = useNavigate();
  const bookingId = path.split("/tickets/booking/")[1]?.split("/")[0] ?? "";

  const [booking, setBooking] = useState<ticketsApi.Booking | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    if (!bookingId) { setLoading(false); return; }
    ticketsApi.getTicketDetail(bookingId)
      .then(({ booking: b }) => setBooking(b))
      .catch(() => {})
      .finally(() => setLoading(false));
  }, [bookingId]);

  if (loading) {
    return (
      <div style={{ minHeight: "100vh", background: "#0f172a", display: "flex", alignItems: "center", justifyContent: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 28, color: "#fff" }} />
      </div>
    );
  }

  return (
    <div style={{ minHeight: "100vh", background: "#0f172a", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", flexDirection: "column", alignItems: "center", padding: "20px 20px 40px" }}>
      {/* Back button */}
      <div style={{ width: "100%", display: "flex", alignItems: "center", marginBottom: 28 }}>
        <button
          onClick={() => navigate("/tickets/my")}
          style={{ background: "rgba(255,255,255,0.08)", border: "none", width: 38, height: 38, borderRadius: 10, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
        >
          <i className="fa-solid fa-arrow-left" style={{ fontSize: 14, color: "#fff" }} />
        </button>
        <span style={{ color: "#fff", fontSize: 16, fontWeight: 800, marginLeft: 10 }}>Ticket QR</span>
      </div>

      {booking ? (
        <>
          {/* QR Card */}
          <div style={{ background: "#fff", borderRadius: 28, padding: "28px 24px 24px", width: "100%", maxWidth: 320, display: "flex", flexDirection: "column", alignItems: "center", boxShadow: "0 20px 60px rgba(0,0,0,0.5)" }}>
            {/* Logo */}
            <div style={{ display: "flex", alignItems: "center", gap: 6, marginBottom: 20 }}>
              <img src="/icons/ByaheOfficialLogo.svg" alt="Byahe365" style={{ width: 22, height: 22, objectFit: "contain" }} />
              <span style={{ fontWeight: 900, fontSize: 15, color: "#0f172a" }}>
                Byahe<span style={{ color: "#F7941D" }}>365</span>
              </span>
            </div>

            {/* QR code */}
            <div style={{ borderRadius: 16, overflow: "hidden", marginBottom: 16, border: "1px solid #f1f5f9", padding: 8 }}>
              <img
                src={`https://api.qrserver.com/v1/create-qr-code/?size=220x220&data=${encodeURIComponent(booking.qr_code)}`}
                alt="Ticket QR Code"
                style={{ width: 220, height: 220, display: "block" }}
              />
            </div>

            {booking.event && (
              <div style={{ textAlign: "center", marginBottom: 14 }}>
                <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 4 }}>{booking.event.title}</div>
                <div style={{ fontSize: 12, color: "#64748b" }}>
                  {new Date(booking.event.date).toLocaleDateString("en-PH", { month: "long", day: "numeric", year: "numeric" })}
                </div>
              </div>
            )}

            <div style={{ display: "flex", gap: 16, fontSize: 12, color: "#475569", marginBottom: 12 }}>
              <span><strong style={{ color: "#0f172a" }}>{booking.ticket_type?.name ?? "Ticket"}</strong></span>
              <span>·</span>
              <span><strong style={{ color: "#0f172a" }}>{booking.quantity}x</strong></span>
              <span>·</span>
              <span><strong style={{ color: GREEN }}>₱{Number(booking.total).toFixed(2)}</strong></span>
            </div>

            <div style={{ background: `${GREEN}10`, borderRadius: 10, padding: "6px 14px", fontSize: 11, fontWeight: 700, color: GREEN, display: "flex", alignItems: "center", gap: 6 }}>
              <i className="fa-solid fa-shield-halved" style={{ fontSize: 11 }} />
              Show this QR at the entrance
            </div>
          </div>

          <p style={{ color: "rgba(255,255,255,0.4)", fontSize: 12, textAlign: "center", marginTop: 20, lineHeight: 1.6, maxWidth: 280 }}>
            The organizer will scan this code to check you in. Do not share this QR with others.
          </p>
        </>
      ) : (
        <div style={{ textAlign: "center", color: "#fff", marginTop: 60 }}>
          <i className="fa-solid fa-ticket-slash" style={{ fontSize: 36, marginBottom: 12, display: "block", color: "rgba(255,255,255,0.3)" }} />
          <div style={{ fontSize: 15, fontWeight: 700 }}>Ticket not found</div>
          <button onClick={() => navigate("/tickets/my")} style={{ marginTop: 16, padding: "10px 20px", borderRadius: 10, border: "none", background: GREEN, color: "#fff", fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>
            My Tickets
          </button>
        </div>
      )}
    </div>
  );
}
