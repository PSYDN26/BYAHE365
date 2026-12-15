import { useState, useEffect } from "react";
import { useNavigate } from "../lib/router";
import { getMerchantRestaurant, saveMerchantRestaurant, Restaurant } from "../lib/foodApi";
import AddressSelector, { AddressSelection } from "../components/AddressSelector";
import { getAddressDetail } from "../lib/addressApi";

const GREEN = "#0F5C4D";

const CATEGORIES = ["fastfood", "cafe", "casual", "bbq", "seafood", "pizza", "other"];
const DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"];
const DAY_LABELS: Record<string, string> = { mon: "Monday", tue: "Tuesday", wed: "Wednesday", thu: "Thursday", fri: "Friday", sat: "Saturday", sun: "Sunday" };

const DEFAULT_HOURS = DAYS.reduce((acc, d) => {
  acc[d] = { open: "08:00", close: "22:00" };
  return acc;
}, {} as Record<string, { open: string; close: string } | null>);

type HourMap = Record<string, { open: string; close: string } | null>;

const EMPTY_ADDR: AddressSelection = { region: null, province: null, city: null, barangay: null };

export default function MerchantRestaurantPage() {
  const navigate = useNavigate();
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState(false);

  const [name, setName] = useState("");
  const [description, setDescription] = useState("");
  const [category, setCategory] = useState("casual");
  const [addrSelection, setAddrSelection] = useState<AddressSelection>(EMPTY_ADDR);
  const [streetAddress, setStreetAddress] = useState("");
  const [latitude, setLatitude] = useState("");
  const [longitude, setLongitude] = useState("");
  const [coverUrl, setCoverUrl] = useState("");
  const [logoUrl, setLogoUrl] = useState("");
  const [hours, setHours] = useState<HourMap>(DEFAULT_HOURS);
  const [status, setStatus] = useState<"active" | "inactive">("inactive");
  const [locating, setLocating] = useState(false);

  useEffect(() => {
    getMerchantRestaurant().then(async (r) => {
      if (r.restaurant) {
        const rest = r.restaurant;
        setName(rest.name);
        setDescription(rest.description || "");
        setCategory(rest.category);
        setStreetAddress(rest.street_address || "");
        setLatitude(rest.latitude != null ? String(rest.latitude) : "");
        setLongitude(rest.longitude != null ? String(rest.longitude) : "");
        setCoverUrl(rest.cover_url || "");
        setLogoUrl(rest.logo_url || "");
        setStatus(rest.status === "active" ? "active" : "inactive");
        if (rest.operating_hours && Object.keys(rest.operating_hours).length > 0) {
          setHours(rest.operating_hours);
        }
        // Reverse-resolve PSGC codes into selection objects
        if (rest.barangay_psgc) {
          try {
            const detail = await getAddressDetail(rest.barangay_psgc);
            setAddrSelection({
              region: detail.region,
              province: detail.province,
              city: detail.city,
              barangay: detail.barangay,
            });
          } catch {
            // leave empty — user can re-select
          }
        }
      }
    }).catch(() => {}).finally(() => setLoading(false));
  }, []);

  function handleAddressChange(sel: AddressSelection) {
    setAddrSelection(sel);
    if (sel.barangay) {
      setLatitude(String(sel.barangay.latitude));
      setLongitude(String(sel.barangay.longitude));
    }
  }

  function useMyLocation() {
    if (!navigator.geolocation) { setError("Geolocation is not supported by this browser"); return; }
    setLocating(true);
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setLatitude(String(pos.coords.latitude));
        setLongitude(String(pos.coords.longitude));
        setLocating(false);
      },
      () => {
        setError("Could not get location. Please allow location access and try again.");
        setLocating(false);
      },
      { enableHighAccuracy: true, timeout: 10000 }
    );
  }

  function toggleDay(day: string) {
    setHours((prev) => ({ ...prev, [day]: prev[day] ? null : { open: "08:00", close: "22:00" } }));
  }

  function updateTime(day: string, field: "open" | "close", val: string) {
    setHours((prev) => {
      const cur = prev[day];
      if (!cur) return prev;
      return { ...prev, [day]: { ...cur, [field]: val } };
    });
  }

  async function handleSave() {
    if (!name.trim()) { setError("Restaurant name is required"); return; }
    if (!addrSelection.city) { setError("Please select at least a City / Municipality"); return; }
    setSaving(true);
    setError("");
    setSuccess(false);
    try {
      await saveMerchantRestaurant({
        name: name.trim(),
        description: description.trim(),
        category,
        city_psgc:      addrSelection.city.psgc_code,
        region_psgc:    addrSelection.region?.psgc_code ?? undefined,
        province_psgc:  addrSelection.province?.psgc_code ?? undefined,
        barangay_psgc:  addrSelection.barangay?.psgc_code ?? undefined,
        street_address: streetAddress.trim() || undefined,
        latitude:       parseFloat(latitude) || undefined,
        longitude:      parseFloat(longitude) || undefined,
        cover_url: coverUrl.trim() || undefined,
        logo_url: logoUrl.trim() || undefined,
        operating_hours: hours,
        status,
      } as Partial<Restaurant>);
      setSuccess(true);
      setTimeout(() => setSuccess(false), 3000);
    } catch (e: any) {
      setError(e.message);
    } finally {
      setSaving(false);
    }
  }

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 100 }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "16px 16px 14px", display: "flex", alignItems: "center", gap: 12 }}>
        <button onClick={() => navigate("/merchant")} style={{ width: 36, height: 36, borderRadius: 10, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <i className="fa-solid fa-arrow-left" style={{ color: "#0f172a", fontSize: 14 }} />
        </button>
        <h1 style={{ fontSize: 17, fontWeight: 900, color: "#0f172a", margin: 0 }}>Restaurant Profile</h1>
      </div>

      <div style={{ padding: "16px" }}>
        {loading && <div style={{ textAlign: "center", padding: "48px 0" }}><i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 24, color: GREEN }} /></div>}
        {error && <div style={{ background: "#fef2f2", border: "1px solid #fecaca", borderRadius: 10, padding: "10px 14px", marginBottom: 12, color: "#dc2626", fontSize: 13 }}>{error}</div>}
        {success && <div style={{ background: "#f0fdf4", border: "1px solid #bbf7d0", borderRadius: 10, padding: "10px 14px", marginBottom: 12, color: "#16a34a", fontSize: 13, fontWeight: 700 }}><i className="fa-solid fa-circle-check" style={{ marginRight: 6 }} />Saved successfully!</div>}

        {!loading && (
          <>
            {/* Basic info */}
            <SectionCard title="Basic Info">
              <Label>Restaurant Name *</Label>
              <input value={name} onChange={(e) => setName(e.target.value)} placeholder="e.g. Maria's Kitchen" style={inputStyle} />
              <Label>Description</Label>
              <textarea value={description} onChange={(e) => setDescription(e.target.value)} placeholder="What makes your restaurant special?" rows={3} style={{ ...inputStyle, resize: "none" }} />
              <Label>Category</Label>
              <select value={category} onChange={(e) => setCategory(e.target.value)} style={{ ...inputStyle, background: "#fff" }}>
                {CATEGORIES.map((c) => <option key={c} value={c}>{c.charAt(0).toUpperCase() + c.slice(1)}</option>)}
              </select>
            </SectionCard>

            {/* Location */}
            <SectionCard title="Location">
              <div style={{ marginBottom: 4 }}>
                <div style={{ fontSize: 12, fontWeight: 700, color: "#64748b", marginBottom: 8 }}>
                  Philippine Standard Geographic Code (PSGC) Address <span style={{ color: "#ef4444" }}>*</span>
                  <span style={{ color: "#94a3b8", fontWeight: 400, marginLeft: 4 }}>(city required, others optional)</span>
                </div>
                <AddressSelector
                  key={addrSelection.barangay?.id ?? "empty"}
                  value={addrSelection}
                  onChange={handleAddressChange}
                  required
                />
              </div>
              <Label>Street / House No.</Label>
              <input
                value={streetAddress}
                onChange={(e) => setStreetAddress(e.target.value)}
                placeholder="e.g. 123 Rizal Street"
                style={inputStyle}
              />
              <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 8 }}>
                <div>
                  <Label>Latitude (Pin)</Label>
                  <input
                    type="number"
                    value={latitude}
                    onChange={(e) => setLatitude(e.target.value)}
                    placeholder="e.g. 13.0000000"
                    step="0.0000001"
                    style={inputStyle}
                  />
                </div>
                <div>
                  <Label>Longitude (Pin)</Label>
                  <input
                    type="number"
                    value={longitude}
                    onChange={(e) => setLongitude(e.target.value)}
                    placeholder="e.g. 121.0000000"
                    step="0.0000001"
                    style={inputStyle}
                  />
                </div>
              </div>
              <div style={{ fontSize: 11, color: "#94a3b8", marginTop: -6, marginBottom: 8, display: "flex", alignItems: "center", justifyContent: "space-between" }}>
                <span>
                  <i className="fa-solid fa-circle-info" style={{ marginRight: 4 }} />
                  Coordinates are pre-filled from the selected barangay. Adjust for a precise pin.
                </span>
                <button
                  onClick={useMyLocation}
                  disabled={locating}
                  style={{ background: "none", border: "none", padding: 0, cursor: locating ? "not-allowed" : "pointer", color: locating ? "#94a3b8" : GREEN, fontSize: 11, fontWeight: 700, fontFamily: "inherit", display: "flex", alignItems: "center", gap: 4, flexShrink: 0, marginLeft: 8 }}
                >
                  <i className={`fa-solid ${locating ? "fa-spinner fa-spin" : "fa-location-crosshairs"}`} />
                  {locating ? "Locating..." : "Use my location"}
                </button>
              </div>
            </SectionCard>

            {/* Media */}
            <SectionCard title="Images">
              <Label>Cover Photo URL</Label>
              <input value={coverUrl} onChange={(e) => setCoverUrl(e.target.value)} placeholder="https://..." style={inputStyle} />
              {coverUrl && <img src={coverUrl} alt="cover" onError={(e) => (e.currentTarget.style.display = "none")} style={{ width: "100%", height: 120, objectFit: "cover", borderRadius: 10, marginTop: 6 }} />}
              <Label>Logo URL</Label>
              <input value={logoUrl} onChange={(e) => setLogoUrl(e.target.value)} placeholder="https://..." style={inputStyle} />
            </SectionCard>

            {/* Operating hours */}
            <SectionCard title="Operating Hours">
              {DAYS.map((day) => {
                const slot = hours[day];
                const isOpen = slot !== null && slot !== undefined;
                return (
                  <div key={day} style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: 10 }}>
                    <button
                      onClick={() => toggleDay(day)}
                      style={{ width: 44, height: 26, borderRadius: 13, border: "none", background: isOpen ? GREEN : "#e2e8f0", cursor: "pointer", position: "relative", flexShrink: 0 }}
                    >
                      <div style={{ width: 20, height: 20, borderRadius: "50%", background: "#fff", position: "absolute", top: 3, left: isOpen ? 21 : 3, transition: "left 0.2s" }} />
                    </button>
                    <div style={{ fontSize: 13, fontWeight: 700, color: isOpen ? "#0f172a" : "#94a3b8", width: 80, flexShrink: 0 }}>{DAY_LABELS[day]}</div>
                    {isOpen && slot ? (
                      <div style={{ display: "flex", alignItems: "center", gap: 6, flex: 1 }}>
                        <input type="time" value={slot.open} onChange={(e) => updateTime(day, "open", e.target.value)} style={{ flex: 1, padding: "6px 8px", borderRadius: 8, border: "1.5px solid #e2e8f0", fontSize: 12, fontFamily: "inherit", outline: "none" }} />
                        <span style={{ fontSize: 12, color: "#94a3b8" }}>to</span>
                        <input type="time" value={slot.close} onChange={(e) => updateTime(day, "close", e.target.value)} style={{ flex: 1, padding: "6px 8px", borderRadius: 8, border: "1.5px solid #e2e8f0", fontSize: 12, fontFamily: "inherit", outline: "none" }} />
                      </div>
                    ) : (
                      <span style={{ fontSize: 12, color: "#94a3b8" }}>Closed</span>
                    )}
                  </div>
                );
              })}
            </SectionCard>

            {/* Status */}
            <SectionCard title="Status">
              <div style={{ display: "flex", gap: 10 }}>
                {(["active", "inactive"] as const).map((s) => (
                  <button
                    key={s}
                    onClick={() => setStatus(s)}
                    style={{ flex: 1, padding: "12px 0", borderRadius: 12, border: `2px solid ${status === s ? (s === "active" ? GREEN : "#dc2626") : "#e2e8f0"}`, background: status === s ? (s === "active" ? `${GREEN}10` : "#fef2f2") : "#fff", color: status === s ? (s === "active" ? GREEN : "#dc2626") : "#64748b", fontWeight: 800, fontSize: 13, cursor: "pointer", fontFamily: "inherit" }}
                  >
                    {s.charAt(0).toUpperCase() + s.slice(1)}
                  </button>
                ))}
              </div>
              <div style={{ fontSize: 12, color: "#94a3b8", marginTop: 8 }}>
                Set to <strong>Active</strong> to make your restaurant visible to customers.
              </div>
            </SectionCard>

            <button onClick={handleSave} disabled={saving} style={{ width: "100%", background: saving ? "#94a3b8" : GREEN, color: "#fff", border: "none", borderRadius: 14, padding: "16px", fontWeight: 800, fontSize: 15, cursor: saving ? "not-allowed" : "pointer", fontFamily: "inherit" }}>
              {saving ? "Saving..." : "Save Changes"}
            </button>
          </>
        )}
      </div>
    </div>
  );
}

function SectionCard({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
      <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 14 }}>{title}</div>
      {children}
    </div>
  );
}

function Label({ children }: { children: React.ReactNode }) {
  return <div style={{ fontSize: 12, fontWeight: 700, color: "#64748b", marginBottom: 5, marginTop: 2 }}>{children}</div>;
}

const inputStyle: React.CSSProperties = {
  width: "100%",
  padding: "10px 12px",
  borderRadius: 10,
  border: "1.5px solid #e2e8f0",
  fontSize: 13,
  fontFamily: "'Plus Jakarta Sans', sans-serif",
  marginBottom: 10,
  boxSizing: "border-box",
  outline: "none",
};
