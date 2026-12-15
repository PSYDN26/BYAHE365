import { useState, useEffect } from "react";
import { useNavigate } from "../../lib/router";
import * as ticketsApi from "../../lib/ticketsApi";

const GREEN = "#0F5C4D";

interface CheckoutData {
  event: ticketsApi.TicketEvent;
  tier: ticketsApi.TicketType;
  quantity: number;
}

export default function CheckoutPage() {
  const navigate = useNavigate();
  const [data, setData] = useState<CheckoutData | null>(null);
  const [booking, setLoading] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    const raw = sessionStorage.getItem("checkout");
    if (!raw) { navigate("/tickets"); return; }
    try { setData(JSON.parse(raw)); } catch { navigate("/tickets"); }
  }, []);

  async function handleConfirm() {
    if (!data) return;
    setError("");
    setLoading(true);
    try {
      const { booking: b } = await ticketsApi.bookTicket({
        event_id: data.event.id,
        ticket_type_id: data.tier.id,
        quantity: data.quantity,
      });
      sessionStorage.removeItem("checkout");
      sessionStorage.setItem("booking_confirm", JSON.stringify(b));
      navigate(`/tickets/booking/${b.id}/confirm`);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Booking failed. Try again.");
    } finally {
      setLoading(false);
    }
  }

  if (!data) {
    return (
      <div style={{ minHeight: "100vh", background: "#f8fafc", display: "flex", alignItems: "center", justifyContent: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 28, color: GREEN }} />
      </div>
    );
  }

  const total = data.tier.price * data.quantity;

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 120px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #e2e8f0", padding: "16px", display: "flex", alignItems: "center", gap: 12 }}>
        <button
          onClick={() => navigate(-1 as unknown as string)}
          style={{ width: 36, height: 36, borderRadius: 10, border: "1.5px solid #e2e8f0", background: "#fff", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
        >
          <i className="fa-solid fa-arrow-left" style={{ fontSize: 14, color: "#475569" }} />
        </button>
        <h1 style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", margin: 0 }}>Order Summary</h1>
      </div>

      <div style={{ padding: "16px" }}>
        {error && (
          <div style={{ background: "#fee2e2", border: "1.5px solid #fca5a5", borderRadius: 14, padding: 14, marginBottom: 16, fontSize: 13, color: "#dc2626", fontWeight: 700 }}>
            <i className="fa-solid fa-circle-exclamation" style={{ marginRight: 6 }} />
            {error}
          </div>
        )}

        {/* Event summary */}
        <div style={{ background: "#fff", borderRadius: 18, padding: 18, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", marginBottom: 14 }}>
          {data.event.cover_url && (
            <div style={{ height: 80, borderRadius: 10, overflow: "hidden", marginBottom: 12 }}>
              <img src={data.event.cover_url} alt="" style={{ width: "100%", height: "100%", objectFit: "cover" }} />
            </div>
          )}
          <div style={{ fontSize: 16, fontWeight: 800, color: "#0f172a", marginBottom: 4 }}>{data.event.title}</div>
          <div style={{ fontSize: 12, color: "#64748b" }}>
            <i className="fa-regular fa-calendar" style={{ marginRight: 4, color: GREEN, fontSize: 10 }} />
            {new Date(data.event.date).toLocaleDateString("en-PH", { month: "long", day: "numeric", year: "numeric" })}
            {data.event.municipality && (
              <> &nbsp;·&nbsp; <i className="fa-solid fa-location-dot" style={{ marginRight: 4, color: GREEN, fontSize: 10 }} />{data.event.municipality}</>
            )}
          </div>
        </div>

        {/* Order line items */}
        <div style={{ background: "#fff", borderRadius: 18, padding: 18, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", marginBottom: 14 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 10, paddingBottom: 10, borderBottom: "1px solid #f1f5f9" }}>
            <div>
              <div style={{ fontSize: 14, fontWeight: 700, color: "#0f172a" }}>{data.tier.name}</div>
              {data.tier.description && <div style={{ fontSize: 11, color: "#64748b" }}>{data.tier.description}</div>}
            </div>
            <div style={{ fontSize: 13, color: "#64748b" }}>₱{data.tier.price} × {data.quantity}</div>
          </div>

          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>Total</div>
            <div style={{ fontSize: 22, fontWeight: 900, color: GREEN }}>₱{total.toFixed(2)}</div>
          </div>
        </div>

        {/* Payment note */}
        <div style={{ background: `${GREEN}08`, border: `1.5px solid ${GREEN}20`, borderRadius: 14, padding: 14, marginBottom: 14 }}>
          <div style={{ fontSize: 12, color: GREEN, fontWeight: 700, display: "flex", alignItems: "center", gap: 6 }}>
            <i className="fa-solid fa-shield-halved" style={{ fontSize: 13 }} />
            Tickets are issued instantly upon confirmation.
          </div>
        </div>
      </div>

      {/* Sticky confirm button */}
      <div style={{ position: "fixed", bottom: 0, left: 0, right: 0, background: "#fff", borderTop: "1px solid #e2e8f0", padding: "12px 16px", zIndex: 50 }}>
        <button
          onClick={handleConfirm}
          disabled={booking}
          style={{
            width: "100%", padding: "15px", borderRadius: 16, border: "none",
            background: booking ? "#94a3b8" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`,
            color: "#fff", fontSize: 15, fontWeight: 800,
            cursor: booking ? "wait" : "pointer", fontFamily: "inherit",
            boxShadow: booking ? "none" : `0 6px 20px ${GREEN}40`,
          }}
        >
          {booking ? (
            <><i className="fa-solid fa-circle-notch fa-spin" style={{ marginRight: 8 }} />Processing…</>
          ) : (
            <>Confirm & Book · ₱{total.toFixed(2)}</>
          )}
        </button>
      </div>
    </div>
  );
}
