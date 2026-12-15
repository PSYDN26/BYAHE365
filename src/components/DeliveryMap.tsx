import { useEffect, useRef } from "react";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";
const LEAFLET_CDN = "https://unpkg.com/leaflet@1.9.4/dist/leaflet.js";

interface Marker {
  lat: number;
  lng: number;
  label: string;
  color: "green" | "orange" | "blue";
}

interface DeliveryMapProps {
  height?: number;
  markers: Marker[];
  riderLat?: number | null;
  riderLng?: number | null;
}

const COLOR_MAP: Record<string, string> = {
  green: GREEN,
  orange: ORANGE,
  blue: "#3b82f6",
};

function loadLeaflet(): Promise<any> {
  return new Promise((resolve, reject) => {
    const w = window as any;
    if (w.L) return resolve(w.L);
    const existing = document.querySelector(`script[src="${LEAFLET_CDN}"]`);
    if (existing) {
      existing.addEventListener("load", () => resolve(w.L));
      existing.addEventListener("error", reject);
      return;
    }
    const script = document.createElement("script");
    script.src = LEAFLET_CDN;
    script.onload = () => resolve(w.L);
    script.onerror = reject;
    document.head.appendChild(script);
  });
}

function coloredIcon(L: any, color: string, letter: string) {
  return L.divIcon({
    className: "",
    html: `<div style="width:32px;height:32px;border-radius:50% 50% 50% 0;transform:rotate(-45deg);background:${color};box-shadow:0 3px 8px rgba(0,0,0,0.25);display:flex;align-items:center;justify-content:center;"><span style="transform:rotate(45deg);color:white;font-size:13px;font-weight:900;font-family:'Plus Jakarta Sans',sans-serif;line-height:1;">${letter}</span></div>`,
    iconSize: [32, 32],
    iconAnchor: [16, 32],
  });
}

function riderIcon(L: any) {
  return L.divIcon({
    className: "",
    html: `<div style="width:36px;height:36px;border-radius:50%;background:${ORANGE};border:3px solid white;box-shadow:0 4px 12px rgba(247,148,29,0.5);display:flex;align-items:center;justify-content:center;"><i class="fa-solid fa-person-biking" style="color:white;font-size:14px;"></i></div>`,
    iconSize: [36, 36],
    iconAnchor: [18, 18],
  });
}

export default function DeliveryMap({ height = 220, markers, riderLat, riderLng }: DeliveryMapProps) {
  const containerRef = useRef<HTMLDivElement>(null);
  const mapRef = useRef<any>(null);
  const riderMarkerRef = useRef<any>(null);

  useEffect(() => {
    if (!containerRef.current || mapRef.current) return;

    let destroyed = false;

    loadLeaflet().then((L) => {
      if (destroyed || !containerRef.current || mapRef.current) return;

      const center: [number, number] = markers.length > 0
        ? [markers[0].lat, markers[0].lng]
        : [14.5995, 120.9842];

      const map = L.map(containerRef.current, { zoomControl: true, attributionControl: true }).setView(center, 14);
      mapRef.current = map;

      L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", {
        attribution: "© <a href='https://www.openstreetmap.org/copyright'>OpenStreetMap</a>",
        maxZoom: 18,
      }).addTo(map);

      const latlngs: [number, number][] = [];
      markers.forEach((m) => {
        const color = COLOR_MAP[m.color] ?? GREEN;
        const letter = m.label.charAt(0).toUpperCase();
        L.marker([m.lat, m.lng], { icon: coloredIcon(L, color, letter) })
          .addTo(map)
          .bindPopup(`<b>${m.label}</b>`);
        latlngs.push([m.lat, m.lng]);
      });

      if (riderLat != null && riderLng != null) {
        const rm = L.marker([riderLat, riderLng], { icon: riderIcon(L) }).addTo(map);
        riderMarkerRef.current = rm;
        latlngs.push([riderLat, riderLng]);
      }

      if (latlngs.length > 1) {
        map.fitBounds(L.latLngBounds(latlngs), { padding: [40, 40] });
      }
    });

    return () => {
      destroyed = true;
      if (mapRef.current) {
        mapRef.current.remove();
        mapRef.current = null;
        riderMarkerRef.current = null;
      }
    };
  }, []);

  useEffect(() => {
    if (riderLat == null || riderLng == null || !mapRef.current) return;
    loadLeaflet().then((L) => {
      if (!mapRef.current) return;
      if (riderMarkerRef.current) {
        riderMarkerRef.current.setLatLng([riderLat, riderLng]);
      } else {
        const rm = L.marker([riderLat, riderLng], { icon: riderIcon(L) }).addTo(mapRef.current);
        riderMarkerRef.current = rm;
      }
    });
  }, [riderLat, riderLng]);

  return (
    <div
      ref={containerRef}
      style={{ width: "100%", height, overflow: "hidden", zIndex: 0 }}
    />
  );
}
