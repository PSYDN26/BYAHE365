import { useState } from "react";
import { useNavigate } from "../lib/router";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

const ALL_SERVICES = [
  { icon: "fa-car-side", label: "Car Rides", desc: "TNVS ride-hailing", color: GREEN, status: "live", route: null },
  { icon: "fa-utensils", label: "Food Delivery", desc: "Order from local restaurants", color: GREEN, status: "live", route: "/food" },
  { icon: "fa-basket-shopping", label: "Mart", desc: "Groceries & essentials", color: GREEN, status: "coming_soon", route: null },
  { icon: "fa-box-open", label: "Express", desc: "Same-day parcel delivery", color: GREEN, status: "coming_soon", route: null },
  { icon: "fa-ticket", label: "Tickets", desc: "Events, concerts, & shows", color: GREEN, status: "live", route: "/tickets" },
  { icon: "fa-bell-concierge", label: "Dine Out", desc: "Restaurant reservations", color: ORANGE, status: "coming_soon", route: null },
  { icon: "fa-receipt", label: "Bills", desc: "Pay utilities & more", color: GREEN, status: "coming_soon", route: null },
  { icon: "fa-motorcycle", label: "Delivery Riders", desc: "Quick errands & deliveries", color: GREEN, status: "live", route: null },
  { icon: "fa-car-rear", label: "Car Rental", desc: "Rent vehicles for trips", color: GREEN, status: "coming_soon", route: null },
  { icon: "fa-calendar-check", label: "Events", desc: "Create & manage events", color: GREEN, status: "live", route: null },
  { icon: "fa-map-location-dot", label: "Tours", desc: "Guided tours & packages", color: GREEN, status: "coming_soon", route: null },
  { icon: "fa-person-hiking", label: "Activities", desc: "Outdoor & indoor experiences", color: GREEN, status: "coming_soon", route: null },
  { icon: "fa-hotel", label: "Hotels", desc: "Accommodation booking", color: GREEN, status: "coming_soon", route: null },
  { icon: "fa-person-running", label: "Errands", desc: "Let someone run errands for you", color: GREEN, status: "coming_soon", route: null },
];

export default function ServicesPage() {
  const navigate = useNavigate();
  const [filter, setFilter] = useState<"all" | "live" | "coming_soon">("all");

  const filtered =
    filter === "all"
      ? ALL_SERVICES
      : ALL_SERVICES.filter((s) => s.status === filter);

  return (
    <div
      style={{
        minHeight: "100vh",
        padding: "0 0 100px",
        background: "#fbfcfb",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
      }}
    >
      {/* Header */}
      <div style={{ padding: "24px 16px 16px" }}>
        <h1 style={{ fontSize: 22, fontWeight: 800, color: "#0f172a", margin: "0 0 4px" }}>
          Services
        </h1>
        <p style={{ fontSize: 13, color: "#64748b", margin: 0 }}>
          Everything you need, in one place
        </p>
      </div>

      {/* Filter pills */}
      <div style={{ padding: "0 16px 16px", display: "flex", gap: 8 }}>
        {(["all", "live", "coming_soon"] as const).map((f) => (
          <button
            key={f}
            onClick={() => setFilter(f)}
            style={{
              padding: "7px 14px",
              borderRadius: 10,
              border: "none",
              background: filter === f ? GREEN : "#f1f5f9",
              color: filter === f ? "#fff" : "#64748b",
              fontSize: 12,
              fontWeight: 700,
              cursor: "pointer",
              fontFamily: "inherit",
              transition: "all 0.15s",
            }}
          >
            {f === "all" ? "All" : f === "live" ? "Live" : "Coming Soon"}
          </button>
        ))}
      </div>

      {/* Service grid */}
      <div
        style={{
          padding: "0 16px",
          display: "grid",
          gridTemplateColumns: "repeat(auto-fill, minmax(160px, 1fr))",
          gap: 12,
        }}
      >
        {filtered.map((service) => (
          <ServiceCard key={service.label} service={service} onNavigate={service.route ? () => navigate(service.route!) : undefined} />
        ))}
      </div>
    </div>
  );
}

function ServiceCard({
  service,
  onNavigate,
}: {
  service: (typeof ALL_SERVICES)[0];
  onNavigate?: () => void;
}) {
  const [hovered, setHovered] = useState(false);
  const isLive = service.status === "live";

  return (
    <div
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => setHovered(false)}
      onClick={onNavigate}
      style={{
        background: "#fff",
        borderRadius: 18,
        padding: "20px 16px",
        border: "1px solid #f1f5f9",
        boxShadow: hovered ? "0 8px 24px rgba(0,0,0,0.1)" : "0 2px 8px rgba(0,0,0,0.04)",
        cursor: isLive ? "pointer" : "default",
        transition: "all 0.2s",
        transform: hovered && isLive ? "translateY(-2px)" : "none",
        opacity: isLive ? 1 : 0.7,
        position: "relative",
      }}
    >
      {!isLive && (
        <div
          style={{
            position: "absolute",
            top: 10,
            right: 10,
            background: "#fef3c7",
            color: "#92400e",
            fontSize: 9,
            fontWeight: 800,
            padding: "3px 7px",
            borderRadius: 6,
          }}
        >
          SOON
        </div>
      )}
      <div
        style={{
          width: 48,
          height: 48,
          borderRadius: 14,
          background: `${service.color}12`,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          marginBottom: 12,
        }}
      >
        <i
          className={`fa-solid ${service.icon}`}
          style={{ fontSize: 20, color: service.color }}
        />
      </div>
      <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 4 }}>
        {service.label}
      </div>
      <div style={{ fontSize: 11, color: "#64748b", lineHeight: 1.4 }}>
        {service.desc}
      </div>
    </div>
  );
}
