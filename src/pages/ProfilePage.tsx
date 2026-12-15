import { useState, useEffect, useRef } from "react";
import { useNavigate } from "../lib/router";
import { useAuth } from "../lib/AuthContext";
import { getUserInitials, getToken } from "../lib/auth";
import { submitKyc, uploadKycDocument, PartnerApplication } from "../lib/api";
import AddressSelector, { AddressSelection } from "../components/AddressSelector";
import {
  getUserAddresses, createSavedAddress, updateSavedAddress, deleteSavedAddress,
  UserAddresses, SavedAddress,
} from "../lib/addressApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

// ── Partner role catalogue ─────────────────────────────────────────────────

interface RoleField {
  key: string;
  label: string;
  placeholder: string;
  type?: "text" | "tel" | "email" | "textarea" | "address_selector";
  required: boolean;
}

interface PartnerRole {
  role: string;
  label: string;
  icon: string;
  desc: string;
  fields: RoleField[];
}

const PARTNER_ROLES: PartnerRole[] = [
  {
    role: "merchant",
    label: "Merchant",
    icon: "fa-store",
    desc: "Sell goods or food",
    fields: [
      { key: "business_name", label: "Business Name", placeholder: "e.g. Maria's Karinderya", required: true },
      { key: "bir_tin", label: "BIR TIN", placeholder: "000-000-000-000", required: true },
      { key: "dti_number", label: "DTI / SEC Registration No.", placeholder: "Optional", required: false },
      { key: "address", label: "Business Address", placeholder: "", type: "address_selector" as const, required: true },
      { key: "contact", label: "Contact Number", placeholder: "+63 9XX XXX XXXX", type: "tel", required: true },
    ],
  },
  {
    role: "delivery_rider",
    label: "Delivery Rider",
    icon: "fa-motorcycle",
    desc: "Deliver food & parcels",
    fields: [
      { key: "full_name", label: "Full Legal Name", placeholder: "As on valid ID", required: true },
      { key: "plate_number", label: "Motorcycle Plate No.", placeholder: "e.g. ABC 1234", required: true },
      { key: "license_number", label: "Driver's License No.", placeholder: "LXXXX-XXXXXXXX-XX", required: true },
      { key: "contact", label: "Contact Number", placeholder: "+63 9XX XXX XXXX", type: "tel", required: true },
    ],
  },
  {
    role: "tnvs_driver",
    label: "TNVS Driver",
    icon: "fa-car",
    desc: "Provide ride-hailing",
    fields: [
      { key: "full_name", label: "Full Legal Name", placeholder: "As on valid ID", required: true },
      { key: "ltfrb_accreditation", label: "LTFRB Accreditation No.", placeholder: "From LTFRB certificate", required: true },
      { key: "plate_number", label: "Vehicle Plate No.", placeholder: "e.g. ABC 1234", required: true },
      { key: "license_number", label: "Driver's License No.", placeholder: "LXXXX-XXXXXXXX-XX", required: true },
      { key: "contact", label: "Contact Number", placeholder: "+63 9XX XXX XXXX", type: "tel", required: true },
    ],
  },
  {
    role: "errand_runner",
    label: "Errand Runner",
    icon: "fa-person-running",
    desc: "Run errands for customers",
    fields: [
      { key: "full_name", label: "Full Legal Name", placeholder: "As on valid ID", required: true },
      { key: "barangay", label: "Home Barangay", placeholder: "", type: "address_selector" as const, required: true },
      { key: "contact", label: "Contact Number", placeholder: "+63 9XX XXX XXXX", type: "tel", required: true },
      { key: "about", label: "Short Bio", placeholder: "Tell us a bit about yourself…", type: "textarea", required: false },
    ],
  },
  {
    role: "car_rental_provider",
    label: "Car Rental",
    icon: "fa-car-rear",
    desc: "Rent out vehicles",
    fields: [
      { key: "business_name", label: "Rental Business Name", placeholder: "e.g. Mindoro Car Rentals", required: true },
      { key: "fleet_size", label: "No. of Vehicles", placeholder: "e.g. 3", required: true },
      { key: "bir_tin", label: "BIR TIN", placeholder: "000-000-000-000", required: true },
      { key: "contact", label: "Contact Number", placeholder: "+63 9XX XXX XXXX", type: "tel", required: true },
    ],
  },
  {
    role: "event_organizer",
    label: "Event Organizer",
    icon: "fa-calendar-check",
    desc: "Create & manage events",
    fields: [
      { key: "organizer_name", label: "Organizer / Company Name", placeholder: "e.g. Mindoro Fiesta Productions", required: true },
      { key: "experience", label: "Events Organized (count)", placeholder: "e.g. 12", required: false },
      { key: "contact", label: "Contact Number", placeholder: "+63 9XX XXX XXXX", type: "tel", required: true },
      { key: "social_page", label: "Facebook Page / Website", placeholder: "https://…", required: false },
    ],
  },
  {
    role: "tour_operator",
    label: "Tour Operator",
    icon: "fa-map-location-dot",
    desc: "Operate tour packages",
    fields: [
      { key: "company_name", label: "Company / Agency Name", placeholder: "e.g. Mindoro Island Tours", required: true },
      { key: "dot_accreditation", label: "DOT Accreditation No.", placeholder: "If available", required: false },
      { key: "bir_tin", label: "BIR TIN", placeholder: "000-000-000-000", required: true },
      { key: "contact", label: "Contact Number", placeholder: "+63 9XX XXX XXXX", type: "tel", required: true },
    ],
  },
  {
    role: "activity_provider",
    label: "Activity Provider",
    icon: "fa-person-hiking",
    desc: "Provide experiences",
    fields: [
      { key: "activity_type", label: "Type of Activity", placeholder: "e.g. Scuba Diving, ATV, Island Hopping", required: true },
      { key: "business_name", label: "Business Name", placeholder: "e.g. Coral Dive Center", required: true },
      { key: "location", label: "Activity Location", placeholder: "", type: "address_selector" as const, required: true },
      { key: "contact", label: "Contact Number", placeholder: "+63 9XX XXX XXXX", type: "tel", required: true },
    ],
  },
];

const ROLE_LABEL: Record<string, string> = {
  customer: "Customer",
  merchant: "Merchant",
  delivery_rider: "Delivery Rider",
  tnvs_driver: "TNVS Driver",
  errand_runner: "Errand Runner",
  car_rental_provider: "Car Rental",
  event_organizer: "Event Organizer",
  tour_operator: "Tour Operator",
  activity_provider: "Activity Provider",
  lgu_partner: "LGU Partner",
  customer_service: "Customer Service",
  admin_executive: "Admin Executive",
  admin_manager: "Admin Manager",
  super_admin: "Super Admin",
};

const ROLE_ICON: Record<string, string> = {
  customer: "fa-user",
  merchant: "fa-store",
  delivery_rider: "fa-motorcycle",
  tnvs_driver: "fa-car",
  errand_runner: "fa-person-running",
  car_rental_provider: "fa-car-rear",
  event_organizer: "fa-calendar-check",
  tour_operator: "fa-map-location-dot",
  activity_provider: "fa-person-hiking",
  lgu_partner: "fa-building-columns",
  customer_service: "fa-headset",
  admin_executive: "fa-user-tie",
  admin_manager: "fa-users-gear",
  super_admin: "fa-shield-halved",
};

// ── Page ───────────────────────────────────────────────────────────────────

export default function ProfilePage() {
  const { user, logout, activePersona, setActivePersona, refresh } = useAuth();
  const navigate = useNavigate();
  const [applications, setApplications] = useState<PartnerApplication[]>([]);
  const [loadingApps, setLoadingApps] = useState(true);
  const [showApplyModal, setShowApplyModal] = useState(false);
  const [showKycModal, setShowKycModal] = useState(false);
  const [addresses, setAddresses] = useState<UserAddresses | null>(null);
  const [showAddressModal, setShowAddressModal] = useState(false);

  useEffect(() => {
    if (!user) { setLoadingApps(false); return; }
    const token = getToken();
    if (!token) { setLoadingApps(false); return; }
    fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/partner-apply`, {
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    })
      .then((res) => (res.ok ? res.json() : { applications: [] }))
      .then((data) => setApplications(data.applications ?? []))
      .catch(() => {})
      .finally(() => setLoadingApps(false));
  }, [user?.id]);

  useEffect(() => {
    getUserAddresses().then(setAddresses).catch(() => {});
  }, []);

  function reloadAddresses() {
    getUserAddresses().then(setAddresses).catch(() => {});
  }

  if (!user) return null;

  // Route map: switching to a persona navigates to that persona's home
  const PERSONA_HOME: Record<string, string> = {
    customer: "/home",
    delivery_rider: "/rider",
    event_organizer: "/organizer",
    merchant: "/merchant",
  };

  function switchPersona(role: string) {
    setActivePersona(role);
    navigate(PERSONA_HOME[role] ?? "/home");
  }

  const initials = getUserInitials(user.display_name || user.email);
  const pendingApp = applications.find((a) => a.status === "pending");
  const approvedRoles = user.roles;

  function handleApplicationSubmitted(app: PartnerApplication) {
    setApplications((prev) => [app, ...prev]);
    setShowApplyModal(false);
  }

  return (
    <div style={{ minHeight: "100vh", padding: "0 0 100px", background: "#fbfcfb", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, padding: "48px 20px 60px", textAlign: "center" }}>
        <div
          style={{
            width: 80, height: 80, borderRadius: "50%", background: ORANGE, color: "#fff",
            fontWeight: 900, fontSize: 28, display: "flex", alignItems: "center",
            justifyContent: "center", margin: "0 auto 12px",
            boxShadow: "0 6px 20px rgba(0,0,0,0.3)", border: "3px solid rgba(255,255,255,0.3)",
          }}
        >
          {initials}
        </div>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 8 }}>
          <h1 style={{ color: "#fff", fontSize: 22, fontWeight: 800, margin: 0 }}>{user.display_name}</h1>
          {user.kyc_status === "verified" && (
            <div
              style={{
                display: "flex", alignItems: "center", gap: 4,
                background: "rgba(255,255,255,0.2)", borderRadius: 999,
                padding: "3px 8px", border: "1px solid rgba(255,255,255,0.35)",
              }}
            >
              <i className="fa-solid fa-circle-check" style={{ fontSize: 12, color: "#4ade80" }} />
              <span style={{ fontSize: 10, fontWeight: 800, color: "#fff" }}>Verified</span>
            </div>
          )}
        </div>
        <p style={{ color: "rgba(255,255,255,0.7)", fontSize: 13, margin: "4px 0 0" }}>{user.byahe_id}</p>
      </div>

      <div style={{ padding: "0 16px", marginTop: -32, position: "relative", zIndex: 10 }}>
        {/* Account Info */}
        <Card>
          <SectionLabel>Account Info</SectionLabel>
          <InfoRow icon="fa-envelope" label="Email" value={user.email} />
          <InfoRow icon="fa-phone" label="Phone" value={user.phone || "Not set"} />
          <InfoRow icon="fa-shield-halved" label="KYC Status" value={user.kyc_status || "none"} badge />
        </Card>

        {/* Addresses */}
        <AddressesCard
          addresses={addresses}
          onManage={() => setShowAddressModal(true)}
        />

        {/* Coupons quick link */}
        <Card>
          <button
            onClick={() => navigate("/coupons")}
            style={{ width: "100%", display: "flex", alignItems: "center", gap: 14, background: "none", border: "none", cursor: "pointer", fontFamily: "inherit", padding: 0 }}
          >
            <div style={{ width: 40, height: 40, borderRadius: 11, background: `${GREEN}12`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
              <i className="fa-solid fa-ticket" style={{ fontSize: 17, color: GREEN }} />
            </div>
            <div style={{ flex: 1, textAlign: "left" }}>
              <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>My Coupons</div>
              <div style={{ fontSize: 12, color: "#64748b" }}>View your vouchers and promo codes</div>
            </div>
            <i className="fa-solid fa-chevron-right" style={{ fontSize: 12, color: "#94a3b8" }} />
          </button>
        </Card>

        {/* KYC Section */}
        <KycSection
          kycStatus={user.kyc_status || "none"}
          onStart={() => setShowKycModal(true)}
        />

        {/* Persona Switcher */}
        {approvedRoles.length > 1 && (
          <Card>
            <SectionLabel>Active Mode</SectionLabel>
            <p style={{ fontSize: 12, color: "#64748b", margin: "0 0 12px" }}>
              Tap a mode to switch your view and navigation.
            </p>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 8 }}>
              {approvedRoles.map((role) => {
                const isActive = activePersona === role;
                return (
                  <button
                    key={role}
                    onClick={() => switchPersona(role)}
                    style={{
                      display: "flex", alignItems: "center", gap: 6,
                      padding: "8px 14px", borderRadius: 10, border: "none", cursor: "pointer",
                      fontFamily: "inherit", fontWeight: 700, fontSize: 12, transition: "all 0.15s",
                      background: isActive ? `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)` : "#f1f5f9",
                      color: isActive ? "#fff" : "#475569",
                      boxShadow: isActive ? `0 4px 12px ${GREEN}40` : "none",
                    }}
                  >
                    <i className={`fa-solid ${ROLE_ICON[role] || "fa-user"}`} style={{ fontSize: 11 }} />
                    {ROLE_LABEL[role] || role.replace(/_/g, " ")}
                    {isActive && <i className="fa-solid fa-check" style={{ fontSize: 9, marginLeft: 2 }} />}
                  </button>
                );
              })}
            </div>
          </Card>
        )}

        {/* Your Roles */}
        <Card>
          <SectionLabel>Your Roles</SectionLabel>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 8 }}>
            {approvedRoles.map((role) => (
              <span
                key={role}
                style={{
                  background: `${GREEN}12`, color: GREEN, padding: "6px 12px",
                  borderRadius: 8, fontSize: 12, fontWeight: 700, textTransform: "capitalize",
                }}
              >
                {role.replace(/_/g, " ")}
              </span>
            ))}
          </div>
        </Card>

        {/* Application history */}
        {!loadingApps && applications.length > 0 && (
          <Card>
            <SectionLabel>Partner Applications</SectionLabel>
            <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
              {applications.map((app) => (
                <ApplicationRow key={app.id} app={app} />
              ))}
            </div>
          </Card>
        )}

        {/* Pending application banner / Become a Partner CTA */}
        {pendingApp ? (
          <div
            style={{
              background: "#fefce8", border: "1.5px solid #fde68a", borderRadius: 16,
              padding: "16px", marginBottom: 16, display: "flex", gap: 12, alignItems: "flex-start",
            }}
          >
            <i className="fa-solid fa-clock" style={{ color: "#d97706", fontSize: 18, marginTop: 2, flexShrink: 0 }} />
            <div>
              <div style={{ fontWeight: 800, fontSize: 14, color: "#92400e" }}>Application Under Review</div>
              <div style={{ fontSize: 12, color: "#b45309", marginTop: 2 }}>
                Your <strong>{ROLE_LABEL[pendingApp.role_name] || pendingApp.role_name}</strong> application is pending approval.
                You can submit another once this one is resolved.
              </div>
            </div>
          </div>
        ) : user.kyc_status === "verified" ? (
          <button
            onClick={() => setShowApplyModal(true)}
            style={{
              width: "100%", background: `linear-gradient(135deg, ${ORANGE} 0%, #e88a15 100%)`,
              border: "none", borderRadius: 16, padding: "18px 20px", display: "flex",
              alignItems: "center", gap: 14, cursor: "pointer", marginBottom: 16,
              boxShadow: `0 4px 16px ${ORANGE}40`,
            }}
          >
            <div style={{ width: 44, height: 44, borderRadius: 12, background: "rgba(255,255,255,0.2)", display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
              <i className="fa-solid fa-handshake" style={{ fontSize: 20, color: "#fff" }} />
            </div>
            <div style={{ textAlign: "left" }}>
              <div style={{ fontSize: 15, fontWeight: 800, color: "#fff" }}>Become a Partner</div>
              <div style={{ fontSize: 12, color: "rgba(255,255,255,0.8)" }}>Apply as merchant, driver, or provider</div>
            </div>
            <i className="fa-solid fa-chevron-right" style={{ marginLeft: "auto", color: "#fff", opacity: 0.7 }} />
          </button>
        ) : (
          <PartnerLockedBanner kycStatus={user.kyc_status || "none"} onVerify={() => setShowKycModal(true)} />
        )}

        {/* Sign out */}
        <button
          onClick={() => { logout(); navigate("/login"); }}
          style={{
            width: "100%", background: "#fff", border: "1.5px solid #fecaca",
            borderRadius: 14, padding: "14px", fontSize: 14, fontWeight: 700,
            color: "#dc2626", cursor: "pointer", fontFamily: "inherit",
          }}
        >
          <i className="fa-solid fa-right-from-bracket" style={{ marginRight: 8 }} />
          Sign Out
        </button>
      </div>

      {showApplyModal && (
        <ApplyModal
          currentRoles={approvedRoles}
          onClose={() => setShowApplyModal(false)}
          onSubmitted={handleApplicationSubmitted}
        />
      )}

      {showKycModal && (
        <KycModal
          onClose={() => setShowKycModal(false)}
          onSubmitted={async () => {
            setShowKycModal(false);
            await refresh();
            reloadAddresses();
          }}
        />
      )}

      {showAddressModal && (
        <AddressManageModal
          addresses={addresses}
          onClose={() => setShowAddressModal(false)}
          onChanged={reloadAddresses}
        />
      )}
    </div>
  );
}

// ── Small components ───────────────────────────────────────────────────────

function Card({ children }: { children: React.ReactNode }) {
  return (
    <div style={{ background: "#fff", borderRadius: 20, padding: 20, boxShadow: "0 4px 24px rgba(0,0,0,0.08)", marginBottom: 16 }}>
      {children}
    </div>
  );
}

// ── Addresses Card ────────────────────────────────────────────────────────────

function AddressesCard({ addresses, onManage }: { addresses: UserAddresses | null; onManage: () => void }) {
  const count = (addresses?.saved.length ?? 0) + (addresses?.home ? 1 : 0);
  return (
    <Card>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 12 }}>
        <SectionLabel>Addresses</SectionLabel>
        <button
          onClick={onManage}
          style={{ fontSize: 12, fontWeight: 700, color: GREEN, background: "none", border: "none", cursor: "pointer", fontFamily: "inherit", padding: 0 }}
        >
          Manage
        </button>
      </div>

      {addresses === null && (
        <div style={{ fontSize: 13, color: "#94a3b8" }}>Loading…</div>
      )}

      {addresses !== null && count === 0 && (
        <div style={{ display: "flex", alignItems: "center", gap: 12, padding: "8px 0" }}>
          <i className="fa-solid fa-location-dot" style={{ fontSize: 18, color: "#cbd5e1" }} />
          <div>
            <div style={{ fontSize: 13, fontWeight: 700, color: "#94a3b8" }}>No addresses saved</div>
            <div style={{ fontSize: 12, color: "#cbd5e1" }}>Tap Manage to add a delivery address</div>
          </div>
        </div>
      )}

      {/* Home address from KYC */}
      {addresses?.home && (
        <AddressRow
          icon="fa-house"
          label="Home"
          value={addresses.home.street}
          badge="KYC"
          badgeColor="#7c3aed"
        />
      )}

      {/* Up to 2 saved addresses as preview */}
      {addresses?.saved.slice(0, 2).map((addr) => (
        <AddressRow
          key={addr.id}
          icon={addrLabelIcon(addr.label)}
          label={addr.label}
          value={addr.street}
          badge={addr.is_default ? "Default" : undefined}
          badgeColor={GREEN}
        />
      ))}

      {(addresses?.saved.length ?? 0) > 2 && (
        <div style={{ fontSize: 12, color: "#94a3b8", marginTop: 4 }}>
          +{(addresses!.saved.length) - 2} more address{(addresses!.saved.length - 2) > 1 ? "es" : ""}
        </div>
      )}

      <button
        onClick={onManage}
        style={{
          width: "100%", marginTop: 14, padding: "11px", borderRadius: 12,
          border: `1.5px dashed ${GREEN}`, background: `${GREEN}08`,
          color: GREEN, fontSize: 12, fontWeight: 700, cursor: "pointer",
          fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 7,
        }}
      >
        <i className="fa-solid fa-plus" style={{ fontSize: 11 }} />
        Add / Manage Addresses
      </button>
    </Card>
  );
}

function AddressRow({ icon, label, value, badge, badgeColor }: { icon: string; label: string; value: string; badge?: string; badgeColor?: string }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 10, padding: "9px 0", borderBottom: "1px solid #f1f5f9" }}>
      <i className={`fa-solid ${icon}`} style={{ fontSize: 13, color: GREEN, width: 20, textAlign: "center" }} />
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 5 }}>
          <span style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>{label}</span>
          {badge && (
            <span style={{ fontSize: 9, fontWeight: 800, padding: "1px 5px", borderRadius: 3, background: (badgeColor ?? GREEN) + "18", color: badgeColor ?? GREEN, textTransform: "uppercase" }}>
              {badge}
            </span>
          )}
        </div>
        <div style={{ fontSize: 11, color: "#64748b", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{value}</div>
      </div>
    </div>
  );
}

function addrLabelIcon(label: string): string {
  const l = label.toLowerCase();
  if (l.includes("home")) return "fa-house";
  if (l.includes("office") || l.includes("work")) return "fa-building";
  if (l.includes("school")) return "fa-school";
  return "fa-location-dot";
}

// ── Address Manage Modal ──────────────────────────────────────────────────────

type AddrView = "list" | "add" | "edit";
const EMPTY_ADDR_SEL: AddressSelection = { region: null, province: null, city: null, barangay: null };

interface AddrFormState {
  label: string;
  street: string;
  notes: string;
  is_default: boolean;
  addrSel: AddressSelection;
}

const EMPTY_ADDR_FORM: AddrFormState = { label: "", street: "", notes: "", is_default: false, addrSel: EMPTY_ADDR_SEL };

function AddressManageModal({
  addresses,
  onClose,
  onChanged,
}: {
  addresses: UserAddresses | null;
  onClose: () => void;
  onChanged: () => void;
}) {
  const [view, setView] = useState<AddrView>("list");
  const [editTarget, setEditTarget] = useState<SavedAddress | null>(null);
  const [form, setForm] = useState<AddrFormState>(EMPTY_ADDR_FORM);
  const [saving, setSaving] = useState(false);
  const [deleting, setDeleting] = useState<string | null>(null);
  const [error, setError] = useState("");

  function setField(key: keyof AddrFormState, val: string | boolean | AddressSelection) {
    setForm((prev) => ({ ...prev, [key]: val }));
  }

  function startAdd() {
    setForm(EMPTY_ADDR_FORM);
    setEditTarget(null);
    setError("");
    setView("add");
  }

  function startEdit(addr: SavedAddress) {
    setForm({ label: addr.label, street: addr.street, notes: addr.notes ?? "", is_default: addr.is_default, addrSel: EMPTY_ADDR_SEL });
    setEditTarget(addr);
    setError("");
    setView("edit");
  }

  async function handleSave() {
    if (!form.label.trim()) { setError("Label is required"); return; }
    if (!form.street.trim()) { setError("Street address is required"); return; }
    if (!form.addrSel.barangay || !form.addrSel.city || !form.addrSel.province || !form.addrSel.region) {
      setError("Please select all 4 address levels"); return;
    }
    setSaving(true);
    setError("");
    try {
      const payload = {
        label: form.label.trim(),
        street: form.street.trim(),
        region_psgc: form.addrSel.region!.psgc_code,
        province_psgc: form.addrSel.province!.psgc_code,
        city_psgc: form.addrSel.city!.psgc_code,
        barangay_psgc: form.addrSel.barangay!.psgc_code,
        latitude: form.addrSel.barangay!.latitude,
        longitude: form.addrSel.barangay!.longitude,
        notes: form.notes.trim() || undefined,
        is_default: form.is_default,
      };
      if (view === "edit" && editTarget) {
        await updateSavedAddress({ id: editTarget.id, ...payload });
      } else {
        await createSavedAddress(payload);
      }
      onChanged();
      setView("list");
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Failed to save address");
    } finally {
      setSaving(false);
    }
  }

  async function handleDelete(id: string) {
    setDeleting(id);
    try {
      await deleteSavedAddress(id);
      onChanged();
    } catch {
      // silent
    } finally {
      setDeleting(null);
    }
  }

  const inputStyle: React.CSSProperties = {
    width: "100%", padding: "10px 12px", borderRadius: 10,
    border: "1.5px solid #e2e8f0", fontSize: 13, fontFamily: "inherit",
    outline: "none", boxSizing: "border-box", background: "#fff",
  };

  return (
    <div style={{ position: "fixed", inset: 0, zIndex: 100, background: "rgba(0,0,0,0.5)", backdropFilter: "blur(4px)", display: "flex", alignItems: "flex-end", justifyContent: "center" }} onClick={onClose}>
      <div
        style={{ width: "100%", maxWidth: 480, background: "#f8fafc", borderRadius: "24px 24px 0 0", maxHeight: "92vh", display: "flex", flexDirection: "column", overflow: "hidden" }}
        onClick={(e) => e.stopPropagation()}
      >
        {/* Handle */}
        <div style={{ display: "flex", justifyContent: "center", padding: "12px 0 0" }}>
          <div style={{ width: 40, height: 4, borderRadius: 2, background: "#cbd5e1" }} />
        </div>

        {/* Header */}
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", padding: "12px 20px 4px" }}>
          <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
            {view !== "list" && (
              <button onClick={() => setView("list")} style={{ width: 32, height: 32, borderRadius: 9, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
                <i className="fa-solid fa-arrow-left" style={{ fontSize: 12, color: "#475569" }} />
              </button>
            )}
            <div style={{ fontSize: 16, fontWeight: 900, color: "#0f172a" }}>
              {view === "list" ? "My Addresses" : view === "add" ? "Add Address" : "Edit Address"}
            </div>
          </div>
          <button onClick={onClose} style={{ width: 32, height: 32, borderRadius: 9, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
            <i className="fa-solid fa-xmark" style={{ fontSize: 13, color: "#64748b" }} />
          </button>
        </div>

        {/* Body */}
        <div style={{ flex: 1, overflowY: "auto", padding: "12px 20px 40px" }}>

          {/* ── List view ── */}
          {view === "list" && (
            <>
              {/* Home address */}
              {addresses?.home && (
                <div style={{ marginBottom: 16 }}>
                  <AddrSectionLabel icon="fa-house">Home (from KYC)</AddrSectionLabel>
                  <div style={{ background: "#fff", border: "1.5px solid #e2e8f0", borderRadius: 14, padding: "13px 16px" }}>
                    <div style={{ display: "flex", alignItems: "flex-start", gap: 12 }}>
                      <div style={{ width: 36, height: 36, borderRadius: 10, background: "#7c3aed18", display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
                        <i className="fa-solid fa-house" style={{ fontSize: 15, color: "#7c3aed" }} />
                      </div>
                      <div style={{ flex: 1 }}>
                        <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 2 }}>Home</div>
                        <div style={{ fontSize: 12, color: "#64748b", lineHeight: 1.5 }}>{addresses.home.street}</div>
                        {!addresses.home.can_autofill && (
                          <div style={{ fontSize: 10, color: "#94a3b8", marginTop: 4, display: "flex", alignItems: "center", gap: 4 }}>
                            <i className="fa-solid fa-circle-info" style={{ fontSize: 9 }} />
                            Complete KYC with PSGC to use as delivery address
                          </div>
                        )}
                      </div>
                      <span style={{ fontSize: 9, fontWeight: 800, padding: "2px 6px", borderRadius: 4, background: "#7c3aed18", color: "#7c3aed", textTransform: "uppercase" }}>KYC</span>
                    </div>
                  </div>
                </div>
              )}

              {/* Saved addresses */}
              <div style={{ marginBottom: 16 }}>
                <AddrSectionLabel icon="fa-bookmark">Saved Addresses</AddrSectionLabel>
                {(addresses?.saved.length ?? 0) === 0 && (
                  <div style={{ fontSize: 13, color: "#94a3b8", padding: "4px 0 8px" }}>No saved addresses yet.</div>
                )}
                {addresses?.saved.map((addr) => (
                  <div key={addr.id} style={{ background: "#fff", border: `1.5px solid ${addr.is_default ? GREEN : "#e2e8f0"}`, borderRadius: 14, padding: "13px 16px", marginBottom: 8 }}>
                    <div style={{ display: "flex", alignItems: "flex-start", gap: 12 }}>
                      <div style={{ width: 36, height: 36, borderRadius: 10, background: `${GREEN}12`, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}>
                        <i className={`fa-solid ${addrLabelIcon(addr.label)}`} style={{ fontSize: 15, color: GREEN }} />
                      </div>
                      <div style={{ flex: 1, minWidth: 0 }}>
                        <div style={{ display: "flex", alignItems: "center", gap: 6, marginBottom: 2 }}>
                          <span style={{ fontSize: 13, fontWeight: 800, color: "#0f172a" }}>{addr.label}</span>
                          {addr.is_default && (
                            <span style={{ fontSize: 9, fontWeight: 800, padding: "2px 6px", borderRadius: 4, background: `${GREEN}18`, color: GREEN, textTransform: "uppercase" }}>Default</span>
                          )}
                        </div>
                        <div style={{ fontSize: 12, color: "#64748b", lineHeight: 1.5 }}>{addr.street}</div>
                        {addr.notes && <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 2 }}>{addr.notes}</div>}
                      </div>
                      <div style={{ display: "flex", gap: 6, flexShrink: 0 }}>
                        <button
                          onClick={() => startEdit(addr)}
                          style={{ width: 30, height: 30, borderRadius: 8, border: "1px solid #e2e8f0", background: "#f8fafc", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
                        >
                          <i className="fa-solid fa-pen" style={{ fontSize: 11, color: "#64748b" }} />
                        </button>
                        <button
                          onClick={() => handleDelete(addr.id)}
                          disabled={deleting === addr.id}
                          style={{ width: 30, height: 30, borderRadius: 8, border: "1px solid #fecaca", background: "#fef2f2", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
                        >
                          {deleting === addr.id
                            ? <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 10, color: "#dc2626" }} />
                            : <i className="fa-solid fa-trash" style={{ fontSize: 11, color: "#dc2626" }} />}
                        </button>
                      </div>
                    </div>
                  </div>
                ))}
              </div>

              {/* Recently used */}
              {(addresses?.recent.length ?? 0) > 0 && (
                <div style={{ marginBottom: 16 }}>
                  <AddrSectionLabel icon="fa-clock-rotate-left">Recently Used</AddrSectionLabel>
                  {addresses!.recent.map((addr) => (
                    <div key={addr.order_id} style={{ background: "#fff", border: "1.5px solid #e2e8f0", borderRadius: 14, padding: "11px 16px", marginBottom: 8, display: "flex", alignItems: "center", gap: 12 }}>
                      <i className="fa-solid fa-location-dot" style={{ fontSize: 14, color: "#94a3b8", flexShrink: 0 }} />
                      <div style={{ flex: 1, minWidth: 0 }}>
                        <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{addr.street}</div>
                        <div style={{ fontSize: 11, color: "#94a3b8" }}>
                          {new Date(addr.used_at).toLocaleDateString("en-PH", { month: "short", day: "numeric", year: "numeric" })}
                        </div>
                      </div>
                    </div>
                  ))}
                </div>
              )}

              {/* Add new button */}
              <button
                onClick={startAdd}
                style={{ width: "100%", padding: "14px", borderRadius: 14, border: `1.5px dashed ${GREEN}`, background: `${GREEN}08`, color: GREEN, fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 8 }}
              >
                <i className="fa-solid fa-plus" style={{ fontSize: 12 }} />
                Add New Address
              </button>
            </>
          )}

          {/* ── Add / Edit form ── */}
          {(view === "add" || view === "edit") && (
            <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
              <div>
                <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 6 }}>
                  Label <span style={{ color: "#ef4444" }}>*</span>
                </label>
                <input
                  placeholder="e.g. Home, Office, Mom's House"
                  value={form.label}
                  onChange={(e) => setField("label", e.target.value)}
                  style={inputStyle}
                />
              </div>

              <div>
                <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 6 }}>
                  Location (PSGC) <span style={{ color: "#ef4444" }}>*</span>
                </label>
                {view === "edit" && (
                  <div style={{ fontSize: 11, color: "#94a3b8", marginBottom: 8, background: "#f8fafc", borderRadius: 8, padding: "8px 10px" }}>
                    <i className="fa-solid fa-circle-info" style={{ marginRight: 5 }} />
                    Re-select location to update PSGC codes, or leave as-is to keep existing.
                  </div>
                )}
                <AddressSelector value={form.addrSel} onChange={(sel) => setField("addrSel", sel)} required />
              </div>

              <div>
                <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 6 }}>
                  Street / House No. <span style={{ color: "#ef4444" }}>*</span>
                </label>
                <input
                  placeholder="e.g. 123 Rizal St., Unit 4B"
                  value={form.street}
                  onChange={(e) => setField("street", e.target.value)}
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
                  onChange={(e) => setField("notes", e.target.value)}
                  style={inputStyle}
                />
              </div>

              <label style={{ display: "flex", alignItems: "center", gap: 10, cursor: "pointer" }}>
                <div
                  onClick={() => setField("is_default", !form.is_default)}
                  style={{ width: 20, height: 20, borderRadius: 5, border: `2px solid ${form.is_default ? GREEN : "#cbd5e1"}`, background: form.is_default ? GREEN : "#fff", display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0 }}
                >
                  {form.is_default && <i className="fa-solid fa-check" style={{ fontSize: 10, color: "#fff" }} />}
                </div>
                <span style={{ fontSize: 13, fontWeight: 600, color: "#374151" }}>Set as default address</span>
              </label>

              {error && (
                <div style={{ background: "#fef2f2", borderRadius: 10, padding: "10px 14px", fontSize: 12, color: "#dc2626", fontWeight: 600 }}>{error}</div>
              )}

              <div style={{ display: "flex", gap: 10 }}>
                <button
                  onClick={() => setView("list")}
                  style={{ flex: 1, padding: "13px", borderRadius: 12, border: "1.5px solid #e2e8f0", background: "#fff", fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", color: "#64748b" }}
                >
                  Cancel
                </button>
                <button
                  onClick={handleSave}
                  disabled={saving}
                  style={{ flex: 2, padding: "13px", borderRadius: 12, border: "none", background: saving ? "#e2e8f0" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: saving ? "#94a3b8" : "#fff", fontSize: 13, fontWeight: 800, cursor: saving ? "not-allowed" : "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 7 }}
                >
                  {saving && <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 12 }} />}
                  Save Address
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

function AddrSectionLabel({ icon, children }: { icon: string; children: React.ReactNode }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 6, marginBottom: 8 }}>
      <i className={`fa-solid ${icon}`} style={{ fontSize: 10, color: "#94a3b8" }} />
      <span style={{ fontSize: 10, fontWeight: 800, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1 }}>{children}</span>
    </div>
  );
}

function SectionLabel({ children }: { children: React.ReactNode }) {
  return (
    <div style={{ fontSize: 11, fontWeight: 700, color: "#94a3b8", textTransform: "uppercase", letterSpacing: 1, marginBottom: 12 }}>
      {children}
    </div>
  );
}

function InfoRow({ icon, label, value, badge }: { icon: string; label: string; value: string; badge?: boolean }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 12, padding: "10px 0", borderBottom: "1px solid #f1f5f9" }}>
      <i className={`fa-solid ${icon}`} style={{ fontSize: 14, color: GREEN, width: 20, textAlign: "center" }} />
      <span style={{ fontSize: 12, color: "#64748b", width: 80 }}>{label}</span>
      {badge ? (
        <span style={{
          fontSize: 11, fontWeight: 700, padding: "3px 10px", borderRadius: 6, textTransform: "capitalize",
          background: value === "verified" ? "#dcfce7" : value === "pending" ? "#fef3c7" : "#f1f5f9",
          color: value === "verified" ? "#16a34a" : value === "pending" ? "#d97706" : "#64748b",
        }}>
          {value}
        </span>
      ) : (
        <span style={{ fontSize: 13, fontWeight: 600, color: "#1e293b" }}>{value}</span>
      )}
    </div>
  );
}

function ApplicationRow({ app }: { app: PartnerApplication }) {
  const statusColor = app.status === "approved" ? "#16a34a" : app.status === "rejected" ? "#dc2626" : "#d97706";
  const statusBg = app.status === "approved" ? "#dcfce7" : app.status === "rejected" ? "#fee2e2" : "#fef3c7";
  return (
    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", padding: "10px 0", borderBottom: "1px solid #f1f5f9" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
        <i className={`fa-solid ${ROLE_ICON[app.role_name] || "fa-user"}`} style={{ fontSize: 14, color: GREEN, width: 20, textAlign: "center" }} />
        <div>
          <div style={{ fontSize: 13, fontWeight: 700, color: "#1e293b" }}>{ROLE_LABEL[app.role_name] || app.role_name}</div>
          <div style={{ fontSize: 11, color: "#94a3b8" }}>{new Date(app.submitted_at).toLocaleDateString("en-PH", { month: "short", day: "numeric", year: "numeric" })}</div>
        </div>
      </div>
      <span style={{ fontSize: 11, fontWeight: 700, padding: "4px 10px", borderRadius: 6, background: statusBg, color: statusColor, textTransform: "capitalize" }}>
        {app.status}
      </span>
    </div>
  );
}

// ── Partner Locked Banner ──────────────────────────────────────────────────

function PartnerLockedBanner({ kycStatus, onVerify }: { kycStatus: string; onVerify: () => void }) {
  const isPending = kycStatus === "pending";
  const isRejected = kycStatus === "rejected";

  const body = isPending
    ? "Your identity verification is under review. You'll be able to apply once it's approved."
    : isRejected
    ? "Your identity verification was rejected. Please resubmit your documents to unlock this feature."
    : "Verify your identity to unlock partner applications and access exclusive benefits.";

  const ctaLabel = isPending ? null : isRejected ? "Resubmit Verification" : "Verify My Identity";

  return (
    <div
      style={{
        background: "#f8fafc", border: "1.5px solid #e2e8f0", borderRadius: 16,
        padding: "18px 20px", marginBottom: 16, display: "flex", gap: 14, alignItems: "flex-start",
      }}
    >
      <div
        style={{
          width: 44, height: 44, borderRadius: 12, flexShrink: 0,
          background: isPending ? "#fef3c718" : "#f1f5f9",
          display: "flex", alignItems: "center", justifyContent: "center",
          border: `1.5px solid ${isPending ? "#fde68a" : "#e2e8f0"}`,
        }}
      >
        <i
          className={`fa-solid ${isPending ? "fa-clock" : "fa-lock"}`}
          style={{ fontSize: 18, color: isPending ? "#d97706" : "#94a3b8" }}
        />
      </div>
      <div style={{ flex: 1 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 8, marginBottom: 4 }}>
          <span style={{ fontSize: 15, fontWeight: 800, color: "#1e293b" }}>Become a Partner</span>
          <span
            style={{
              fontSize: 9, fontWeight: 800, padding: "2px 7px", borderRadius: 4, textTransform: "uppercase",
              background: isPending ? "#fef3c7" : "#f1f5f9",
              color: isPending ? "#d97706" : "#94a3b8",
            }}
          >
            {isPending ? "Pending KYC" : isRejected ? "KYC Rejected" : "Locked"}
          </span>
        </div>
        <div style={{ fontSize: 12, color: "#64748b", lineHeight: 1.55, marginBottom: ctaLabel ? 12 : 0 }}>{body}</div>
        {ctaLabel && (
          <button
            onClick={onVerify}
            style={{
              padding: "9px 18px", borderRadius: 10, border: "none", cursor: "pointer",
              fontFamily: "inherit", fontSize: 12, fontWeight: 800,
              background: isRejected ? "#fee2e2" : `${GREEN}14`,
              color: isRejected ? "#dc2626" : GREEN,
            }}
          >
            <i className={`fa-solid ${isRejected ? "fa-rotate-right" : "fa-id-card"}`} style={{ marginRight: 6 }} />
            {ctaLabel}
          </button>
        )}
      </div>
    </div>
  );
}

// ── KYC Section ───────────────────────────────────────────────────────────────

const KYC_COPY: Record<string, { icon: string; color: string; bg: string; border: string; title: string; body: string }> = {
  none: {
    icon: "fa-id-card", color: "#0F5C4D", bg: "#f0fdf4", border: "#bbf7d0",
    title: "Verify Your Identity",
    body: "KYC verification unlocks higher transaction limits, partner benefits, and builds trust with other users.",
  },
  pending: {
    icon: "fa-clock", color: "#d97706", bg: "#fefce8", border: "#fde68a",
    title: "Verification Under Review",
    body: "Your documents are being reviewed. We'll update you within 24–48 hours.",
  },
  verified: {
    icon: "fa-circle-check", color: "#16a34a", bg: "#f0fdf4", border: "#86efac",
    title: "Identity Verified",
    body: "Your identity has been successfully verified. You now have full platform access.",
  },
  rejected: {
    icon: "fa-circle-xmark", color: "#dc2626", bg: "#fef2f2", border: "#fecaca",
    title: "Verification Rejected",
    body: "Your submission was not accepted. Please review and resubmit with accurate information.",
  },
};

function KycSection({ kycStatus, onStart }: { kycStatus: string; onStart: () => void }) {
  const meta = KYC_COPY[kycStatus] || KYC_COPY.none;
  return (
    <div style={{ background: meta.bg, border: `1.5px solid ${meta.border}`, borderRadius: 18, padding: "16px 18px", marginBottom: 16, display: "flex", gap: 14, alignItems: "flex-start" }}>
      <div style={{ width: 40, height: 40, borderRadius: 12, flexShrink: 0, background: `${meta.color}18`, display: "flex", alignItems: "center", justifyContent: "center" }}>
        <i className={`fa-solid ${meta.icon}`} style={{ fontSize: 18, color: meta.color }} />
      </div>
      <div style={{ flex: 1 }}>
        <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 3 }}>{meta.title}</div>
        <div style={{ fontSize: 12, color: "#475569", lineHeight: 1.55 }}>{meta.body}</div>
        {(kycStatus === "none" || kycStatus === "rejected") && (
          <button onClick={onStart} style={{ marginTop: 12, padding: "9px 20px", borderRadius: 10, border: "none", background: meta.color, color: "#fff", fontSize: 12, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>
            {kycStatus === "rejected" ? "Resubmit Verification" : "Start Verification"}
          </button>
        )}
      </div>
    </div>
  );
}

// ── KYC Modal ─────────────────────────────────────────────────────────────────

const ID_TYPES = [
  "National ID (PhilSys)", "Philippine Passport", "Driver's License (LTO)",
  "Voter's ID (COMELEC)", "SSS ID", "GSIS ID", "PRC ID",
  "Postal ID", "Senior Citizen ID", "Other Government ID",
];

function KycModal({ onClose, onSubmitted }: { onClose: () => void; onSubmitted: () => void }) {
  const [step, setStep] = useState<"form" | "done">("form");
  const [values, setValues] = useState({ full_name: "", birthdate: "", id_type: "", id_number: "", address: "", municipality: "" });
  const [kycAddr, setKycAddr] = useState<AddressSelection>({ region: null, province: null, city: null, barangay: null });
  const [idFile, setIdFile] = useState<File | null>(null);
  const [preview, setPreview] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [submitStage, setSubmitStage] = useState<"" | "uploading" | "saving">("");
  const [error, setError] = useState("");
  const fileInputRef = useRef<HTMLInputElement>(null);

  function set(key: string, val: string) { setValues((prev) => ({ ...prev, [key]: val })); }

  function handleFileChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
    if (file.size > 5 * 1024 * 1024) { setError("File too large. Maximum size is 5 MB."); return; }
    setIdFile(file);
    setError("");
    if (file.type.startsWith("image/")) {
      const reader = new FileReader();
      reader.onload = (ev) => setPreview(ev.target?.result as string);
      reader.readAsDataURL(file);
    } else {
      setPreview(null);
    }
  }

  async function handleSubmit() {
    const missing = (["full_name", "birthdate", "id_type", "id_number", "address"] as const).filter((k) => !values[k].trim());
    if (missing.length > 0) { setError("Please fill in all required fields."); return; }
    if (!idFile) { setError("Please upload a photo or scan of your valid ID."); return; }
    setError("");
    setSubmitting(true);
    try {
      setSubmitStage("uploading");
      const { path } = await uploadKycDocument(idFile);
      setSubmitStage("saving");
      await submitKyc({
        ...values,
        municipality: values.municipality || undefined,
        region_psgc:   kycAddr.region?.psgc_code   ?? undefined,
        province_psgc: kycAddr.province?.psgc_code ?? undefined,
        city_psgc:     kycAddr.city?.psgc_code     ?? undefined,
        barangay_psgc: kycAddr.barangay?.psgc_code ?? undefined,
        id_image_path: path,
      });
      setStep("done");
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Submission failed. Please try again.");
    } finally {
      setSubmitting(false);
      setSubmitStage("");
    }
  }

  const inputStyle: React.CSSProperties = { width: "100%", border: "1.5px solid #e2e8f0", borderRadius: 10, padding: "10px 12px", fontSize: 13, fontFamily: "inherit", outline: "none", boxSizing: "border-box", background: "#fff" };

  const submitLabel = submitStage === "uploading" ? "Uploading ID…" : submitStage === "saving" ? "Saving…" : "Submit for Verification";

  return (
    <div style={{ position: "fixed", inset: 0, zIndex: 100, background: "rgba(0,0,0,0.5)", backdropFilter: "blur(4px)", display: "flex", alignItems: "flex-end", justifyContent: "center" }} onClick={onClose}>
      <div style={{ width: "100%", maxWidth: 430, background: "#fff", borderRadius: "24px 24px 0 0", padding: "24px 20px 44px", maxHeight: "88vh", overflowY: "auto" }} onClick={(e) => e.stopPropagation()}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 4 }}>
          <h2 style={{ fontSize: 18, fontWeight: 800, color: "#0f172a", margin: 0 }}>{step === "done" ? "Verification Submitted" : "Identity Verification"}</h2>
          <button onClick={onClose} style={{ background: "#f1f5f9", border: "none", borderRadius: "50%", width: 32, height: 32, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
            <i className="fa-solid fa-xmark" style={{ fontSize: 14, color: "#64748b" }} />
          </button>
        </div>
        {step === "form" && (
          <>
            <p style={{ fontSize: 12, color: "#64748b", margin: "8px 0 20px", lineHeight: 1.6 }}>Your information is securely stored and used only for identity verification. All fields are required.</p>
            <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
              <ModalField label="Full Legal Name" hint="As it appears on your valid ID">
                <input type="text" placeholder="e.g. Juan Dela Cruz" value={values.full_name} onChange={(e) => set("full_name", e.target.value)} style={inputStyle} />
              </ModalField>
              <ModalField label="Date of Birth">
                <input type="date" value={values.birthdate} onChange={(e) => set("birthdate", e.target.value)} style={inputStyle} />
              </ModalField>
              <ModalField label="Government ID Type">
                <select value={values.id_type} onChange={(e) => set("id_type", e.target.value)} style={{ ...inputStyle, color: values.id_type ? "#1e293b" : "#94a3b8" }}>
                  <option value="" disabled>Select ID type</option>
                  {ID_TYPES.map((t) => <option key={t} value={t}>{t}</option>)}
                </select>
              </ModalField>
              <ModalField label="ID Number">
                <input type="text" placeholder="Enter your ID number" value={values.id_number} onChange={(e) => set("id_number", e.target.value)} style={inputStyle} />
              </ModalField>
              <ModalField label="Home Address" hint="House/Unit No., Street, Barangay" required>
                <textarea placeholder="e.g. 123 Rizal St., Brgy. San Vicente" value={values.address} onChange={(e) => set("address", e.target.value)} rows={2} style={{ ...inputStyle, resize: "vertical" }} />
              </ModalField>
              <div>
                <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 2 }}>
                  City / Municipality
                </label>
                <div style={{ fontSize: 11, color: "#94a3b8", marginBottom: 6 }}>Optional — select via PSGC below for precise location</div>
                <AddressSelector
                  value={kycAddr}
                  onChange={setKycAddr}
                  required={false}
                />
              </div>

              {/* ID Photo Upload */}
              <div>
                <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 2 }}>
                  Photo of Valid ID <span style={{ color: "#ef4444" }}>*</span>
                </label>
                <div style={{ fontSize: 11, color: "#94a3b8", marginBottom: 8 }}>
                  JPEG, PNG, WEBP or PDF — max 5 MB
                </div>
                <input ref={fileInputRef} type="file" accept="image/jpeg,image/png,image/webp,application/pdf" onChange={handleFileChange} style={{ display: "none" }} />

                {idFile ? (
                  <div style={{ border: "1.5px solid #bbf7d0", borderRadius: 14, overflow: "hidden", background: "#f0fdf4" }}>
                    {preview ? (
                      <img src={preview} alt="ID preview" style={{ width: "100%", maxHeight: 180, objectFit: "cover", display: "block" }} />
                    ) : (
                      <div style={{ padding: "16px", display: "flex", alignItems: "center", gap: 10 }}>
                        <i className="fa-solid fa-file-pdf" style={{ fontSize: 24, color: "#dc2626" }} />
                        <span style={{ fontSize: 13, fontWeight: 600, color: "#374151", wordBreak: "break-all" }}>{idFile.name}</span>
                      </div>
                    )}
                    <div style={{ padding: "10px 14px", display: "flex", alignItems: "center", justifyContent: "space-between", borderTop: "1px solid #bbf7d0" }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                        <i className="fa-solid fa-circle-check" style={{ fontSize: 13, color: "#16a34a" }} />
                        <span style={{ fontSize: 12, fontWeight: 700, color: "#16a34a" }}>File selected</span>
                      </div>
                      <button
                        onClick={() => { setIdFile(null); setPreview(null); if (fileInputRef.current) fileInputRef.current.value = ""; }}
                        style={{ fontSize: 11, fontWeight: 700, color: "#64748b", background: "none", border: "none", cursor: "pointer", fontFamily: "inherit" }}
                      >
                        Change
                      </button>
                    </div>
                  </div>
                ) : (
                  <button
                    onClick={() => fileInputRef.current?.click()}
                    style={{
                      width: "100%", border: "2px dashed #cbd5e1", borderRadius: 14, padding: "22px 16px",
                      background: "#f8fafc", cursor: "pointer", display: "flex", flexDirection: "column",
                      alignItems: "center", gap: 8, fontFamily: "inherit", transition: "border-color 0.15s",
                    }}
                    onMouseEnter={(e) => (e.currentTarget.style.borderColor = GREEN)}
                    onMouseLeave={(e) => (e.currentTarget.style.borderColor = "#cbd5e1")}
                  >
                    <div style={{ width: 44, height: 44, borderRadius: 12, background: `${GREEN}14`, display: "flex", alignItems: "center", justifyContent: "center" }}>
                      <i className="fa-solid fa-camera" style={{ fontSize: 20, color: GREEN }} />
                    </div>
                    <span style={{ fontSize: 13, fontWeight: 700, color: "#374151" }}>Tap to upload your ID</span>
                    <span style={{ fontSize: 11, color: "#94a3b8" }}>Take a clear photo of the front of your ID</span>
                  </button>
                )}
              </div>
            </div>

            {error && <div style={{ background: "#fee2e2", borderRadius: 10, padding: "10px 14px", fontSize: 12, color: "#dc2626", marginTop: 14, fontWeight: 600 }}>{error}</div>}
            <div style={{ background: "#f8fafc", border: "1px solid #e2e8f0", borderRadius: 12, padding: "12px 14px", marginTop: 16, display: "flex", gap: 10, alignItems: "flex-start" }}>
              <i className="fa-solid fa-lock" style={{ fontSize: 12, color: "#64748b", marginTop: 2, flexShrink: 0 }} />
              <span style={{ fontSize: 11, color: "#64748b", lineHeight: 1.6 }}>Your information is encrypted and will not be shared with third parties. It is used solely to verify your identity on the Byahe365 platform.</span>
            </div>
            <button onClick={handleSubmit} disabled={submitting} style={{ width: "100%", marginTop: 18, padding: "14px", borderRadius: 14, border: "none", background: submitting ? "#e2e8f0" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: submitting ? "#94a3b8" : "#fff", fontSize: 14, fontWeight: 800, cursor: submitting ? "not-allowed" : "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 8 }}>
              {submitting && <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 14 }} />}
              {submitLabel}
            </button>
          </>
        )}
        {step === "done" && (
          <div style={{ textAlign: "center", padding: "28px 0 8px" }}>
            <div style={{ width: 64, height: 64, borderRadius: "50%", background: "#dcfce7", display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 16px" }}>
              <i className="fa-solid fa-circle-check" style={{ fontSize: 30, color: "#16a34a" }} />
            </div>
            <h3 style={{ fontSize: 16, fontWeight: 800, color: "#0f172a", margin: "0 0 8px" }}>Verification Submitted!</h3>
            <p style={{ fontSize: 13, color: "#64748b", lineHeight: 1.6, margin: "0 0 20px" }}>Your identity documents are under review. We will notify you within <strong>24–48 hours</strong>.</p>
            <button onClick={onSubmitted} style={{ padding: "12px 28px", borderRadius: 12, border: "none", background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`, color: "#fff", fontSize: 14, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>Done</button>
          </div>
        )}
      </div>
    </div>
  );
}

function ModalField({ label, hint, children, required = true }: { label: string; hint?: string; children: React.ReactNode; required?: boolean }) {
  return (
    <div>
      <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: hint ? 2 : 6 }}>
        {label} {required && <span style={{ color: "#ef4444" }}>*</span>}
      </label>
      {hint && <div style={{ fontSize: 11, color: "#94a3b8", marginBottom: 6 }}>{hint}</div>}
      {children}
    </div>
  );
}

// ── Apply Modal ────────────────────────────────────────────────────────────

function ApplyModal({
  currentRoles,
  onClose,
  onSubmitted,
}: {
  currentRoles: string[];
  onClose: () => void;
  onSubmitted: (app: PartnerApplication) => void;
}) {
  const [step, setStep] = useState<"pick" | "form" | "done">("pick");
  const [selectedRole, setSelectedRole] = useState<PartnerRole | null>(null);
  const [formValues, setFormValues] = useState<Record<string, string>>({});
  const [addrSelection, setAddrSelection] = useState<AddressSelection>({ region: null, province: null, city: null, barangay: null });
  const [streetAddress, setStreetAddress] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState("");

  const available = PARTNER_ROLES.filter((r) => !currentRoles.includes(r.role));

  function pickRole(role: PartnerRole) {
    setSelectedRole(role);
    setFormValues({});
    setAddrSelection({ region: null, province: null, city: null, barangay: null });
    setStreetAddress("");
    setError("");
    setStep("form");
  }

  // Roles that need barangay-level PSGC
  const NEEDS_BARANGAY = ["merchant", "errand_runner"];
  // Roles that need city-level PSGC minimum
  const NEEDS_CITY = ["activity_provider"];

  async function handleSubmit() {
    if (!selectedRole) return;

    // Validate regular fields (skip address_selector keys — handled separately)
    const missingRequired = selectedRole.fields.filter(
      (f) => f.required && f.type !== "address_selector" && !formValues[f.key]?.trim()
    );
    if (missingRequired.length > 0) {
      setError(`Please fill in: ${missingRequired.map((f) => f.label).join(", ")}`);
      return;
    }

    // Validate PSGC address for roles that need it
    const hasAddrField = selectedRole.fields.some((f) => f.type === "address_selector");
    if (hasAddrField) {
      const needsBarangay = NEEDS_BARANGAY.includes(selectedRole.role);
      if (!addrSelection.region || !addrSelection.province || !addrSelection.city) {
        setError("Please select at least region, province, and city for the address");
        return;
      }
      if (needsBarangay && !addrSelection.barangay) {
        setError("Please select a barangay for your address");
        return;
      }
      if (needsBarangay && selectedRole.role === "merchant" && !streetAddress.trim()) {
        setError("Please enter the street / house address");
        return;
      }
    }

    setError("");
    setSubmitting(true);
    try {
      // Build final form_data — inject PSGC codes for address fields
      const finalData: Record<string, string> = { ...formValues };
      if (hasAddrField && addrSelection.region) {
        finalData["region_psgc"]   = addrSelection.region.psgc_code;
        finalData["province_psgc"] = addrSelection.province?.psgc_code ?? "";
        finalData["city_psgc"]     = addrSelection.city?.psgc_code ?? "";
        finalData["barangay_psgc"] = addrSelection.barangay?.psgc_code ?? "";
        if (selectedRole.role === "merchant") {
          finalData["street_address"] = streetAddress.trim();
        }
      }

      const token = getToken();
      if (!token) { setError("Not authenticated. Please log in again."); return; }
      const res = await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/partner-apply`, {
        method: "POST",
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: JSON.stringify({ role_name: selectedRole.role, form_data: finalData }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Submission failed");
      onSubmitted(data.application);
      setStep("done");
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Submission failed");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div
      style={{ position: "fixed", inset: 0, zIndex: 100, background: "rgba(0,0,0,0.5)", backdropFilter: "blur(4px)", display: "flex", alignItems: "flex-end", justifyContent: "center" }}
      onClick={onClose}
    >
      <div
        style={{ width: "100%", maxWidth: 430, background: "#fff", borderRadius: "24px 24px 0 0", padding: "24px 20px 44px", maxHeight: "85vh", overflowY: "auto" }}
        onClick={(e) => e.stopPropagation()}
      >
        {/* Modal header */}
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 4 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            {step === "form" && (
              <button
                onClick={() => setStep("pick")}
                style={{ background: "#f1f5f9", border: "none", borderRadius: "50%", width: 32, height: 32, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
              >
                <i className="fa-solid fa-arrow-left" style={{ fontSize: 13, color: "#64748b" }} />
              </button>
            )}
            <h2 style={{ fontSize: 18, fontWeight: 800, color: "#0f172a", margin: 0 }}>
              {step === "pick" ? "Become a Partner" : step === "form" ? selectedRole?.label : "Application Submitted"}
            </h2>
          </div>
          <button
            onClick={onClose}
            style={{ background: "#f1f5f9", border: "none", borderRadius: "50%", width: 32, height: 32, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
          >
            <i className="fa-solid fa-xmark" style={{ fontSize: 14, color: "#64748b" }} />
          </button>
        </div>

        {/* Step: pick role */}
        {step === "pick" && (
          <>
            <p style={{ fontSize: 13, color: "#64748b", margin: "8px 0 16px" }}>Select the role you want to apply for.</p>
            {available.length === 0 ? (
              <p style={{ fontSize: 13, color: "#94a3b8", textAlign: "center", padding: "24px 0" }}>You have applied for all available partner roles.</p>
            ) : (
              <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
                {available.map((item) => (
                  <button
                    key={item.role}
                    onClick={() => pickRole(item)}
                    style={{
                      padding: "14px 10px", borderRadius: 14, border: "2px solid #e2e8f0",
                      background: "#fff", cursor: "pointer", display: "flex",
                      flexDirection: "column", alignItems: "center", gap: 6,
                      transition: "border-color 0.15s", fontFamily: "inherit",
                    }}
                    onMouseEnter={(e) => (e.currentTarget.style.borderColor = GREEN)}
                    onMouseLeave={(e) => (e.currentTarget.style.borderColor = "#e2e8f0")}
                  >
                    <i className={`fa-solid ${item.icon}`} style={{ fontSize: 20, color: GREEN }} />
                    <span style={{ fontSize: 11, fontWeight: 700, color: "#374151" }}>{item.label}</span>
                    <span style={{ fontSize: 9, color: "#94a3b8", textAlign: "center" }}>{item.desc}</span>
                  </button>
                ))}
              </div>
            )}
          </>
        )}

        {/* Step: fill form */}
        {step === "form" && selectedRole && (
          <>
            <p style={{ fontSize: 13, color: "#64748b", margin: "8px 0 18px" }}>
              Fill in the details below. Our team will review your application within 24–48 hours.
            </p>
            <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
              {selectedRole.fields.map((field) => (
                <div key={field.key}>
                  <label style={{ fontSize: 12, fontWeight: 700, color: "#374151", display: "block", marginBottom: 6 }}>
                    {field.label}{field.required && <span style={{ color: "#ef4444", marginLeft: 2 }}>*</span>}
                  </label>
                  {field.type === "address_selector" ? (
                    <div>
                      <AddressSelector
                        value={addrSelection}
                        onChange={setAddrSelection}
                        required={field.required}
                      />
                      {selectedRole.role === "merchant" && (
                        <input
                          type="text"
                          placeholder="Street / House No."
                          value={streetAddress}
                          onChange={(e) => setStreetAddress(e.target.value)}
                          style={{ width: "100%", border: "1.5px solid #e2e8f0", borderRadius: 10, padding: "10px 12px", fontSize: 13, fontFamily: "inherit", outline: "none", boxSizing: "border-box", marginTop: 8 }}
                        />
                      )}
                    </div>
                  ) : field.type === "textarea" ? (
                    <textarea
                      placeholder={field.placeholder}
                      value={formValues[field.key] || ""}
                      onChange={(e) => setFormValues((prev) => ({ ...prev, [field.key]: e.target.value }))}
                      rows={3}
                      style={{
                        width: "100%", border: "1.5px solid #e2e8f0", borderRadius: 10,
                        padding: "10px 12px", fontSize: 13, fontFamily: "inherit",
                        resize: "vertical", outline: "none", boxSizing: "border-box",
                      }}
                    />
                  ) : (
                    <input
                      type={field.type || "text"}
                      placeholder={field.placeholder}
                      value={formValues[field.key] || ""}
                      onChange={(e) => setFormValues((prev) => ({ ...prev, [field.key]: e.target.value }))}
                      style={{
                        width: "100%", border: "1.5px solid #e2e8f0", borderRadius: 10,
                        padding: "10px 12px", fontSize: 13, fontFamily: "inherit",
                        outline: "none", boxSizing: "border-box",
                      }}
                    />
                  )}
                </div>
              ))}
            </div>
            {error && (
              <div style={{ background: "#fee2e2", borderRadius: 10, padding: "10px 14px", fontSize: 12, color: "#dc2626", marginTop: 12, fontWeight: 600 }}>
                {error}
              </div>
            )}
            <button
              onClick={handleSubmit}
              disabled={submitting}
              style={{
                width: "100%", marginTop: 20, padding: "14px", borderRadius: 14, border: "none",
                background: submitting ? "#e2e8f0" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`,
                color: submitting ? "#94a3b8" : "#fff", fontSize: 14, fontWeight: 800,
                cursor: submitting ? "not-allowed" : "pointer", fontFamily: "inherit",
              }}
            >
              {submitting ? "Submitting…" : "Submit Application"}
            </button>
          </>
        )}

        {/* Step: done */}
        {step === "done" && (
          <div style={{ textAlign: "center", padding: "28px 0 8px" }}>
            <div style={{ width: 64, height: 64, borderRadius: "50%", background: "#dcfce7", display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 16px" }}>
              <i className="fa-solid fa-check" style={{ fontSize: 28, color: "#16a34a" }} />
            </div>
            <h3 style={{ fontSize: 16, fontWeight: 800, color: "#0f172a", margin: "0 0 8px" }}>Application Received!</h3>
            <p style={{ fontSize: 13, color: "#64748b", lineHeight: 1.6 }}>
              Your <strong>{selectedRole?.label}</strong> application has been submitted. Our team will review it within 24–48 hours and notify you of the result.
            </p>
            <button
              onClick={onClose}
              style={{
                marginTop: 20, padding: "12px 28px", borderRadius: 12, border: "none",
                background: `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`,
                color: "#fff", fontSize: 14, fontWeight: 800, cursor: "pointer", fontFamily: "inherit",
              }}
            >
              Done
            </button>
          </div>
        )}
      </div>
    </div>
  );
}
