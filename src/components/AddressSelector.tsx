import { useState, useEffect, useCallback } from "react";
import {
  getRegions,
  getProvinces,
  getCities,
  getBarangays,
  type Region,
  type Province,
  type City,
  type Barangay,
} from "../lib/addressApi";

export interface AddressSelection {
  region: Region | null;
  province: Province | null;
  city: City | null;
  barangay: Barangay | null;
}

interface Props {
  value?: Partial<AddressSelection>;
  onChange: (selection: AddressSelection) => void;
  required?: boolean;
  disabled?: boolean;
  className?: string;
}

const selectStyle: React.CSSProperties = {
  width: "100%",
  padding: "10px 12px",
  border: "1.5px solid #e2e8f0",
  borderRadius: 10,
  fontSize: 14,
  color: "#0f172a",
  background: "#fff",
  appearance: "none",
  backgroundImage:
    "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='16' height='16' viewBox='0 0 24 24' fill='none' stroke='%2364748b' stroke-width='2'%3E%3Cpath d='M6 9l6 6 6-6'/%3E%3C/svg%3E\")",
  backgroundRepeat: "no-repeat",
  backgroundPosition: "right 10px center",
  paddingRight: 32,
  cursor: "pointer",
  outline: "none",
  transition: "border-color 0.15s",
  fontFamily: "inherit",
};

const disabledStyle: React.CSSProperties = {
  ...selectStyle,
  background: "#f8fafc",
  color: "#94a3b8",
  cursor: "not-allowed",
};

const labelStyle: React.CSSProperties = {
  display: "block",
  fontSize: 12,
  fontWeight: 700,
  color: "#64748b",
  marginBottom: 6,
  textTransform: "uppercase",
  letterSpacing: "0.05em",
};

function SelectField({
  label,
  value,
  onChange,
  options,
  placeholder,
  loading,
  disabled,
  required,
}: {
  label: string;
  value: string;
  onChange: (v: string) => void;
  options: { id: string; name: string; suffix?: string }[];
  placeholder: string;
  loading: boolean;
  disabled: boolean;
  required?: boolean;
}) {
  const isDisabled = disabled || loading;
  return (
    <div style={{ marginBottom: 12 }}>
      <label style={labelStyle}>
        {label}
        {required && <span style={{ color: "#ef4444", marginLeft: 2 }}>*</span>}
      </label>
      <div style={{ position: "relative" }}>
        <select
          value={value}
          onChange={(e) => onChange(e.target.value)}
          disabled={isDisabled}
          style={isDisabled ? disabledStyle : selectStyle}
          required={required}
        >
          <option value="">{loading ? "Loading..." : placeholder}</option>
          {options.map((o) => (
            <option key={o.id} value={o.id}>
              {o.name}
              {o.suffix ? ` ${o.suffix}` : ""}
            </option>
          ))}
        </select>
      </div>
    </div>
  );
}

export default function AddressSelector({
  value,
  onChange,
  required,
  disabled,
}: Props) {
  const [regions, setRegions] = useState<Region[]>([]);
  const [provinces, setProvinces] = useState<Province[]>([]);
  const [cities, setCities] = useState<City[]>([]);
  const [barangays, setBarangays] = useState<Barangay[]>([]);

  const [selectedRegionId, setSelectedRegionId] = useState(value?.region?.id ?? "");
  const [selectedProvinceId, setSelectedProvinceId] = useState(value?.province?.id ?? "");
  const [selectedCityId, setSelectedCityId] = useState(value?.city?.id ?? "");
  const [selectedBarangayId, setSelectedBarangayId] = useState(value?.barangay?.id ?? "");

  const [loadingRegions, setLoadingRegions] = useState(false);
  const [loadingProvinces, setLoadingProvinces] = useState(false);
  const [loadingCities, setLoadingCities] = useState(false);
  const [loadingBarangays, setLoadingBarangays] = useState(false);

  useEffect(() => {
    setLoadingRegions(true);
    getRegions()
      .then(setRegions)
      .finally(() => setLoadingRegions(false));
  }, []);

  useEffect(() => {
    if (!selectedRegionId) {
      setProvinces([]);
      setCities([]);
      setBarangays([]);
      setSelectedProvinceId("");
      setSelectedCityId("");
      setSelectedBarangayId("");
      return;
    }
    setLoadingProvinces(true);
    getProvinces(selectedRegionId)
      .then(setProvinces)
      .finally(() => setLoadingProvinces(false));
  }, [selectedRegionId]);

  useEffect(() => {
    if (!selectedProvinceId) {
      setCities([]);
      setBarangays([]);
      setSelectedCityId("");
      setSelectedBarangayId("");
      return;
    }
    setLoadingCities(true);
    getCities(selectedProvinceId)
      .then(setCities)
      .finally(() => setLoadingCities(false));
  }, [selectedProvinceId]);

  useEffect(() => {
    if (!selectedCityId) {
      setBarangays([]);
      setSelectedBarangayId("");
      return;
    }
    setLoadingBarangays(true);
    getBarangays(selectedCityId)
      .then(setBarangays)
      .finally(() => setLoadingBarangays(false));
  }, [selectedCityId]);

  const emit = useCallback(
    (regionId: string, provinceId: string, cityId: string, barangayId: string) => {
      onChange({
        region: regions.find((r) => r.id === regionId) ?? null,
        province: provinces.find((p) => p.id === provinceId) ?? null,
        city: cities.find((c) => c.id === cityId) ?? null,
        barangay: barangays.find((b) => b.id === barangayId) ?? null,
      });
    },
    [regions, provinces, cities, barangays, onChange],
  );

  const handleRegion = (id: string) => {
    setSelectedRegionId(id);
    setSelectedProvinceId("");
    setSelectedCityId("");
    setSelectedBarangayId("");
    emit(id, "", "", "");
  };

  const handleProvince = (id: string) => {
    setSelectedProvinceId(id);
    setSelectedCityId("");
    setSelectedBarangayId("");
    emit(selectedRegionId, id, "", "");
  };

  const handleCity = (id: string) => {
    setSelectedCityId(id);
    setSelectedBarangayId("");
    emit(selectedRegionId, selectedProvinceId, id, "");
  };

  const handleBarangay = (id: string) => {
    setSelectedBarangayId(id);
    emit(selectedRegionId, selectedProvinceId, selectedCityId, id);
  };

  return (
    <div>
      <SelectField
        label="Region"
        value={selectedRegionId}
        onChange={handleRegion}
        options={regions}
        placeholder="Select region"
        loading={loadingRegions}
        disabled={!!disabled}
        required={required}
      />
      <SelectField
        label="Province"
        value={selectedProvinceId}
        onChange={handleProvince}
        options={provinces}
        placeholder={selectedRegionId ? "Select province" : "Select region first"}
        loading={loadingProvinces}
        disabled={!!disabled || !selectedRegionId}
        required={required}
      />
      <SelectField
        label="City / Municipality"
        value={selectedCityId}
        onChange={handleCity}
        options={cities.map((c) => ({
          id: c.id,
          name: c.name,
          suffix: c.is_city ? "(City)" : "(Municipality)",
        }))}
        placeholder={selectedProvinceId ? "Select city/municipality" : "Select province first"}
        loading={loadingCities}
        disabled={!!disabled || !selectedProvinceId}
        required={required}
      />
      <SelectField
        label="Barangay"
        value={selectedBarangayId}
        onChange={handleBarangay}
        options={barangays}
        placeholder={selectedCityId ? "Select barangay" : "Select city first"}
        loading={loadingBarangays}
        disabled={!!disabled || !selectedCityId}
        required={required}
      />
    </div>
  );
}
