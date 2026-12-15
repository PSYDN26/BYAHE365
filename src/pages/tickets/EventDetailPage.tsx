import { useState, useEffect } from "react";
import { useNavigate, useRouter } from "../../lib/router";
import * as ticketsApi from "../../lib/ticketsApi";
import { resolveCityName } from "../../lib/addressApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

export default function EventDetailPage() {
  const { path } = useRouter();
  const navigate = useNavigate();
  const slug = path.split("/tickets/event/")[1]?.split("/")[0] ?? "";

  const [event, setEvent] = useState<ticketsApi.TicketEvent | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [quantities, setQuantities] = useState<Record<string, number>>({});
  const [cityName, setCityName] = useState("");

  useEffect(() => {
    if (!slug) return;
    ticketsApi.getEvent(slug)
      .then(({ event: ev }) => {
        setEvent(ev);
        if (ev.city_psgc) resolveCityName(ev.city_psgc).then(setCityName);
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }, [slug]);

  function setQty(typeId: string, delta: number) {
    setQuantities((prev) => {
      const cur = prev[typeId] ?? 0;
      const tier = event?.ticket_types?.find((t) => t.id === typeId);
      const max = tier ? Math.max(0, tier.capacity - tier.sold_count) : 0;
      return { ...prev, [typeId]: Math.min(max, Math.max(0, cur + delta)) };
    });
  }

  function handleBuy(typeId: string) {
    const qty = quantities[typeId] ?? 1;
    const tier = event?.ticket_types?.find((t) => t.id === typeId);
    if (!event || !tier) return;
    sessionStorage.setItem("checkout", JSON.stringify({ event, tier, quantity: qty }));
    navigate("/tickets/checkout");
  }

  if (loading) {
    return (
      <div style={{ minHeight: "100vh", background: "#f8fafc", display: "flex", alignItems: "center", justifyContent: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 28, color: GREEN }} />
      </div>
    );
  }

  if (error || !event) {
    return (
      <div style={{ minHeight: "100vh", background: "#f8fafc", display: "flex", alignItems: "center", justifyContent: "center", fontFamily: "'Plus Jakarta Sans', sans-serif", flexDirection: "column", gap: 12 }}>
        <i className="fa-solid fa-circle-exclamation" style={{ fontSize: 36, color: "#dc2626" }} />
        <div style={{ fontSize: 15, fontWeight: 700, color: "#0f172a" }}>Event not found</div>
        <button onClick={() => navigate("/tickets")} style={{ padding: "10px 20px", borderRadius: 10, border: "none", background: GREEN, color: "#fff", fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>
          Back to Events
        </button>
      </div>
    );
  }

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Cover */}
      <div style={{ position: "relative", height: 240, background: event.cover_url ? `url(${event.cover_url}) center/cover no-repeat` : `linear-gradient(135deg, ${GREEN}30, ${ORANGE}20)`, overflow: "hidden" }}>
        <div style={{ position: "absolute", inset: 0, background: "linear-gradient(to bottom, rgba(0,0,0,0.3) 0%, rgba(0,0,0,0.6) 100%)" }} />
        <button
          onClick={() => navigate("/tickets")}
          style={{ position: "absolute", top: 16, left: 16, width: 38, height: 38, borderRadius: 10, background: "rgba(255,255,255,0.2)", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center", backdropFilter: "blur(8px)" }}
        >
          <i className="fa-solid fa-arrow-left" style={{ fontSize: 14, color: "#fff" }} />
        </button>
        <div style={{ position: "absolute", bottom: 20, left: 16, right: 16 }}>
          <span style={{ background: ORANGE, color: "#fff", fontSize: 10, fontWeight: 700, padding: "3px 9px", borderRadius: 6, marginBottom: 8, display: "inline-block" }}>
            {event.category.charAt(0).toUpperCase() + event.category.slice(1)}
          </span>
          <h1 style={{ color: "#fff", fontSize: 22, fontWeight: 900, margin: 0, lineHeight: 1.2 }}>{event.title}</h1>
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {/* Event meta */}
        <div style={{ background: "#fff", borderRadius: 18, padding: 18, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", marginBottom: 16 }}>
          <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
            <MetaRow icon="fa-calendar" text={new Date(event.date).toLocaleDateString("en-PH", { weekday: "long", month: "long", day: "numeric", year: "numeric" })} />
            {event.end_date && <MetaRow icon="fa-clock" text={`Ends ${new Date(event.end_date).toLocaleTimeString("en-PH", { hour: "numeric", minute: "2-digit" })}`} />}
            <MetaRow icon="fa-location-dot" text={event.venue ? `${event.venue}, ${cityName || event.city_psgc}` : (cityName || event.city_psgc)} />
          </div>
          {event.description && (
            <div style={{ marginTop: 14, paddingTop: 14, borderTop: "1px solid #f1f5f9", fontSize: 13, color: "#475569", lineHeight: 1.6 }}>
              {event.description}
            </div>
          )}
        </div>

        {/* Ticket types */}
        <h2 style={{ fontSize: 14, fontWeight: 800, color: "#0f172a", margin: "0 0 12px", textTransform: "uppercase", letterSpacing: 0.4 }}>Select Tickets</h2>

        {(!event.ticket_types || event.ticket_types.length === 0) ? (
          <div style={{ textAlign: "center", padding: "32px 16px", background: "#fff", borderRadius: 18, boxShadow: "0 4px 20px rgba(0,0,0,0.07)" }}>
            <i className="fa-solid fa-ticket" style={{ fontSize: 28, color: "#cbd5e1", marginBottom: 10, display: "block" }} />
            <div style={{ fontSize: 13, color: "#94a3b8" }}>No tickets available yet.</div>
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
            {event.ticket_types.map((tt) => {
              const qty = quantities[tt.id] ?? 0;
              const available = Math.max(0, tt.capacity - tt.sold_count);
              const soldOut = available === 0;
              return (
                <div key={tt.id} style={{ background: "#fff", borderRadius: 18, padding: 18, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", opacity: soldOut ? 0.6 : 1 }}>
                  <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", marginBottom: 8 }}>
                    <div>
                      <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>{tt.name}</div>
                      {tt.description && <div style={{ fontSize: 12, color: "#64748b", marginTop: 2 }}>{tt.description}</div>}
                      <div style={{ fontSize: 11, color: soldOut ? "#dc2626" : "#94a3b8", marginTop: 3, fontWeight: 600 }}>
                        {soldOut ? "Sold out" : `${available} remaining`}
                      </div>
                    </div>
                    <div style={{ textAlign: "right" }}>
                      <div style={{ fontSize: 18, fontWeight: 900, color: GREEN }}>₱{tt.price}</div>
                    </div>
                  </div>

                  {!soldOut && (
                    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginTop: 12 }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
                        <button onClick={() => setQty(tt.id, -1)} disabled={qty === 0} style={{ width: 32, height: 32, borderRadius: 8, border: `1.5px solid ${qty === 0 ? "#e2e8f0" : GREEN}`, background: qty === 0 ? "#f8fafc" : `${GREEN}10`, color: qty === 0 ? "#cbd5e1" : GREEN, cursor: qty === 0 ? "not-allowed" : "pointer", fontSize: 16, fontWeight: 900, display: "flex", alignItems: "center", justifyContent: "center" }}>
                          −
                        </button>
                        <span style={{ fontSize: 16, fontWeight: 800, color: "#0f172a", minWidth: 24, textAlign: "center" }}>{qty}</span>
                        <button onClick={() => setQty(tt.id, 1)} style={{ width: 32, height: 32, borderRadius: 8, border: `1.5px solid ${GREEN}`, background: `${GREEN}10`, color: GREEN, cursor: "pointer", fontSize: 16, fontWeight: 900, display: "flex", alignItems: "center", justifyContent: "center" }}>
                          +
                        </button>
                      </div>
                      <button
                        onClick={() => handleBuy(tt.id)}
                        disabled={qty === 0}
                        style={{
                          padding: "10px 20px", borderRadius: 12, border: "none",
                          background: qty === 0 ? "#f1f5f9" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`,
                          color: qty === 0 ? "#94a3b8" : "#fff", fontSize: 13, fontWeight: 800,
                          cursor: qty === 0 ? "not-allowed" : "pointer", fontFamily: "inherit",
                          boxShadow: qty === 0 ? "none" : `0 4px 12px ${GREEN}40`,
                        }}
                      >
                        Buy · ₱{(tt.price * qty).toFixed(2)}
                      </button>
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}

function MetaRow({ icon, text }: { icon: string; text: string }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
      <div style={{ width: 32, height: 32, borderRadius: 8, background: `${GREEN}10`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 13, color: GREEN }} />
      </div>
      <span style={{ fontSize: 13, color: "#475569", fontWeight: 500 }}>{text}</span>
    </div>
  );
}
