import { useState, useRef, useEffect } from "react";
import * as ticketsApi from "../lib/ticketsApi";

const GREEN = "#0F5C4D";

type ScanResult = Awaited<ReturnType<typeof ticketsApi.validateTicket>>;

export default function OrganizerScannerPage() {
  const [mode, setMode] = useState<"camera" | "manual">("camera");
  const [result, setResult] = useState<ScanResult | null>(null);
  const [manualCode, setManualCode] = useState("");
  const [checking, setChecking] = useState(false);
  const [cameraError, setCameraError] = useState("");
  const videoRef = useRef<HTMLVideoElement>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const intervalRef = useRef<ReturnType<typeof setInterval> | null>(null);
  const resultTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  const apiMissing = !import.meta.env.VITE_TICKETS_API;

  useEffect(() => {
    if (mode === "camera") startCamera();
    return () => stopCamera();
  }, [mode]);

  async function startCamera() {
    setCameraError("");
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" } });
      streamRef.current = stream;
      if (videoRef.current) {
        videoRef.current.srcObject = stream;
        videoRef.current.play();
      }
      startBarcodeDetection();
    } catch {
      setCameraError("Camera access denied. Use manual entry below.");
    }
  }

  function stopCamera() {
    if (intervalRef.current) clearInterval(intervalRef.current);
    if (streamRef.current) {
      streamRef.current.getTracks().forEach((t) => t.stop());
      streamRef.current = null;
    }
  }

  function startBarcodeDetection() {
    if (!("BarcodeDetector" in window)) return;
    // @ts-expect-error BarcodeDetector not in lib types
    const detector = new window.BarcodeDetector({ formats: ["qr_code"] });
    intervalRef.current = setInterval(async () => {
      if (!videoRef.current || videoRef.current.readyState < 2) return;
      try {
        const barcodes = await detector.detect(videoRef.current);
        if (barcodes.length > 0) {
          const code = barcodes[0].rawValue as string;
          if (code) await validateCode(code);
        }
      } catch { /* silent */ }
    }, 800);
  }

  async function validateCode(code: string) {
    if (checking || !code.trim()) return;
    if (apiMissing) {
      setResult({ valid: false, reason: "API not configured" });
      return;
    }
    if (intervalRef.current) clearInterval(intervalRef.current);
    setChecking(true);
    try {
      const data = await ticketsApi.validateTicket(code);
      setResult(data);
    } catch {
      setResult({ valid: false, reason: "network_error" });
    } finally {
      setChecking(false);
      if (resultTimerRef.current) clearTimeout(resultTimerRef.current);
      resultTimerRef.current = setTimeout(() => {
        setResult(null);
        if (mode === "camera") startBarcodeDetection();
      }, 4000);
    }
  }

  function handleManualSubmit(e: React.FormEvent) {
    e.preventDefault();
    validateCode(manualCode.trim());
    setManualCode("");
  }

  const REASON_LABEL: Record<string, string> = {
    already_used: "Ticket already used",
    cancelled: "Booking was cancelled",
    network_error: "Network error — try again",
    "API not configured": "API not connected",
  };

  return (
    <div style={{ minHeight: "100vh", background: "#0f172a", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", flexDirection: "column" }}>
      <div style={{ padding: "24px 20px 16px", flexShrink: 0 }}>
        <h1 style={{ fontSize: 20, fontWeight: 900, color: "#fff", margin: 0 }}>QR Scanner</h1>
        <p style={{ fontSize: 12, color: "rgba(255,255,255,0.45)", margin: "3px 0 0" }}>Scan or enter a ticket QR code</p>
      </div>

      <div style={{ display: "flex", gap: 4, padding: "0 20px 16px", flexShrink: 0 }}>
        {(["camera", "manual"] as const).map((m) => (
          <button
            key={m}
            onClick={() => setMode(m)}
            style={{
              flex: 1, padding: "8px", borderRadius: 10, border: "none",
              background: mode === m ? GREEN : "rgba(255,255,255,0.08)",
              color: mode === m ? "#fff" : "rgba(255,255,255,0.5)",
              fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit",
            }}
          >
            <i className={`fa-solid ${m === "camera" ? "fa-camera" : "fa-keyboard"}`} style={{ marginRight: 6, fontSize: 11 }} />
            {m === "camera" ? "Camera" : "Manual"}
          </button>
        ))}
      </div>

      {mode === "camera" && (
        <div style={{ flex: 1, position: "relative", margin: "0 20px", borderRadius: 24, overflow: "hidden", maxHeight: 380 }}>
          {cameraError ? (
            <div style={{ background: "rgba(255,255,255,0.06)", height: 280, borderRadius: 24, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 12 }}>
              <i className="fa-solid fa-camera-slash" style={{ fontSize: 32, color: "rgba(255,255,255,0.3)" }} />
              <p style={{ color: "rgba(255,255,255,0.5)", fontSize: 13, textAlign: "center", padding: "0 20px" }}>{cameraError}</p>
            </div>
          ) : (
            <>
              <video ref={videoRef} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} muted playsInline />
              <div style={{ position: "absolute", inset: 0, display: "flex", alignItems: "center", justifyContent: "center", pointerEvents: "none" }}>
                <div style={{ width: 200, height: 200, position: "relative" }}>
                  {["top-left", "top-right", "bottom-left", "bottom-right"].map((corner) => {
                    const isTop = corner.startsWith("top");
                    const isLeft = corner.endsWith("left");
                    return (
                      <div
                        key={corner}
                        style={{
                          position: "absolute", width: 28, height: 28,
                          top: isTop ? 0 : undefined, bottom: !isTop ? 0 : undefined,
                          left: isLeft ? 0 : undefined, right: !isLeft ? 0 : undefined,
                          borderTop: isTop ? `3px solid ${GREEN}` : "none",
                          borderBottom: !isTop ? `3px solid ${GREEN}` : "none",
                          borderLeft: isLeft ? `3px solid ${GREEN}` : "none",
                          borderRight: !isLeft ? `3px solid ${GREEN}` : "none",
                          borderRadius: isTop && isLeft ? "8px 0 0 0" : isTop ? "0 8px 0 0" : isLeft ? "0 0 0 8px" : "0 0 8px 0",
                        }}
                      />
                    );
                  })}
                </div>
              </div>
              {checking && (
                <div style={{ position: "absolute", inset: 0, background: "rgba(0,0,0,0.4)", display: "flex", alignItems: "center", justifyContent: "center" }}>
                  <i className="fa-solid fa-circle-notch fa-spin" style={{ fontSize: 32, color: "#fff" }} />
                </div>
              )}
            </>
          )}
        </div>
      )}

      {mode === "manual" && (
        <div style={{ padding: "0 20px", flex: 1 }}>
          <form onSubmit={handleManualSubmit}>
            <div style={{ background: "rgba(255,255,255,0.06)", borderRadius: 18, padding: 20 }}>
              <label style={{ fontSize: 12, fontWeight: 700, color: "rgba(255,255,255,0.6)", display: "block", marginBottom: 10, textTransform: "uppercase", letterSpacing: 0.5 }}>
                QR Code Value
              </label>
              <input
                type="text"
                value={manualCode}
                onChange={(e) => setManualCode(e.target.value)}
                placeholder="Paste or type the QR code string"
                style={{
                  width: "100%", background: "rgba(255,255,255,0.08)", border: "1.5px solid rgba(255,255,255,0.12)",
                  borderRadius: 12, padding: "12px 14px", color: "#fff", fontSize: 13,
                  fontFamily: "inherit", outline: "none", boxSizing: "border-box",
                }}
              />
              <button
                type="submit"
                disabled={!manualCode.trim() || checking}
                style={{
                  width: "100%", marginTop: 14, padding: "13px", borderRadius: 14, border: "none",
                  background: !manualCode.trim() ? "rgba(255,255,255,0.08)" : `linear-gradient(135deg, ${GREEN} 0%, #1a7a67 100%)`,
                  color: !manualCode.trim() ? "rgba(255,255,255,0.3)" : "#fff",
                  fontSize: 14, fontWeight: 800, cursor: manualCode.trim() ? "pointer" : "not-allowed", fontFamily: "inherit",
                }}
              >
                {checking ? "Checking…" : "Validate"}
              </button>
            </div>
          </form>
        </div>
      )}

      {result && (
        <div
          style={{ position: "fixed", inset: 0, zIndex: 100, background: "rgba(0,0,0,0.7)", backdropFilter: "blur(8px)", display: "flex", alignItems: "center", justifyContent: "center", padding: 24 }}
          onClick={() => setResult(null)}
        >
          <div style={{ width: "100%", maxWidth: 340, background: "#fff", borderRadius: 24, padding: 28, textAlign: "center" }} onClick={(e) => e.stopPropagation()}>
            <div style={{ width: 72, height: 72, borderRadius: "50%", background: result.valid ? "#dcfce7" : "#fee2e2", display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 16px" }}>
              <i className={`fa-solid ${result.valid ? "fa-circle-check" : "fa-circle-xmark"}`} style={{ fontSize: 34, color: result.valid ? "#16a34a" : "#dc2626" }} />
            </div>
            <div style={{ fontSize: 20, fontWeight: 900, color: "#0f172a", marginBottom: 6 }}>
              {result.valid ? "Valid Ticket!" : "Invalid Ticket"}
            </div>
            {result.valid ? (
              <div style={{ fontSize: 13, color: "#475569", lineHeight: 1.7 }}>
                <strong style={{ color: "#0f172a" }}>{result.event_title}</strong><br />
                {result.ticket_type_name} · {result.quantity}x<br />
                <span style={{ fontSize: 11, color: "#94a3b8" }}>{result.customer_byahe_id}</span>
              </div>
            ) : (
              <div style={{ fontSize: 13, color: "#64748b" }}>
                {REASON_LABEL[result.reason ?? ""] ?? "Ticket not found or invalid"}
              </div>
            )}
            <button onClick={() => setResult(null)} style={{ marginTop: 20, padding: "10px 28px", borderRadius: 12, border: "none", background: result.valid ? GREEN : "#dc2626", color: "#fff", fontSize: 13, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>
              {result.valid ? "Done" : "Dismiss"}
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
