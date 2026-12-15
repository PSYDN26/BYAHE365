import { useState, useEffect } from "react";
import {
  getUserAddresses,
  createSavedAddress,
  updateSavedAddress,
  deleteSavedAddress,
  UserAddresses,
  SavedAddress,
  HomeAddress,
  RecentAddress,
} from "../lib/addressApi";
import AddressSelector, { AddressSelection } from "./AddressSelector";

export interface PickedAddress {
  street: string;
  region_psgc: string;
  province_psgc: string;
  city_psgc: string;
  barangay_psgc: string;
  latitude: number;
  longitude: number;
  notes?: string;
}

interface Props {
  onSelect: (addr: PickedAddress) => void;
  onClose: () => void;
}

const GREEN = "#0F5C4D";
const EMPTY_SEL: AddressSelection = { region: null, province: null, city: null, barangay: null };

type View = "list" | "add" | "edit";

interface FormState {
  label: string;
  street: string;
  notes: string;
  is_default: boolean;
  addrSel: AddressSelection;
}

const EMPTY_FORM: FormState = {
  label: "",
  street: "",
  notes: "",
  is_default: false,
  addrSel: EMPTY_SEL,
};

function useAddresses() {
  const [data, setData] = useState<UserAddresses | null>(null);
  const [loading, setLoading] = useState(true);

  function reload() {
    setLoading(true);
    getUserAddresses()
      .then(setData)
      .catch(() => {})
      .finally(() => setLoading(false));
  }

  useEffect(() => { reload(); }, []);
  return { data, loading, reload };
}

function AddressCard({
  icon,
  label,
  sublabel,
  badge,
  badgeColor,
  canAutofill = true,
  onSelect,
  onEdit,
  onDelete,
}: {
  icon: string;
  label: string;
  sublabel: string;
  badge?: string;
  badgeColor?: string;
  canAutofill?: boolean;
  onSelect?: () => void;
  onEdit?: () => void;
  onDelete?: () => void;
}) {
  return (
    <div
      style={{
        display: "flex", alignItems: "flex-start", gap: 12,
        padding: "13px 16px", background: "#fff",
        border: "1.5px solid #e2e8f0", borderRadius: 14, marginBottom: 8,
      }}
    >
      <div style={{ width: 38, height: 38, borderRadius: 10, background: `${GREEN}12`, flexShrink: 0, display: "flex", alignItems: "center", justifyContent: "center" }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 16, color: GREEN }} />
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 6, marginBottom: 2 }}>
          <span style={{ fontSize: 13, fontWeight: 800, color: "#0f172a" }}>{label}</span>
          {badge && (
            <span style={{ fontSize: 9, fontWeight: 800, padding: "2px 6px", borderRadius: 4, background: (badgeColor ?? GREEN) + "18", color: badgeColor ?? GREEN, textTransform: "uppercase", letterSpacing: 0.5 }}>
              {badge}
            </span>
          )}
        </div>
        <div style={{ fontSize: 12, color: "#64748b", lineHeight: 1.5, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{sublabel}</div>
        {!canAutofill && (
          <div style={{ fontSize: 10, color: "#94a3b8", marginTop: 3 }}>
            <i className="fa-solid fa-circle-info" style={{ marginRight: 3 }} />
            No PSGC codes -- cannot auto-fill delivery form
          </div>
        )}
      </div>
      <div style={{ display: "flex", gap: 6, flexShrink: 0, alignItems: "center" }}>
        {onEdit && (
          <button
            onClick={onEdit}
            style={{ width: 30, height: 30, borderRadius: 8, border: "1px solid #e2e8f0", background: "#f8fafc", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
          >
            <i className="fa-solid fa-pen" style={{ fontSize: 11, color: "#64748b" }} />
          </button>
        )}
        {onDelete && (
          <button
            onClick={onDelete}
            style={{ width: 30, height: 30, borderRadius: 8, border: "1px solid #fecaca", background: "#fef2f2", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
          >
            <i className="fa-solid fa-trash" style={{ fontSize: 11, color: "#dc2626" }} />
          </button>
        )}
        {onSelect && canAutofill && (
          <button
            onClick={onSelect}
            style={{ padding: "7px 14px", borderRadius: 9, border: "none", background: GREEN, color: "#fff", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}
          >
            Use
          </button>
        )}
      </div>
    </div>
  );
}

function AddressForm({
  initial,
  onSave,
  onCancel,
  saving,
  error,
}: {
  initial: FormState;
  onSave: (f: FormState) => void;
  onCancel: () => void;
  saving: boolean;
  error: string;
}) {
  const [form, setForm] = useState<FormState>(initial);

  function set(key: keyof FormState, val: string | boolean | AddressSelection) {
    setForm((prev) => ({ ...prev, [key]: val }));
  }

  function handleAddrChange(sel: AddressSelection) {
    setForm((prev) => ({ ...prev, addrSel: sel }));
  }

  const inputStyle: React.CSSProperties = {
    width: "100%", padding: "10px 12px", borderRadius: 10,
    border: "1.5px solid #e2e8f0", fontSize: 13, fontFamily: "inherit",
    outline: "none", boxSizing: "border-box",
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
      <div>
        <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 6 }}>
          Label <span style={{ color: "#ef4444" }}>*</span>
        </label>
        <input
          placeholder="e.g. Home, Office, Mom's House"
          value={form.label}
          onChange={(e) => set("label", e.target.value)}
          style={inputStyle}
        />
      </div>

      <div>
        <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 6 }}>
          Address (PSGC) <span style={{ color: "#ef4444" }}>*</span>
        </label>
        <AddressSelector value={form.addrSel} onChange={handleAddrChange} required />
      </div>

      <div>
        <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 6 }}>
          Street / House No. <span style={{ color: "#ef4444" }}>*</span>
        </label>
        <input
          placeholder="e.g. 123 Rizal St., Unit 4B"
          value={form.street}
          onChange={(e) => set("street", e.target.value)}
          style={inputStyle}
        />
      </div>

      <div>
        <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 6 }}>
          Delivery Notes <span style={{ fontSize: 11, fontWeight: 400, color: "#94a3b8" }}>(optional)</span>
        </label>
        <input
          placeholder="e.g. Blue gate, ring twice"
          value={form.notes}
          onChange={(e) => set("notes", e.target.value)}
          style={inputStyle}
        />
      </div>

      <label style={{ display: "flex", alignItems: "center", gap: 10, cursor: "pointer" }}>
        <div
          onClick={() => set("is_default", !form.is_default)}
          style={{
            width: 20, height: 20, borderRadius: 5, border: `2px solid ${form.is_default ? GREEN : "#cbd5e1"}`,
            background: form.is_default ? GREEN : "#fff",
            display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
          }}
        >
          {form.is_default && <i className="fa-solid fa-check" style={{ fontSize: 10, color: "#fff" }} />}
        </div>
        <span style={{ fontSize: 13, fontWeight: 600, color: "#374151" }}>Set as default address</span>
      </label>

      {error && (
        <div style={{ background: "#fef2f2", borderRadius: 10, padding: "10px 14px", fontSize: 12, color: "#dc2626", fontWeight: 600 }}>
          {error}
        </div>
      )}

      <div style={{ display: "flex", gap: 10 }}>
        <button
          onClick={onCancel}
          style={{ flex: 1, padding: "13px", borderRadius: 12, border: "1.5px solid #e2e8f0", background: "#fff", fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", color: "#64748b" }}
        >
          Cancel
        </button>
        <button
          onClick={() => onSave(form)}
          disabled={saving}
          style={{ flex: 2, padding: "13px", borderRadius: 12, border: "none", background: saving ? "#e2e8f0" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: saving ? "#94a3b8" : "#fff", fontSize: 13, fontWeight: 800, cursor: saving ? "not-allowed" : "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 7 }}
        >
          {saving && <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 12 }} />}
          Save Address
        </button>
      </div>
    </div>
  );
}

export default function AddressPicker({ onSelect, onClose }: Props) {
  const { data, loading, reload } = useAddresses();
  const [view, setView] = useState<View>("list");
  const [editTarget, setEditTarget] = useState<SavedAddress | null>(null);
  const [saving, setSaving] = useState(false);
  const [formError, setFormError] = useState("");
  const [deletingId, setDeletingId] = useState<string | null>(null);

  function pickHome(home: HomeAddress) {
    if (!home.can_autofill || !home.barangay_psgc || !home.city_psgc) return;
    onSelect({
      street: home.street,
      region_psgc: home.region_psgc!,
      province_psgc: home.province_psgc!,
      city_psgc: home.city_psgc,
      barangay_psgc: home.barangay_psgc,
      latitude: 0,
      longitude: 0,
    });
    onClose();
  }

  function pickSaved(addr: SavedAddress) {
    onSelect({
      street: addr.street,
      region_psgc: addr.region_psgc,
      province_psgc: addr.province_psgc,
      city_psgc: addr.city_psgc,
      barangay_psgc: addr.barangay_psgc,
      latitude: addr.latitude ?? 0,
      longitude: addr.longitude ?? 0,
      notes: addr.notes ?? undefined,
    });
    onClose();
  }

  function pickRecent(addr: RecentAddress) {
    onSelect({
      street: addr.street,
      region_psgc: addr.region_psgc,
      province_psgc: addr.province_psgc,
      city_psgc: addr.city_psgc,
      barangay_psgc: addr.barangay_psgc,
      latitude: addr.latitude,
      longitude: addr.longitude,
      notes: addr.notes,
    });
    onClose();
  }

  function startEdit(addr: SavedAddress) {
    setEditTarget(addr);
    setFormError("");
    setView("edit");
  }

  function startAdd() {
    setEditTarget(null);
    setFormError("");
    setView("add");
  }

  async function handleSave(form: FormState) {
    if (!form.label.trim()) { setFormError("Label is required"); return; }
    if (!form.street.trim()) { setFormError("Street address is required"); return; }
    if (!form.addrSel.barangay || !form.addrSel.city || !form.addrSel.province || !form.addrSel.region) {
      setFormError("Please select all 4 address levels"); return;
    }
    setSaving(true);
    setFormError("");
    try {
      const payload = {
        label: form.label,
        street: form.street,
        region_psgc: form.addrSel.region!.psgc_code,
        province_psgc: form.addrSel.province!.psgc_code,
        city_psgc: form.addrSel.city!.psgc_code,
        barangay_psgc: form.addrSel.barangay!.psgc_code,
        latitude: form.addrSel.barangay!.latitude,
        longitude: form.addrSel.barangay!.longitude,
        notes: form.notes || undefined,
        is_default: form.is_default,
      };
      if (view === "edit" && editTarget) {
        await updateSavedAddress({ id: editTarget.id, ...payload });
      } else {
        await createSavedAddress(payload);
      }
      reload();
      setView("list");
    } catch (e: unknown) {
      setFormError(e instanceof Error ? e.message : "Failed to save address");
    } finally {
      setSaving(false);
    }
  }

  async function handleDelete(id: string) {
    setDeletingId(id);
    try {
      await deleteSavedAddress(id);
      reload();
    } catch {
      // silent
    } finally {
      setDeletingId(null);
    }
  }

  const editInitial: FormState = editTarget
    ? {
        label: editTarget.label,
        street: editTarget.street,
        notes: editTarget.notes ?? "",
        is_default: editTarget.is_default,
        addrSel: EMPTY_SEL,
      }
    : EMPTY_FORM;

  return (
    <div
      style={{ position: "fixed", inset: 0, zIndex: 200, background: "rgba(0,0,0,0.5)", backdropFilter: "blur(4px)", display: "flex", alignItems: "flex-end", justifyContent: "center" }}
      onClick={onClose}
    >
      <div
        style={{ width: "100%", maxWidth: 480, background: "#f8fafc", borderRadius: "24px 24px 0 0", maxHeight: "90vh", display: "flex", flexDirection: "column", overflow: "hidden" }}
        onClick={(e) => e.stopPropagation()}
      >
        {/* Handle bar */}
        <div style={{ display: "flex", justifyContent: "center", padding: "12px 0 0" }}>
          <div style={{ width: 40, height: 4, borderRadius: 2, background: "#cbd5e1" }} />
        </div>

        {/* Header */}
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", padding: "12px 20px 4px" }}>
          <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
            {view !== "list" && (
              <button
                onClick={() => setView("list")}
                style={{ width: 32, height: 32, borderRadius: 9, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
              >
                <i className="fa-solid fa-arrow-left" style={{ fontSize: 12, color: "#475569" }} />
              </button>
            )}
            <div style={{ fontSize: 16, fontWeight: 900, color: "#0f172a" }}>
              {view === "list" ? "Select Delivery Address" : view === "add" ? "Add New Address" : "Edit Address"}
            </div>
          </div>
          <button
            onClick={onClose}
            style={{ width: 32, height: 32, borderRadius: 9, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
          >
            <i className="fa-solid fa-xmark" style={{ fontSize: 13, color: "#64748b" }} />
          </button>
        </div>

        {/* Scrollable body */}
        <div style={{ flex: 1, overflowY: "auto", padding: "12px 20px 40px" }}>
          {(view === "add" || view === "edit") && (
            <AddressForm
              initial={editInitial}
              onSave={handleSave}
              onCancel={() => setView("list")}
              saving={saving}
              error={formError}
            />
          )}

          {view === "list" && (
            <>
              {loading && (
                <div style={{ display: "flex", alignItems: "center", justifyContent: "center", height: 120, color: "#94a3b8", fontSize: 13 }}>
                  <i className="fa-solid fa-circle-notch fa-spin" style={{ marginRight: 8 }} />
                  Loading addresses...
                </div>
              )}

              {!loading && data && (
                <>
                  {/* Home */}
                  {data.home && (
                    <div style={{ marginBottom: 16 }}>
                      <SectionLabel icon="fa-house">Home Address</SectionLabel>
                      <AddressCard
                        icon="fa-house"
                        label={data.home.street}
                        sublabel={[data.home.barangay_psgc, data.home.city_psgc].filter(Boolean).join(" - ") || "No PSGC on file"}
                        badge="KYC"
                        badgeColor="#7c3aed"
                        canAutofill={data.home.can_autofill}
                        onSelect={() => data.home && pickHome(data.home)}
                      />
                    </div>
                  )}

                  {/* Saved */}
                  <div style={{ marginBottom: 16 }}>
                    <SectionLabel icon="fa-bookmark">Saved Addresses</SectionLabel>
                    {data.saved.length === 0 && (
                      <div style={{ fontSize: 13, color: "#94a3b8", padding: "8px 0" }}>No saved addresses yet.</div>
                    )}
                    {data.saved.map((addr) => (
                      <AddressCard
                        key={addr.id}
                        icon={labelIcon(addr.label)}
                        label={addr.label}
                        sublabel={addr.street}
                        badge={addr.is_default ? "Default" : undefined}
                        badgeColor={GREEN}
                        onSelect={() => pickSaved(addr)}
                        onEdit={() => startEdit(addr)}
                        onDelete={deletingId === addr.id ? undefined : () => handleDelete(addr.id)}
                      />
                    ))}
                  </div>

                  {/* Recent */}
                  {data.recent.length > 0 && (
                    <div style={{ marginBottom: 16 }}>
                      <SectionLabel icon="fa-clock-rotate-left">Recently Used</SectionLabel>
                      {data.recent.map((addr) => (
                        <AddressCard
                          key={addr.order_id}
                          icon="fa-location-dot"
                          label={addr.street}
                          sublabel={formatDate(addr.used_at)}
                          onSelect={() => pickRecent(addr)}
                        />
                      ))}
                    </div>
                  )}
                </>
              )}

              {/* Add new */}
              <button
                onClick={startAdd}
                style={{ width: "100%", padding: "14px", borderRadius: 14, border: `1.5px dashed ${GREEN}`, background: `${GREEN}08`, color: GREEN, fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 8 }}
              >
                <i className="fa-solid fa-plus" style={{ fontSize: 12 }} />
                Add New Address
              </button>
            </>
          )}
        </div>
      </div>
    </div>
  );
}

function SectionLabel({ icon, children }: { icon: string; children: React.ReactNode }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 6, marginBottom: 8 }}>
      <i className={`fa-solid ${icon}`} style={{ fontSize: 10, color: "#94a3b8" }} />
      <span style={{ fontSize: 10, fontWeight: 800, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1 }}>{children}</span>
    </div>
  );
}

function labelIcon(label: string): string {
  const l = label.toLowerCase();
  if (l.includes("home")) return "fa-house";
  if (l.includes("office") || l.includes("work")) return "fa-building";
  if (l.includes("school")) return "fa-school";
  return "fa-location-dot";
}

function formatDate(iso: string): string {
  try {
    return new Date(iso).toLocaleDateString("en-PH", { month: "short", day: "numeric", year: "numeric" });
  } catch {
    return iso;
  }
}
