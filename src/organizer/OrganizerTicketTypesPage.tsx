import { useState, useEffect } from "react";
import { useNavigate, useRouter } from "../lib/router";
import * as ticketsApi from "../lib/ticketsApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

export default function OrganizerTicketTypesPage() {
  const { path } = useRouter();
  const navigate = useNavigate();
  const eventId = path.split("/")[3];

  const [ticketTypes, setTicketTypes] = useState<ticketsApi.TicketType[]>([]);
  const [event, setEvent] = useState<ticketsApi.TicketEvent | null>(null);
  const [loading, setLoading] = useState(true);
  const [showForm, setShowForm] = useState(false);
  const [editing, setEditing] = useState<ticketsApi.TicketType | null>(null);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");

  const [form, setForm] = useState({ name: "", description: "", price: "", capacity: "" });

  useEffect(() => {
    if (!eventId) return;
    ticketsApi.getOrganizerEvents()
      .then(({ events }) => {
        const ev = events.find((e) => e.id === eventId);
        setEvent(ev ?? null);
        if (ev?.ticket_types) setTicketTypes(ev.ticket_types);
      })
      .catch(() => {})
      .finally(() => setLoading(false));
  }, [eventId]);

  function openAddForm() {
    setEditing(null);
    setForm({ name: "", description: "", price: "", capacity: "" });
    setShowForm(true);
  }

  function openEditForm(tt: ticketsApi.TicketType) {
    setEditing(tt);
    setForm({ name: tt.name, description: tt.description, price: String(tt.price), capacity: String(tt.capacity) });
    setShowForm(true);
  }

  async function handleSave() {
    if (!form.name.trim() || !form.price || !form.capacity) {
      setError("Name, price, and capacity are required");
      return;
    }
    setError("");
    setSaving(true);
    try {
      const payload: Partial<ticketsApi.TicketType> & { event_id: string } = {
        event_id: eventId,
        name: form.name,
        description: form.description,
        price: parseFloat(form.price),
        capacity: parseInt(form.capacity, 10),
        ...(editing ? { id: editing.id } : {}),
      };
      const { ticket_type } = await ticketsApi.saveTicketType(payload);
      setTicketTypes((prev) => {
        const idx = prev.findIndex((t) => t.id === ticket_type.id);
        if (idx >= 0) {
          const next = [...prev];
          next[idx] = ticket_type;
          return next;
        }
        return [...prev, ticket_type];
      });
      setShowForm(false);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Failed to save");
    } finally {
      setSaving(false);
    }
  }

  if (loading) {
    return (
      <div style={{ minHeight: "100vh", background: "#f8fafc", display: "flex", alignItems: "center", justifyContent: "center", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 28, color: GREEN }} />
      </div>
    );
  }

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 120px", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #e2e8f0", padding: "16px 16px" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
          <button
            onClick={() => navigate(`/organizer/events/${eventId}/edit`)}
            style={{ width: 36, height: 36, borderRadius: 10, border: "1.5px solid #e2e8f0", background: "#fff", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
          >
            <i className="fa-solid fa-arrow-left" style={{ fontSize: 14, color: "#475569" }} />
          </button>
          <div style={{ flex: 1, minWidth: 0 }}>
            <h1 style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", margin: 0 }}>Ticket Tiers</h1>
            {event && <p style={{ fontSize: 12, color: "#64748b", margin: 0, whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>{event.title}</p>}
          </div>
          <button
            onClick={openAddForm}
            style={{ display: "flex", alignItems: "center", gap: 6, padding: "9px 14px", borderRadius: 10, border: "none", background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: "#fff", fontSize: 12, fontWeight: 800, cursor: "pointer", fontFamily: "inherit", boxShadow: `0 3px 10px ${GREEN}40` }}
          >
            <i className="fa-solid fa-plus" style={{ fontSize: 11 }} />
            Add Tier
          </button>
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {ticketTypes.length === 0 ? (
          <div style={{ textAlign: "center", padding: "56px 16px" }}>
            <div style={{ width: 64, height: 64, borderRadius: 18, background: `${GREEN}10`, display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 14px" }}>
              <i className="fa-solid fa-tags" style={{ fontSize: 26, color: `${GREEN}70` }} />
            </div>
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No ticket tiers yet</div>
            <div style={{ fontSize: 13, color: "#64748b", marginBottom: 20 }}>Add at least one tier so customers can buy tickets.</div>
            <button onClick={openAddForm} style={{ padding: "11px 24px", borderRadius: 12, border: "none", background: GREEN, color: "#fff", fontSize: 13, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>
              Add First Tier
            </button>
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
            {ticketTypes.map((tt) => (
              <TicketTierCard key={tt.id} tier={tt} onEdit={() => openEditForm(tt)} />
            ))}
          </div>
        )}
      </div>

      {/* Publish CTA */}
      {event && event.status === "draft" && ticketTypes.length > 0 && (
        <div style={{ position: "fixed", bottom: 0, left: 0, right: 0, background: "#fff", borderTop: "1px solid #e2e8f0", padding: "12px 16px", zIndex: 50 }}>
          <button
            onClick={async () => {
              await ticketsApi.setEventStatus(eventId, "publish");
              navigate("/organizer/events");
            }}
            style={{ width: "100%", padding: "14px", borderRadius: 14, border: "none", background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: "#fff", fontSize: 14, fontWeight: 800, cursor: "pointer", fontFamily: "inherit", boxShadow: `0 4px 16px ${GREEN}40` }}
          >
            <i className="fa-solid fa-eye" style={{ marginRight: 8 }} />
            Publish Event
          </button>
        </div>
      )}

      {/* Drawer */}
      {showForm && (
        <div style={{ position: "fixed", inset: 0, zIndex: 100, background: "rgba(0,0,0,0.4)", display: "flex", alignItems: "flex-end" }} onClick={() => setShowForm(false)}>
          <div style={{ width: "100%", background: "#fff", borderRadius: "24px 24px 0 0", padding: "24px 20px 40px" }} onClick={(e) => e.stopPropagation()}>
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 20 }}>
              <h2 style={{ fontSize: 16, fontWeight: 900, color: "#0f172a", margin: 0 }}>{editing ? "Edit Tier" : "New Ticket Tier"}</h2>
              <button onClick={() => setShowForm(false)} style={{ background: "none", border: "none", cursor: "pointer", fontSize: 16, color: "#94a3b8" }}>
                <i className="fa-solid fa-xmark" />
              </button>
            </div>

            {error && (
              <div style={{ background: "#fee2e2", borderRadius: 10, padding: 12, marginBottom: 14, fontSize: 12, color: "#dc2626", fontWeight: 700 }}>
                {error}
              </div>
            )}

            <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
              <DrawerField label="Tier Name *">
                <input value={form.name} onChange={(e) => setForm((p) => ({ ...p, name: e.target.value }))} placeholder="e.g. General Admission" style={inputStyle} />
              </DrawerField>
              <DrawerField label="Description">
                <input value={form.description} onChange={(e) => setForm((p) => ({ ...p, description: e.target.value }))} placeholder="What's included?" style={inputStyle} />
              </DrawerField>
              <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12 }}>
                <DrawerField label="Price (₱) *">
                  <input type="number" min="0" step="0.01" value={form.price} onChange={(e) => setForm((p) => ({ ...p, price: e.target.value }))} placeholder="0.00" style={inputStyle} />
                </DrawerField>
                <DrawerField label="Capacity *">
                  <input type="number" min="1" value={form.capacity} onChange={(e) => setForm((p) => ({ ...p, capacity: e.target.value }))} placeholder="100" style={inputStyle} />
                </DrawerField>
              </div>
            </div>

            <button
              onClick={handleSave}
              disabled={saving}
              style={{ width: "100%", marginTop: 20, padding: "14px", borderRadius: 14, border: "none", background: saving ? "#94a3b8" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: "#fff", fontSize: 14, fontWeight: 800, cursor: saving ? "wait" : "pointer", fontFamily: "inherit" }}
            >
              {saving ? "Saving…" : editing ? "Save Changes" : "Add Tier"}
            </button>
          </div>
        </div>
      )}
    </div>
  );
}

function TicketTierCard({ tier, onEdit }: { tier: ticketsApi.TicketType; onEdit: () => void }) {
  const available = Math.max(0, tier.capacity - tier.sold_count);
  const pct = tier.capacity > 0 ? (tier.sold_count / tier.capacity) * 100 : 0;

  return (
    <div style={{ background: "#fff", borderRadius: 18, padding: 18, boxShadow: "0 4px 20px rgba(0,0,0,0.07)" }}>
      <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", marginBottom: 10 }}>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a" }}>{tier.name}</div>
          {tier.description && <div style={{ fontSize: 12, color: "#64748b", marginTop: 2 }}>{tier.description}</div>}
        </div>
        <button onClick={onEdit} style={{ padding: "6px 12px", borderRadius: 8, border: "1.5px solid #e2e8f0", background: "#fff", color: "#475569", fontSize: 11, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", flexShrink: 0 }}>
          <i className="fa-solid fa-pen" style={{ marginRight: 4, fontSize: 10 }} />
          Edit
        </button>
      </div>

      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr 1fr", gap: 8, marginBottom: 12 }}>
        <div style={{ textAlign: "center", background: "#f8fafc", borderRadius: 10, padding: "8px 4px" }}>
          <div style={{ fontSize: 16, fontWeight: 900, color: "#0f172a" }}>₱{tier.price}</div>
          <div style={{ fontSize: 10, color: "#94a3b8", fontWeight: 600 }}>PRICE</div>
        </div>
        <div style={{ textAlign: "center", background: "#f8fafc", borderRadius: 10, padding: "8px 4px" }}>
          <div style={{ fontSize: 16, fontWeight: 900, color: ORANGE }}>{tier.sold_count}</div>
          <div style={{ fontSize: 10, color: "#94a3b8", fontWeight: 600 }}>SOLD</div>
        </div>
        <div style={{ textAlign: "center", background: "#f8fafc", borderRadius: 10, padding: "8px 4px" }}>
          <div style={{ fontSize: 16, fontWeight: 900, color: available === 0 ? "#dc2626" : GREEN }}>{available}</div>
          <div style={{ fontSize: 10, color: "#94a3b8", fontWeight: 600 }}>LEFT</div>
        </div>
      </div>

      <div style={{ height: 4, borderRadius: 2, background: "#f1f5f9", overflow: "hidden" }}>
        <div style={{ height: "100%", width: `${pct}%`, background: pct >= 90 ? "#dc2626" : pct >= 70 ? ORANGE : GREEN, borderRadius: 2, transition: "width 0.3s" }} />
      </div>
      <div style={{ fontSize: 10, color: "#94a3b8", marginTop: 4, textAlign: "right" }}>
        {tier.sold_count} / {tier.capacity} sold
      </div>
    </div>
  );
}

function DrawerField({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div>
      <label style={{ fontSize: 11, fontWeight: 700, color: "#475569", display: "block", marginBottom: 5, textTransform: "uppercase", letterSpacing: 0.4 }}>{label}</label>
      {children}
    </div>
  );
}

const inputStyle: React.CSSProperties = {
  width: "100%",
  padding: "11px 13px",
  borderRadius: 10,
  border: "1.5px solid #e2e8f0",
  fontSize: 13,
  fontFamily: "'Plus Jakarta Sans', sans-serif",
  color: "#0f172a",
  outline: "none",
  boxSizing: "border-box",
};
