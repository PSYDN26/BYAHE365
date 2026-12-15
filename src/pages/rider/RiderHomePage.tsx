import { useState, useEffect, useRef, useCallback } from "react";
import { useNavigate } from "../../lib/router";
import {
  getRiderProfile, updateRiderLocation, getPendingOffers, respondToOffer,
  Rider, RiderStatus, PendingOffer,
} from "../../lib/riderApi";

const ORANGE = "#F7941D";
const GREEN = "#0F5C4D";

export default function RiderHomePage() {
  const navigate = useNavigate();
  const [rider, setRider] = useState<Rider | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [toggling, setToggling] = useState(false);
  const [gpsError, setGpsError] = useState<string | null>(null);

  // Pending push-offer state
  const [pendingOffer, setPendingOffer] = useState<PendingOffer | null>(null);
  const [offerCountdown, setOfferCountdown] = useState(0);
  const [responding, setResponding] = useState(false);
  const offerPollRef = useRef<ReturnType<typeof setInterval> | null>(null);
  const countdownRef = useRef<ReturnType<typeof setInterval> | null>(null);

  const heartbeatRef = useRef<ReturnType<typeof setInterval> | null>(null);
  const lastPosRef = useRef<{ lat: number; lng: number }>({ lat: 0, lng: 0 });

  const clearOfferTimers = useCallback(() => {
    if (countdownRef.current) { clearInterval(countdownRef.current); countdownRef.current = null; }
  }, []);

  function startOfferCountdown(deadline: string) {
    clearOfferTimers();
    const tick = () => {
      const secs = Math.max(0, Math.floor((new Date(deadline).getTime() - Date.now()) / 1000));
      setOfferCountdown(secs);
      if (secs <= 0) {
        clearOfferTimers();
        setPendingOffer(null);
      }
    };
    tick();
    countdownRef.current = setInterval(tick, 500);
  }

  function startOfferPolling() {
    if (offerPollRef.current) return;
    offerPollRef.current = setInterval(() => {
      getPendingOffers()
        .then((r) => {
          const top = r.offers[0] ?? null;
          setPendingOffer((prev) => {
            if (!top) { clearOfferTimers(); return null; }
            if (prev?.assignment_id !== top.assignment_id) {
              startOfferCountdown(top.accept_deadline);
            }
            return top;
          });
        })
        .catch(() => {});
    }, 5000);
    // Immediate first poll
    getPendingOffers()
      .then((r) => {
        const top = r.offers[0] ?? null;
        if (top) { setPendingOffer(top); startOfferCountdown(top.accept_deadline); }
      })
      .catch(() => {});
  }

  function stopOfferPolling() {
    if (offerPollRef.current) { clearInterval(offerPollRef.current); offerPollRef.current = null; }
    clearOfferTimers();
    setPendingOffer(null);
  }

  function stopHeartbeat() {
    if (heartbeatRef.current) { clearInterval(heartbeatRef.current); heartbeatRef.current = null; }
  }

  function startOnlineServices(lat: number, lng: number) {
    lastPosRef.current = { lat, lng };
    stopHeartbeat();
    heartbeatRef.current = setInterval(() => {
      navigator.geolocation.getCurrentPosition(
        (pos) => {
          lastPosRef.current = { lat: pos.coords.latitude, lng: pos.coords.longitude };
          updateRiderLocation(pos.coords.latitude, pos.coords.longitude).catch(() => {});
        },
        () => { updateRiderLocation(lastPosRef.current.lat, lastPosRef.current.lng).catch(() => {}); }
      );
    }, 60000);
    startOfferPolling();
  }

  function stopOnlineServices() {
    stopHeartbeat();
    stopOfferPolling();
  }

  useEffect(() => {
    getRiderProfile()
      .then((r) => {
        setRider(r.rider);
        if (r.rider.status === "online" || r.rider.status === "busy") {
          startOnlineServices(r.rider.last_lat ?? 0, r.rider.last_lng ?? 0);
        }
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
    return () => { stopHeartbeat(); stopOfferPolling(); };
  }, []);

  async function handleOfferResponse(response: "accept" | "decline") {
    if (!pendingOffer || responding) return;
    setResponding(true);
    try {
      const res = await respondToOffer(pendingOffer.assignment_id, response);
      clearOfferTimers();
      setPendingOffer(null);
      if (res.action_taken === "assigned") {
        setRider((prev) => prev ? { ...prev, active_order_count: (prev.active_order_count ?? 0) + 1, status: "busy" } : prev);
        navigate("/rider/delivery");
      }
    } catch { /* swallow — offer may have expired */ } finally {
      setResponding(false);
    }
  }

  async function toggleStatus() {
    if (!rider || toggling) return;
    const next: RiderStatus = (rider.status === "online" || rider.status === "busy") ? "offline" : "online";

    if (next === "online") {
      setToggling(true);
      setGpsError(null);
      navigator.geolocation.getCurrentPosition(
        async (pos) => {
          try {
            await updateRiderLocation(pos.coords.latitude, pos.coords.longitude, "online");
            setRider({ ...rider, status: "online", last_lat: pos.coords.latitude, last_lng: pos.coords.longitude });
            startOnlineServices(pos.coords.latitude, pos.coords.longitude);
          } catch (e: any) {
            setGpsError(e.message);
          } finally {
            setToggling(false);
          }
        },
        () => {
          setGpsError("Location access is required to go online and receive orders. Please allow location in your browser settings, then try again.");
          setToggling(false);
        },
        { enableHighAccuracy: true, timeout: 10000 }
      );
    } else {
      setToggling(true);
      try {
        await updateRiderLocation(lastPosRef.current.lat, lastPosRef.current.lng, "offline");
        setRider({ ...rider, status: "offline" });
        stopOnlineServices();
      } catch (e: any) {
        setGpsError(e.message);
      } finally {
        setToggling(false);
      }
    }
  }

  const isOnline = rider?.status === "online" || rider?.status === "busy";
  const statusColor = isOnline ? "#16a34a" : "#94a3b8";

  if (loading) {
    return (
      <div style={{ padding: 24, display: "flex", flexDirection: "column", gap: 12, fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        {[1, 2, 3].map((i) => (
          <div key={i} style={{ height: 80, borderRadius: 16, background: "#f1f5f9" }} />
        ))}
      </div>
    );
  }

  if (error) {
    return (
      <div style={{ padding: 32, textAlign: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <div style={{ width: 64, height: 64, borderRadius: "50%", background: "#fff7ed", display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 16px" }}>
          <i className="fa-solid fa-person-biking" style={{ fontSize: 28, color: ORANGE }} />
        </div>
        <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>Rider Account Pending</div>
        <div style={{ fontSize: 13, color: "#64748b", lineHeight: 1.6, marginBottom: 20 }}>
          Your rider profile is not yet active. Please complete your KYC identity verification and wait for approval to start accepting deliveries.
        </div>
        <div style={{ fontSize: 11, color: "#cbd5e1", background: "#f8fafc", padding: "8px 14px", borderRadius: 8, display: "inline-block" }}>
          {error}
        </div>
      </div>
    );
  }

  return (
    <div style={{ padding: "20px 16px 16px", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", flexDirection: "column", gap: 16 }}>

      {/* ── Incoming offer overlay ── */}
      {pendingOffer && (
        <div style={{
          position: "fixed", inset: 0, zIndex: 9999,
          background: "rgba(0,0,0,0.55)", backdropFilter: "blur(4px)",
          display: "flex", alignItems: "flex-end", justifyContent: "center",
          padding: "0 0 24px",
          animation: "fadeIn 0.2s ease",
        }}>
          <div style={{
            width: "100%", maxWidth: 420,
            background: "#fff", borderRadius: "24px 24px 20px 20px",
            padding: "24px 20px 20px", margin: "0 12px",
            boxShadow: "0 -4px 40px rgba(0,0,0,0.25)",
            animation: "slideUp 0.3s cubic-bezier(0.34,1.56,0.64,1)",
          }}>
            {/* Countdown ring */}
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 16 }}>
              <div>
                <div style={{ fontSize: 11, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.6 }}>New Delivery Offer</div>
                <div style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", marginTop: 2 }}>Order Assigned to You</div>
              </div>
              <div style={{
                width: 54, height: 54, borderRadius: "50%",
                background: offerCountdown <= 10 ? "#fef2f2" : `${ORANGE}12`,
                border: `3px solid ${offerCountdown <= 10 ? "#ef4444" : ORANGE}`,
                display: "flex", flexDirection: "column",
                alignItems: "center", justifyContent: "center",
                transition: "all 0.3s",
              }}>
                <div style={{ fontSize: 18, fontWeight: 900, color: offerCountdown <= 10 ? "#ef4444" : ORANGE, lineHeight: 1 }}>{offerCountdown}</div>
                <div style={{ fontSize: 9, color: "#94a3b8", fontWeight: 600 }}>secs</div>
              </div>
            </div>

            {/* Route */}
            <div style={{ background: "#f8fafc", borderRadius: 14, padding: "14px 16px", marginBottom: 14, display: "flex", flexDirection: "column", gap: 10 }}>
              <div style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
                <div style={{ width: 28, height: 28, borderRadius: 8, background: `${GREEN}15`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0, marginTop: 1 }}>
                  <i className="fa-solid fa-store" style={{ fontSize: 11, color: GREEN }} />
                </div>
                <div>
                  <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.4 }}>Pickup</div>
                  <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{pendingOffer.restaurant_name}</div>
                  <div style={{ fontSize: 11, color: "#64748b" }}>{pendingOffer.restaurant_address}</div>
                </div>
              </div>
              <div style={{ height: 1, background: "#e8edf2", marginLeft: 40 }} />
              <div style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
                <div style={{ width: 28, height: 28, borderRadius: 8, background: `${ORANGE}15`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0, marginTop: 1 }}>
                  <i className="fa-solid fa-location-dot" style={{ fontSize: 11, color: ORANGE }} />
                </div>
                <div>
                  <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 0.4 }}>Drop-off</div>
                  <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{pendingOffer.delivery_address_short}</div>
                </div>
              </div>
            </div>

            {/* Metrics */}
            <div style={{ display: "flex", gap: 8, marginBottom: 18 }}>
              {[
                { label: "Earnings", value: `₱${pendingOffer.earning.toFixed(2)}`, color: GREEN, icon: "fa-peso-sign" },
                { label: "Distance", value: pendingOffer.distance_km ? `${pendingOffer.distance_km.toFixed(1)} km` : "—", color: "#3b82f6", icon: "fa-route" },
                { label: "Items", value: `${pendingOffer.items_count} item${pendingOffer.items_count !== 1 ? "s" : ""}`, color: ORANGE, icon: "fa-bag-shopping" },
              ].map(({ label, value, color, icon }) => (
                <div key={label} style={{ flex: 1, background: `${color}08`, borderRadius: 12, padding: "10px 0", textAlign: "center", border: `1px solid ${color}20` }}>
                  <i className={`fa-solid ${icon}`} style={{ fontSize: 11, color, marginBottom: 4, display: "block" }} />
                  <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a" }}>{value}</div>
                  <div style={{ fontSize: 10, color: "#94a3b8", marginTop: 1 }}>{label}</div>
                </div>
              ))}
            </div>

            {/* Buttons */}
            <div style={{ display: "flex", gap: 10 }}>
              <button
                onClick={() => handleOfferResponse("decline")}
                disabled={responding}
                style={{
                  flex: 1, padding: "14px", borderRadius: 14, border: "1.5px solid #e2e8f0",
                  background: "#f8fafc", color: "#64748b", fontSize: 14, fontWeight: 700,
                  cursor: responding ? "not-allowed" : "pointer", fontFamily: "inherit",
                  opacity: responding ? 0.6 : 1,
                }}
              >
                Decline
              </button>
              <button
                onClick={() => handleOfferResponse("accept")}
                disabled={responding}
                style={{
                  flex: 2, padding: "14px", borderRadius: 14, border: "none",
                  background: responding ? "#f1f5f9" : `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`,
                  color: responding ? "#94a3b8" : "#fff", fontSize: 14, fontWeight: 800,
                  cursor: responding ? "not-allowed" : "pointer", fontFamily: "inherit",
                  boxShadow: responding ? "none" : `0 6px 18px ${GREEN}40`,
                  display: "flex", alignItems: "center", justifyContent: "center", gap: 7,
                }}
              >
                {responding
                  ? <><i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 13 }} /> Processing...</>
                  : <><i className="fa-solid fa-circle-check" style={{ fontSize: 13 }} /> Accept Order</>
                }
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Active delivery banner */}
      {rider && rider.active_order_count > 0 && (
        <button
          onClick={() => navigate("/rider/delivery")}
          style={{
            width: "100%",
            background: `linear-gradient(135deg, ${GREEN} 0%, #083328 100%)`,
            borderRadius: 18,
            border: "none",
            padding: "16px 20px",
            display: "flex",
            alignItems: "center",
            gap: 14,
            cursor: "pointer",
            boxShadow: `0 8px 24px ${GREEN}40`,
            animation: "slideDown 0.3s ease",
            textAlign: "left",
          }}
        >
          <div style={{ width: 42, height: 42, borderRadius: 12, background: "rgba(255,255,255,0.15)", display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
            <i className="fa-solid fa-truck-fast" style={{ fontSize: 18, color: "#fff" }} />
          </div>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 14, fontWeight: 900, color: "#fff" }}>You have an active delivery!</div>
            <div style={{ fontSize: 12, color: "rgba(255,255,255,0.7)", marginTop: 2 }}>Tap to view your current order</div>
          </div>
          <i className="fa-solid fa-chevron-right" style={{ fontSize: 13, color: "rgba(255,255,255,0.6)" }} />
        </button>
      )}

      {/* GPS / location error */}
      {gpsError && (
        <div style={{ background: "#fef3c7", border: "1px solid #fde68a", borderRadius: 12, padding: "12px 14px", display: "flex", gap: 10, alignItems: "flex-start" }}>
          <i className="fa-solid fa-location-crosshairs" style={{ color: "#d97706", marginTop: 1, flexShrink: 0 }} />
          <div style={{ fontSize: 13, color: "#92400e", lineHeight: 1.5 }}>{gpsError}</div>
        </div>
      )}

      {/* Status toggle card */}
      <div style={{
        background: isOnline ? "linear-gradient(135deg, #16a34a 0%, #15803d 100%)" : "linear-gradient(135deg, #334155 0%, #1e293b 100%)",
        borderRadius: 20, padding: "20px",
        display: "flex", alignItems: "center", justifyContent: "space-between",
        boxShadow: isOnline ? "0 8px 24px rgba(22,163,74,0.3)" : "0 8px 24px rgba(15,23,42,0.15)",
        transition: "all 0.4s ease",
      }}>
        <div>
          <div style={{ fontSize: 11, fontWeight: 600, color: "rgba(255,255,255,0.6)", letterSpacing: 0.5, textTransform: "uppercase" }}>
            Rider Status
          </div>
          <div style={{ fontSize: 22, fontWeight: 900, color: "#fff", marginTop: 4 }}>
            {toggling ? "Updating..." : isOnline ? "Online" : "Offline"}
          </div>
          <div style={{ fontSize: 12, color: "rgba(255,255,255,0.6)", marginTop: 2 }}>
            {isOnline ? "Accepting new orders" : "Not visible to customers"}
          </div>
        </div>
        <button onClick={toggleStatus} disabled={toggling} style={{
          width: 56, height: 30, borderRadius: 15,
          background: isOnline ? "rgba(255,255,255,0.3)" : "rgba(255,255,255,0.15)",
          border: "2px solid rgba(255,255,255,0.4)",
          cursor: toggling ? "not-allowed" : "pointer",
          position: "relative", transition: "all 0.3s",
        }}>
          <div style={{
            position: "absolute", top: 2, left: isOnline ? 26 : 2,
            width: 22, height: 22, borderRadius: "50%",
            background: "#fff", transition: "left 0.3s ease",
            boxShadow: "0 2px 6px rgba(0,0,0,0.2)",
          }} />
        </button>
      </div>

      {/* City warning */}
      {rider && !rider.city_psgc && (
        <div style={{ background: "#fef3c7", border: "1px solid #fde68a", borderRadius: 12, padding: "12px 14px", display: "flex", gap: 10, alignItems: "flex-start" }}>
          <i className="fa-solid fa-triangle-exclamation" style={{ color: "#d97706", flexShrink: 0, marginTop: 1 }} />
          <div style={{ fontSize: 13, color: "#92400e" }}>
            No service city set on your profile. Orders are matched by city — contact support to update your service area.
          </div>
        </div>
      )}

      {/* Stats */}
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
        {[
          { label: "Total Deliveries", value: rider?.total_deliveries ?? 0, icon: "fa-truck-fast", color: GREEN },
          { label: "Your Rating", value: rider?.rating ? `${rider.rating}★` : "—", icon: "fa-star", color: "#f59e0b" },
          { label: "Active Orders", value: rider?.active_order_count ?? 0, icon: "fa-clock", color: "#3b82f6" },
        ].map(({ label, value, icon, color }) => (
          <div key={label} style={{ background: "#fff", borderRadius: 14, padding: "14px 16px", border: "1px solid #f1f5f9", boxShadow: "0 1px 4px rgba(15,23,42,0.05)" }}>
            <div style={{ width: 32, height: 32, borderRadius: 9, background: `${color}15`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 8 }}>
              <i className={`fa-solid ${icon}`} style={{ fontSize: 13, color }} />
            </div>
            <div style={{ fontSize: 18, fontWeight: 900, color: "#0f172a" }}>{value}</div>
            <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2, fontWeight: 500 }}>{label}</div>
          </div>
        ))}
        {/* Available Offers tappable card */}
        <button
          onClick={() => navigate("/rider/pool")}
          style={{ background: `${ORANGE}08`, borderRadius: 14, padding: "14px 16px", border: `1.5px solid ${ORANGE}30`, boxShadow: "0 1px 4px rgba(15,23,42,0.05)", textAlign: "left", cursor: "pointer" }}
        >
          <div style={{ width: 32, height: 32, borderRadius: 9, background: `${ORANGE}18`, display: "flex", alignItems: "center", justifyContent: "center", marginBottom: 8 }}>
            <i className="fa-solid fa-list-check" style={{ fontSize: 13, color: ORANGE }} />
          </div>
          <div style={{ fontSize: 14, fontWeight: 900, color: ORANGE, display: "flex", alignItems: "center", gap: 4 }}>
            View
            <i className="fa-solid fa-chevron-right" style={{ fontSize: 10 }} />
          </div>
          <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2, fontWeight: 500 }}>Available Offers</div>
        </button>
      </div>

      {/* Quick actions */}
      <div style={{ background: "#fff", borderRadius: 16, overflow: "hidden", border: "1px solid #f1f5f9", boxShadow: "0 1px 4px rgba(15,23,42,0.05)" }}>
        <div style={{ padding: "14px 16px 10px", fontSize: 12, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.5 }}>
          Quick Actions
        </div>
        {[
          { icon: "fa-list", label: "Available Offers", sub: "Browse and claim open orders", path: "/rider/pool", color: ORANGE },
          { icon: "fa-truck-fast", label: "Active Delivery", sub: "View your current order", path: "/rider/delivery", color: GREEN },
          { icon: "fa-clock-rotate-left", label: "Delivery History", sub: "Past earnings & deliveries", path: "/rider/history", color: "#3b82f6" },
        ].map(({ icon, label, sub, path, color }) => (
          <button key={path} onClick={() => navigate(path)}
            style={{ display: "flex", alignItems: "center", gap: 14, width: "100%", padding: "13px 16px", background: "transparent", border: "none", borderTop: "1px solid #f8fafc", cursor: "pointer", textAlign: "left" }}>
            <div style={{ width: 38, height: 38, borderRadius: 11, background: `${color}12`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
              <i className={`fa-solid ${icon}`} style={{ fontSize: 15, color }} />
            </div>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{label}</div>
              <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 1 }}>{sub}</div>
            </div>
            <i className="fa-solid fa-chevron-right" style={{ fontSize: 11, color: "#cbd5e1" }} />
          </button>
        ))}
      </div>

      {/* Rider info */}
      {rider && (
        <div style={{ background: "#fff", borderRadius: 16, padding: "14px 16px", border: "1px solid #f1f5f9", boxShadow: "0 1px 4px rgba(15,23,42,0.05)" }}>
          <div style={{ fontSize: 12, fontWeight: 700, color: "#64748b", textTransform: "uppercase", letterSpacing: 0.5, marginBottom: 10 }}>Rider Info</div>
          <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
            <div style={{ width: 46, height: 46, borderRadius: "50%", background: ORANGE, color: "#fff", fontWeight: 900, fontSize: 16, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
              {rider.display_name.charAt(0).toUpperCase()}
            </div>
            <div>
              <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>{rider.display_name}</div>
              <div style={{ fontSize: 12, color: "#64748b", marginTop: 1 }}>{rider.phone}</div>
              <div style={{ display: "flex", alignItems: "center", gap: 6, marginTop: 4 }}>
                <div style={{ width: 8, height: 8, borderRadius: "50%", background: statusColor }} />
                <span style={{ fontSize: 11, fontWeight: 600, color: statusColor, textTransform: "capitalize" }}>{rider.status}</span>
                {rider.city_psgc && <span style={{ fontSize: 11, color: "#94a3b8" }}>· {rider.city_psgc}</span>}
              </div>
            </div>
          </div>
        </div>
      )}

      <style>{`
        @keyframes slideDown {
          from { opacity: 0; transform: translateY(-12px); }
          to   { opacity: 1; transform: translateY(0); }
        }
        @keyframes fadeIn {
          from { opacity: 0; }
          to   { opacity: 1; }
        }
        @keyframes slideUp {
          from { opacity: 0; transform: translateY(60px); }
          to   { opacity: 1; transform: translateY(0); }
        }
      `}</style>
    </div>
  );
}
