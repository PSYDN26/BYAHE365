import { useState, useEffect } from "react";
import { useNavigate, useRouter } from "../lib/router";
import * as ticketsApi from "../lib/ticketsApi";
import AddressSelector, { AddressSelection } from "../components/AddressSelector";
import { getAddressDetail } from "../lib/addressApi";

const GREEN = "#0F5C4D";

const CATEGORIES = ["general", "music", "sports", "arts", "food", "tech", "community", "charity", "other"];

const EMPTY_ADDR: AddressSelection = { region: null, province: null, city: null, barangay: null };

export default function OrganizerEventEditorPage() {
  const { path } = useRouter();
  const navigate = useNavigate();

  // Extract event ID from path: /organizer/events/:id/edit or /organizer/events/new
  const parts = path.split("/");
  const isNew = parts[3] === "new" || !parts[3];
  const eventId = isNew ? undefined : parts[3];

  const [form, setForm] = useState({
    title: "",
    description: "",
    date: "",
    end_date: "",
    venue: "",
    category: "general",
    cover_url: "",
  });
  const [addrSelection, setAddrSelection] = useState<AddressSelection>(EMPTY_ADDR);
  const [latitude, setLatitude] = useState("");
  const [longitude, setLongitude] = useState("");
  const [loading, setLoading] = useState(!isNew);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    if (!eventId) return;
    ticketsApi.getOrganizerEvents()
      .then(async ({ events }) => {
        const ev = events.find((e) => e.id === eventId);
        if (ev) {
          setForm({
            title: ev.title,
            description: ev.description,
            date: ev.date ? ev.date.slice(0, 16) : "",
            end_date: ev.end_date ? ev.end_date.slice(0, 16) : "",
            venue: ev.venue,
            category: ev.category,
            cover_url: ev.cover_url ?? "",
          });
          setLatitude(String(ev.latitude || ""));
          setLongitude(String(ev.longitude || ""));
          // Reverse-resolve PSGC codes
          const code = ev.barangay_psgc ?? ev.city_psgc;
          if (code) {
            try {
              const detail = await getAddressDetail(code);
              setAddrSelection({
                region: detail.region,
                province: detail.province,
                city: detail.city,
                barangay: detail.barangay,
              });
            } catch {
              // leave empty
            }
          }
        }
      })
      .catch(() => setError("Failed to load event"))
      .finally(() => setLoading(false));
  }, [eventId]);

  function set(field: string, value: string) {
    setForm((prev) => ({ ...prev, [field]: value }));
  }

  function handleAddressChange(sel: AddressSelection) {
    setAddrSelection(sel);
    if (sel.barangay) {
      setLatitude(String(sel.barangay.latitude));
      setLongitude(String(sel.barangay.longitude));
    }
  }

  async function handleSave(publishAfter = false) {
    if (!form.title.trim() || !form.date) {
      setError("Title and date are required");
      return;
    }
    if (!addrSelection.city || !addrSelection.province || !addrSelection.region) {
      setError("Please select at least region, province, and city for the event location");
      return;
    }
    setError("");
    setSaving(true);
    try {
      const payload: Partial<ticketsApi.TicketEvent> & { id?: string } = {
        ...form,
        end_date: form.end_date || null,
        cover_url: form.cover_url || null,
        region_psgc:   addrSelection.region.psgc_code,
        province_psgc: addrSelection.province.psgc_code,
        city_psgc:     addrSelection.city.psgc_code,
        barangay_psgc: addrSelection.barangay?.psgc_code ?? null,
        latitude:      parseFloat(latitude) || 0,
        longitude:     parseFloat(longitude) || 0,
        ...(eventId ? { id: eventId } : {}),
      };
      const { event: saved } = await ticketsApi.saveEvent(payload);
      if (publishAfter && saved.status !== "published") {
        await ticketsApi.setEventStatus(saved.id, "publish");
      }
      navigate(`/organizer/events/${saved.id}/tickets`);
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
      <div style={{ background: "#fff", borderBottom: "1px solid #e2e8f0", padding: "16px 16px 16px", display: "flex", alignItems: "center", gap: 12 }}>
        <button
          onClick={() => navigate("/organizer/events")}
          style={{ width: 36, height: 36, borderRadius: 10, border: "1.5px solid #e2e8f0", background: "#fff", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
        >
          <i className="fa-solid fa-arrow-left" style={{ fontSize: 14, color: "#475569" }} />
        </button>
        <div>
          <h1 style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", margin: 0 }}>
            {isNew ? "New Event" : "Edit Event"}
          </h1>
          <p style={{ fontSize: 12, color: "#64748b", margin: 0 }}>Fill in the details below</p>
        </div>
      </div>

      <div style={{ padding: "16px" }}>
        {error && (
          <div style={{ background: "#fee2e2", border: "1.5px solid #fca5a5", borderRadius: 14, padding: 14, marginBottom: 16, fontSize: 13, color: "#dc2626", fontWeight: 700 }}>
            <i className="fa-solid fa-circle-exclamation" style={{ marginRight: 6 }} />
            {error}
          </div>
        )}

        <div style={{ background: "#fff", borderRadius: 18, padding: 20, boxShadow: "0 4px 20px rgba(0,0,0,0.07)", display: "flex", flexDirection: "column", gap: 16 }}>
          <Field label="Event Title *">
            <input value={form.title} onChange={(e) => set("title", e.target.value)} placeholder="e.g. Cebu Summer Music Festival" style={inputStyle} />
          </Field>

          <Field label="Description">
            <textarea value={form.description} onChange={(e) => set("description", e.target.value)} placeholder="What's this event about?" rows={3} style={{ ...inputStyle, resize: "vertical" }} />
          </Field>

          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12 }}>
            <Field label="Start Date & Time *">
              <input type="datetime-local" value={form.date} onChange={(e) => set("date", e.target.value)} style={inputStyle} />
            </Field>
            <Field label="End Date & Time">
              <input type="datetime-local" value={form.end_date} onChange={(e) => set("end_date", e.target.value)} style={inputStyle} />
            </Field>
          </div>

          <Field label="Venue Name">
            <input value={form.venue} onChange={(e) => set("venue", e.target.value)} placeholder="e.g. SM Seaside Cebu" style={inputStyle} />
          </Field>

          <Field label="Event Location *">
            <AddressSelector
              value={addrSelection}
              onChange={handleAddressChange}
              required
            />
            <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 8, marginTop: 4 }}>
              <div>
                <label style={{ fontSize: 11, fontWeight: 700, color: "#64748b", display: "block", marginBottom: 4 }}>Latitude</label>
                <input
                  type="number"
                  value={latitude}
                  onChange={(e) => setLatitude(e.target.value)}
                  placeholder="e.g. 13.0000000"
                  step="0.0000001"
                  style={{ ...inputStyle, marginBottom: 0 }}
                />
              </div>
              <div>
                <label style={{ fontSize: 11, fontWeight: 700, color: "#64748b", display: "block", marginBottom: 4 }}>Longitude</label>
                <input
                  type="number"
                  value={longitude}
                  onChange={(e) => setLongitude(e.target.value)}
                  placeholder="e.g. 121.0000000"
                  step="0.0000001"
                  style={{ ...inputStyle, marginBottom: 0 }}
                />
              </div>
            </div>
            <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 6 }}>
              <i className="fa-solid fa-circle-info" style={{ marginRight: 4 }} />
              Coordinates are pre-filled from the selected barangay. Adjust for a precise venue pin.
            </div>
          </Field>

          <Field label="Category">
            <select value={form.category} onChange={(e) => set("category", e.target.value)} style={inputStyle}>
              {CATEGORIES.map((c) => <option key={c} value={c}>{c.charAt(0).toUpperCase() + c.slice(1)}</option>)}
            </select>
          </Field>

          <Field label="Cover Image URL">
            <input value={form.cover_url} onChange={(e) => set("cover_url", e.target.value)} placeholder="https://..." style={inputStyle} />
            {form.cover_url && (
              <div style={{ marginTop: 8, borderRadius: 10, overflow: "hidden", height: 80 }}>
                <img src={form.cover_url} alt="Preview" style={{ width: "100%", height: "100%", objectFit: "cover" }} onError={(e) => (e.currentTarget.style.display = "none")} />
              </div>
            )}
          </Field>
        </div>
      </div>

      {/* Sticky action bar */}
      <div style={{ position: "fixed", bottom: 0, left: 0, right: 0, background: "#fff", borderTop: "1px solid #e2e8f0", padding: "12px 16px", display: "flex", gap: 10, zIndex: 50 }}>
        <button
          onClick={() => handleSave(false)}
          disabled={saving}
          style={{
            flex: 1, padding: "13px", borderRadius: 14, border: `1.5px solid ${GREEN}30`,
            background: `${GREEN}08`, color: GREEN, fontSize: 14, fontWeight: 800,
            cursor: saving ? "wait" : "pointer", fontFamily: "inherit", opacity: saving ? 0.7 : 1,
          }}
        >
          {saving ? "Saving…" : "Save Draft"}
        </button>
        <button
          onClick={() => handleSave(true)}
          disabled={saving}
          style={{
            flex: 2, padding: "13px", borderRadius: 14, border: "none",
            background: saving ? "#94a3b8" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`,
            color: "#fff", fontSize: 14, fontWeight: 800,
            cursor: saving ? "wait" : "pointer", fontFamily: "inherit",
            boxShadow: saving ? "none" : `0 4px 16px ${GREEN}40`,
          }}
        >
          {saving ? "Saving…" : isNew ? "Save & Add Tickets" : "Save Changes"}
        </button>
      </div>
    </div>
  );
}

function Field({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div>
      <label style={{ fontSize: 12, fontWeight: 700, color: "#475569", display: "block", marginBottom: 6, textTransform: "uppercase", letterSpacing: 0.4 }}>
        {label}
      </label>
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
  background: "#fff",
};
