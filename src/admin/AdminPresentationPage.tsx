import { useState, useEffect, useCallback, type ChangeEvent } from "react";
import {
  Presentation,
  ChevronLeft,
  ChevronRight,
  Maximize2,
  Minimize2,
  Speaker,
  ListOrdered,
  HelpCircle,
  Layers,
  Download,
  Play,
  X,
  CheckCircle2,
} from "lucide-react";
import {
  SLIDES,
  QA_QUESTIONS,
  BACKUP_SLIDES,
  BRAND,
  Slide,
} from "../lib/presentationData";
import { STORY_SLIDES, StorySlide } from "../lib/presentationDataV2";
import { TOURISM_SLIDES, TourismSlide } from "../lib/presentationDataV3";
import CinematicSlideRenderer from "./CinematicSlideRenderer";
import InvestorStoryRenderer from "./InvestorStoryRenderer";
import TourismSlideRenderer from "./TourismSlideRenderer";
import { downloadOfflineDeck } from "./downloadOfflineDeck";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";
const GOLD = "#eab308";

type ViewMode = "deck" | "outline" | "qa" | "backup" | "checklist";
type DeckVersion = "v1" | "v2" | "v3";

const DECK_OPTIONS: { value: DeckVersion; label: string }[] = [
  { value: "v1", label: "V1 · Tech Deck" },
  { value: "v2", label: "V2 · Investor Story" },
  { value: "v3", label: "V3 · Calapan Tourism" },
];

export default function AdminPresentationPage() {
  const [current, setCurrent] = useState(0);
  const [mode, setMode] = useState<ViewMode>("deck");
  const [fullscreen, setFullscreen] = useState(false);
  const [showNotes, setShowNotes] = useState(false);
  const [deckVersion, setDeckVersion] = useState<DeckVersion>("v1");

  const slides =
    deckVersion === "v2" ? STORY_SLIDES : deckVersion === "v3" ? TOURISM_SLIDES : SLIDES;
  const slide = slides[current];
  const total = slides.length;

  const goNext = useCallback(() => {
    setCurrent((c) => Math.min(c + 1, total - 1));
  }, [total]);

  const goPrev = useCallback(() => {
    setCurrent((c) => Math.max(c - 1, 0));
  }, []);

  useEffect(() => {
    if (mode !== "deck") return;
    const handler = (e: KeyboardEvent) => {
      // Ignore key presses while typing in inputs / textareas / editable elements
      const target = e.target as HTMLElement | null;
      const tag = target?.tagName;
      if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT" || target?.isContentEditable) return;

      const isV2Presenting = (deckVersion === "v2" || deckVersion === "v3") && fullscreen;

      // Presentation remote support (V2 · Investor Story, presentation mode).
      // Standard Bluetooth/USB clickers emulate these keyboard keys.
      if (isV2Presenting) {
        // Space/Enter also activate a focused button natively — let it handle the click
        if (tag === "BUTTON" && (e.key === " " || e.key === "Enter")) return;
        if (e.key === "ArrowRight" || e.key === "PageDown" || e.key === " " || e.key === "Enter") {
          e.preventDefault();
          goNext();
          return;
        }
        if (e.key === "ArrowLeft" || e.key === "PageUp") {
          e.preventDefault();
          goPrev();
          return;
        }
      } else {
        // Base navigation for other deck modes
        if (e.key === "ArrowRight") goNext();
        if (e.key === "ArrowLeft") goPrev();
      }

      // Global deck shortcuts (all modes)
      if (e.key === "f") setFullscreen((f) => !f);
      if (e.key === "Escape") setFullscreen(false);
    };
    window.addEventListener("keydown", handler);
    return () => window.removeEventListener("keydown", handler);
  }, [mode, deckVersion, fullscreen, goNext, goPrev]);

  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        height: "100%",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
        background: "#f8fafc",
      }}
    >
      {/* Top bar */}
      <div
        style={{
          background: "#0f172a",
          padding: "0 24px",
          display: "flex",
          alignItems: "center",
          gap: 16,
          height: 56,
          flexShrink: 0,
        }}
      >
        <div
          style={{
            width: 32,
            height: 32,
            borderRadius: 9,
            background: `${GREEN}cc`,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          <Presentation size={16} color="#fff" />
        </div>
        <div>
          <div
            style={{
              fontSize: 13,
              fontWeight: 900,
              color: "#fff",
              lineHeight: 1,
            }}
          >
            Pitch Presentation
          </div>
          <div
            style={{
              fontSize: 10,
              color: "rgba(255,255,255,0.4)",
              marginTop: 1,
            }}
          >
            {BRAND.name} · {DECK_OPTIONS.find((option) => option.value === deckVersion)?.label}
          </div>
        </div>

        {/* Deck selector */}
        <label style={{ position: "relative", marginLeft: 16 }}>
          <span style={{ position: "absolute", width: 1, height: 1, padding: 0, margin: -1, overflow: "hidden", clip: "rect(0, 0, 0, 0)", whiteSpace: "nowrap", border: 0 }}>
            Select presentation
          </span>
          <select
            value={deckVersion}
            onChange={(event: ChangeEvent<HTMLSelectElement>) => {
              setDeckVersion(event.target.value as DeckVersion);
              setCurrent(0);
            }}
            style={{
              appearance: "none",
              minWidth: 172,
              padding: "8px 30px 8px 12px",
              border: "1px solid rgba(255,255,255,0.14)",
              borderRadius: 8,
              background: "#1e293b",
              color: "#fff",
              fontSize: 11,
              fontWeight: 700,
              cursor: "pointer",
              fontFamily: "inherit",
              outline: "none",
            }}
          >
            {DECK_OPTIONS.map((option) => (
              <option key={option.value} value={option.value} style={{ background: "#1e293b", color: "#fff" }}>
                {option.label}
              </option>
            ))}
          </select>
          <span aria-hidden="true" style={{ position: "absolute", right: 10, top: "50%", transform: "translateY(-50%)", color: "rgba(255,255,255,0.55)", pointerEvents: "none", fontSize: 10 }}>
            ▾
          </span>
        </label>

        {/* Mode tabs */}
        <div style={{ display: "flex", gap: 2, marginLeft: 24 }}>
          {(
            [
              { id: "deck", label: "Slides", icon: Presentation },
              { id: "outline", label: "Outline", icon: ListOrdered },
              { id: "qa", label: "Q&A", icon: HelpCircle },
              { id: "backup", label: "Backup", icon: Layers },
              { id: "checklist", label: "Checklist", icon: CheckCircle2 },
            ] as { id: ViewMode; label: string; icon: typeof Presentation }[]
          ).map((t) => {
            const Icon = t.icon;
            return (
              <button
                key={t.id}
                onClick={() => setMode(t.id)}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "6px 12px",
                  border: "none",
                  background: mode === t.id ? `${GREEN}cc` : "transparent",
                  color: mode === t.id ? "#fff" : "rgba(255,255,255,0.45)",
                  fontSize: 11,
                  fontWeight: 700,
                  borderRadius: 8,
                  cursor: "pointer",
                  fontFamily: "inherit",
                  transition: "all 0.15s",
                }}
              >
                <Icon size={12} />
                {t.label}
              </button>
            );
          })}
        </div>

        <div style={{ marginLeft: "auto", display: "flex", gap: 8 }}>
          {(deckVersion === "v2" || deckVersion === "v3") && (
            <button
              onClick={downloadOfflineDeck}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 6,
                padding: "6px 12px",
                border: "1px solid rgba(255,255,255,0.1)",
                background: "transparent",
                color: "rgba(255,255,255,0.5)",
                fontSize: 11,
                fontWeight: 700,
                borderRadius: 8,
                cursor: "pointer",
                fontFamily: "inherit",
              }}
            >
              <Download size={12} />
              Download Offline
            </button>
          )}
          <button
            onClick={() => setShowNotes((n) => !n)}
            style={{
              display: "flex",
              alignItems: "center",
              gap: 6,
              padding: "6px 12px",
              border: "1px solid rgba(255,255,255,0.1)",
              background: showNotes ? `${ORANGE}30` : "transparent",
              color: showNotes ? ORANGE : "rgba(255,255,255,0.5)",
              fontSize: 11,
              fontWeight: 700,
              borderRadius: 8,
              cursor: "pointer",
              fontFamily: "inherit",
            }}
          >
            <Speaker size={12} />
            Notes
          </button>
          <button
            onClick={() => setFullscreen((f) => !f)}
            style={{
              display: "flex",
              alignItems: "center",
              gap: 6,
              padding: "6px 12px",
              border: "1px solid rgba(255,255,255,0.1)",
              background: "transparent",
              color: "rgba(255,255,255,0.5)",
              fontSize: 11,
              fontWeight: 700,
              borderRadius: 8,
              cursor: "pointer",
              fontFamily: "inherit",
            }}
          >
            {fullscreen ? <Minimize2 size={12} /> : <Maximize2 size={12} />}
            {fullscreen ? "Exit" : "Present"}
          </button>
        </div>
      </div>

      {/* Content area */}
      {mode === "deck" && (
        <DeckView
          slide={slide}
          current={current}
          total={total}
          goNext={goNext}
          goPrev={goPrev}
          setCurrent={setCurrent}
          fullscreen={fullscreen}
          showNotes={showNotes}
          deckVersion={deckVersion}
          slides={slides}
        />
      )}

      {mode === "outline" && (
        <OutlineView setCurrent={(i) => { setCurrent(i); setMode("deck"); }} slides={slides} />
      )}

      {mode === "qa" && <QAView />}

      {mode === "backup" && <BackupView />}

      {mode === "checklist" && <ChecklistView />}
    </div>
  );
}

// ─── Deck View ──────────────────────────────────────────────────────────────

function DeckView({
  slide,
  current,
  total,
  goNext,
  goPrev,
  setCurrent,
  fullscreen,
  showNotes,
  deckVersion,
  slides,
}: {
  slide: Slide | StorySlide | TourismSlide;
  current: number;
  total: number;
  goNext: () => void;
  goPrev: () => void;
  setCurrent: (i: number) => void;
  fullscreen: boolean;
  showNotes: boolean;
  deckVersion: DeckVersion;
  slides: (Slide | StorySlide | TourismSlide)[];
}) {
  if (fullscreen) {
    return (
      <div
        style={{
          position: "fixed",
          inset: 0,
          zIndex: 9999,
          background: "#0f172a",
          display: "flex",
          flexDirection: "column",
        }}
      >
        <SlideRenderer slide={slide} fullscreen deckVersion={deckVersion} />
        {showNotes && (
          <div
            style={{
              padding: "16px 32px",
              background: "#1e293b",
              borderTop: "1px solid rgba(255,255,255,0.08)",
              maxHeight: 200,
              overflowY: "auto",
            }}
          >
            <div
              style={{
                fontSize: 10,
                fontWeight: 700,
                color: ORANGE,
                textTransform: "uppercase",
                letterSpacing: 1,
                marginBottom: 6,
              }}
            >
              Speaker Notes
            </div>
            <div
              style={{
                fontSize: 13,
                color: "rgba(255,255,255,0.7)",
                lineHeight: 1.6,
              }}
            >
              {slide.notes}
            </div>
          </div>
        )}
        <div
          style={{
            padding: "10px 24px",
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            background: "#0f172a",
            borderTop: "1px solid rgba(255,255,255,0.06)",
          }}
        >
          <button
            onClick={goPrev}
            disabled={current === 0}
            style={navBtn(current === 0)}
          >
            <ChevronLeft size={16} />
          </button>
          <span
            style={{
              fontSize: 12,
              fontWeight: 700,
              color: "rgba(255,255,255,0.5)",
            }}
          >
            {current + 1} / {total}
          </span>
          <button
            onClick={goNext}
            disabled={current === total - 1}
            style={navBtn(current === total - 1)}
          >
            <ChevronRight size={16} />
          </button>
        </div>
      </div>
    );
  }

  return (
    <div style={{ flex: 1, display: "flex", overflow: "hidden" }}>
      {/* Slide thumbnails sidebar */}
      <div
        style={{
          width: 180,
          flexShrink: 0,
          background: "#fff",
          borderRight: "1px solid #e2e8f0",
          overflowY: "auto",
          padding: "10px 8px",
        }}
      >
        <div
          style={{
            fontSize: 9,
            fontWeight: 700,
            color: "#94a3b8",
            textTransform: "uppercase",
            letterSpacing: 1,
            padding: "0 4px 8px",
          }}
        >
          {total} Slides
        </div>
        {slides.map((s, i) => (
          <button
            key={s.id}
            onClick={() => setCurrent(i)}
            style={{
              display: "flex",
              alignItems: "center",
              gap: 8,
              width: "100%",
              padding: "8px 10px",
              borderRadius: 8,
              border: "none",
              background: i === current ? `${GREEN}12` : "transparent",
              cursor: "pointer",
              marginBottom: 2,
              textAlign: "left",
              fontFamily: "inherit",
              transition: "background 0.1s",
            }}
          >
            <div
              style={{
                width: 22,
                height: 22,
                borderRadius: 6,
                background: i === current ? GREEN : "#f1f5f9",
                color: i === current ? "#fff" : "#94a3b8",
                fontSize: 10,
                fontWeight: 800,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                flexShrink: 0,
              }}
            >
              {i + 1}
            </div>
            <span
              style={{
                fontSize: 11,
                fontWeight: i === current ? 700 : 500,
                color: i === current ? "#0f172a" : "#64748b",
                whiteSpace: "nowrap",
                overflow: "hidden",
                textOverflow: "ellipsis",
              }}
            >
              {s.title}
            </span>
          </button>
        ))}
      </div>

      {/* Slide stage */}
      <div
        style={{
          flex: 1,
          display: "flex",
          flexDirection: "column",
          overflow: "hidden",
          padding: 20,
        }}
      >
        <div
          style={{
            flex: 1,
            borderRadius: 16,
            overflow: "hidden",
            border: "1px solid #e2e8f0",
            background: "#fff",
            boxShadow: "0 4px 24px rgba(0,0,0,0.06)",
            display: "flex",
            flexDirection: "column",
          }}
        >
          <SlideRenderer slide={slide} deckVersion={deckVersion} />
        </div>

        {/* Speaker notes */}
        {showNotes && (
          <div
            style={{
              marginTop: 12,
              padding: "14px 18px",
              background: "#fff",
              borderRadius: 12,
              border: "1px solid #e2e8f0",
              maxHeight: 140,
              overflowY: "auto",
            }}
          >
            <div
              style={{
                display: "flex",
                alignItems: "center",
                gap: 6,
                fontSize: 10,
                fontWeight: 700,
                color: ORANGE,
                textTransform: "uppercase",
                letterSpacing: 1,
                marginBottom: 6,
              }}
            >
              <Speaker size={12} />
              Speaker Notes
            </div>
            <div
              style={{ fontSize: 12, color: "#475569", lineHeight: 1.6 }}
            >
              {slide.notes}
            </div>
          </div>
        )}

        {/* Nav controls */}
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            marginTop: 12,
          }}
        >
          <button
            onClick={goPrev}
            disabled={current === 0}
            style={navBtn(current === 0)}
          >
            <ChevronLeft size={16} /> Previous
          </button>
          <span
            style={{
              fontSize: 12,
              fontWeight: 700,
              color: "#64748b",
            }}
          >
            Slide {current + 1} of {total}
          </span>
          <button
            onClick={goNext}
            disabled={current === total - 1}
            style={navBtn(current === total - 1)}
          >
            Next <ChevronRight size={16} />
          </button>
        </div>
      </div>
    </div>
  );
}

function navBtn(disabled: boolean): React.CSSProperties {
  return {
    display: "flex",
    alignItems: "center",
    gap: 6,
    padding: "8px 16px",
    borderRadius: 9,
    border: "1px solid #e2e8f0",
    background: disabled ? "#f8fafc" : "#fff",
    color: disabled ? "#cbd5e1" : "#0f172a",
    fontSize: 12,
    fontWeight: 700,
    cursor: disabled ? "not-allowed" : "pointer",
    fontFamily: "inherit",
    transition: "all 0.15s",
  };
}

// ─── Slide Renderer ─────────────────────────────────────────────────────────

function SlideRenderer({
  slide,
  fullscreen = false,
  deckVersion,
}: {
  slide: Slide | StorySlide | TourismSlide;
  fullscreen?: boolean;
  deckVersion: DeckVersion;
}) {
  if (deckVersion === "v2") {
    return <InvestorStoryRenderer slide={slide as StorySlide} fullscreen={fullscreen} />;
  }
  if (deckVersion === "v3") {
    return <TourismSlideRenderer slide={slide as TourismSlide} fullscreen={fullscreen} />;
  }
  return <CinematicSlideRenderer slide={slide as Slide} fullscreen={fullscreen} />;
}

// ─── Outline View ────────────────────────────────────────────────────────────

function OutlineView({
  setCurrent,
  slides,
}: {
  setCurrent: (i: number) => void;
  slides: (Slide | StorySlide | TourismSlide)[];
}) {
  return (
    <div
      style={{
        flex: 1,
        overflowY: "auto",
        padding: "24px 32px",
        maxWidth: 900,
      }}
    >
      <h3
        style={{
          fontSize: 18,
          fontWeight: 900,
          color: "#0f172a",
          marginBottom: 4,
        }}
      >
        Presentation Outline
      </h3>
      <p
        style={{
          fontSize: 13,
          color: "#64748b",
          marginBottom: 24,
        }}
      >
        {slides.length} slides · 5-minute pitch · Click any slide to jump to it
      </p>
      <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
        {slides.map((s, i) => (
          <button
            key={s.id}
            onClick={() => setCurrent(i)}
            style={{
              display: "flex",
              gap: 14,
              alignItems: "flex-start",
              padding: "14px 18px",
              borderRadius: 10,
              border: "1px solid #e2e8f0",
              background: "#fff",
              cursor: "pointer",
              fontFamily: "inherit",
              textAlign: "left",
              transition: "all 0.15s",
            }}
            onMouseEnter={(e) => {
              e.currentTarget.style.borderColor = GREEN;
              e.currentTarget.style.background = `${GREEN}05`;
            }}
            onMouseLeave={(e) => {
              e.currentTarget.style.borderColor = "#e2e8f0";
              e.currentTarget.style.background = "#fff";
            }}
          >
            <div
              style={{
                width: 28,
                height: 28,
                borderRadius: 8,
                background: `${GREEN}10`,
                color: GREEN,
                fontSize: 12,
                fontWeight: 800,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                flexShrink: 0,
              }}
            >
              {i + 1}
            </div>
            <div style={{ flex: 1 }}>
              <div
                style={{
                  fontSize: 14,
                  fontWeight: 800,
                  color: "#0f172a",
                }}
              >
                {s.title}
              </div>
              {s.subtitle && (
                <div
                  style={{
                    fontSize: 12,
                    color: "#64748b",
                    marginTop: 2,
                  }}
                >
                  {s.subtitle}
                </div>
              )}
              <div
                style={{
                  fontSize: 11,
                  color: "#94a3b8",
                  marginTop: 6,
                  lineHeight: 1.4,
                  display: "-webkit-box",
                  WebkitLineClamp: 2,
                  WebkitBoxOrient: "vertical",
                  overflow: "hidden",
                }}
              >
                {s.notes}
              </div>
            </div>
          </button>
        ))}
      </div>
    </div>
  );
}

// ─── Q&A View ───────────────────────────────────────────────────────────────

function QAView() {
  return (
    <div
      style={{
        flex: 1,
        overflowY: "auto",
        padding: "24px 32px",
        maxWidth: 900,
      }}
    >
      <h3
        style={{
          fontSize: 18,
          fontWeight: 900,
          color: "#0f172a",
          marginBottom: 4,
        }}
      >
        Q&A Preparation
      </h3>
      <p
        style={{
          fontSize: 13,
          color: "#64748b",
          marginBottom: 24,
        }}
      >
        {QA_QUESTIONS.length} likely judge questions with answers and evidence
      </p>
      <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
        {QA_QUESTIONS.map((qa, i) => (
          <div
            key={i}
            style={{
              padding: "16px 20px",
              borderRadius: 12,
              border: "1px solid #e2e8f0",
              background: "#fff",
            }}
          >
            <div style={{ display: "flex", gap: 12, alignItems: "flex-start" }}>
              <div
                style={{
                  width: 28,
                  height: 28,
                  borderRadius: 8,
                  background: GREEN,
                  color: "#fff",
                  fontSize: 12,
                  fontWeight: 800,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  flexShrink: 0,
                }}
              >
                {i + 1}
              </div>
              <div style={{ flex: 1 }}>
                <div
                  style={{
                    fontSize: 14,
                    fontWeight: 800,
                    color: "#0f172a",
                    marginBottom: 6,
                  }}
                >
                  {qa.q}
                </div>
                <div
                  style={{
                    fontSize: 13,
                    color: "#334155",
                    lineHeight: 1.5,
                    marginBottom: 8,
                  }}
                >
                  {qa.a}
                </div>
                <div
                  style={{
                    display: "flex",
                    gap: 8,
                    flexWrap: "wrap",
                  }}
                >
                  <span
                    style={{
                      fontSize: 10,
                      fontWeight: 700,
                      color: ORANGE,
                      background: `${ORANGE}10`,
                      padding: "3px 8px",
                      borderRadius: 6,
                    }}
                  >
                    Evidence: {qa.evidence}
                  </span>
                  <span
                    style={{
                      fontSize: 10,
                      fontWeight: 700,
                      color: GREEN,
                      background: `${GREEN}10`,
                      padding: "3px 8px",
                      borderRadius: 6,
                    }}
                  >
                    Ref: {qa.slide}
                  </span>
                </div>
              </div>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

// ─── Backup Slides View ─────────────────────────────────────────────────────

function BackupView() {
  return (
    <div
      style={{
        flex: 1,
        overflowY: "auto",
        padding: "24px 32px",
        maxWidth: 900,
      }}
    >
      <h3
        style={{
          fontSize: 18,
          fontWeight: 900,
          color: "#0f172a",
          marginBottom: 4,
        }}
      >
        Backup Slides
      </h3>
      <p
        style={{
          fontSize: 13,
          color: "#64748b",
          marginBottom: 24,
        }}
      >
        {BACKUP_SLIDES.length} backup slides for deep-dive questions
      </p>
      <div
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(auto-fit, minmax(260px, 1fr))",
          gap: 12,
        }}
      >
        {BACKUP_SLIDES.map((b, i) => (
          <div
            key={i}
            style={{
              padding: "18px 20px",
              borderRadius: 12,
              border: "1px solid #e2e8f0",
              background: "#fff",
            }}
          >
            <div
              style={{
                display: "flex",
                alignItems: "center",
                gap: 10,
                marginBottom: 10,
              }}
            >
              <div
                style={{
                  width: 32,
                  height: 32,
                  borderRadius: 8,
                  background: `${GREEN}10`,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                }}
              >
                <i
                  className={`fa-solid ${b.icon}`}
                  style={{ fontSize: 14, color: GREEN }}
                />
              </div>
              <span
                style={{
                  fontSize: 13,
                  fontWeight: 800,
                  color: "#0f172a",
                }}
              >
                {b.title}
              </span>
            </div>
            <p
              style={{
                fontSize: 12,
                color: "#64748b",
                lineHeight: 1.5,
                margin: 0,
              }}
            >
              {b.content}
            </p>
          </div>
        ))}
      </div>
    </div>
  );
}

// ─── Checklist View ─────────────────────────────────────────────────────────

function ChecklistView() {
  const items = [
    "Branding is consistent",
    "Logo is used correctly",
    "Colors match branding",
    "One idea per slide",
    "Visual-first design",
    "Images on every slide",
    "Minimal text",
    "Strong storytelling",
    "Competition-ready",
    "Investor-ready",
    "Uses actual application features",
    "Uses placeholders when screenshots missing",
    "Speaker notes included",
    "Q&A included",
    "Professional enough for national competitions",
  ];

  return (
    <div
      style={{
        flex: 1,
        overflowY: "auto",
        padding: "24px 32px",
        maxWidth: 700,
      }}
    >
      <h3
        style={{
          fontSize: 18,
          fontWeight: 900,
          color: "#0f172a",
          marginBottom: 4,
        }}
      >
        Final Quality Checklist
      </h3>
      <p
        style={{
          fontSize: 13,
          color: "#64748b",
          marginBottom: 24,
        }}
      >
        Verify every item before presenting
      </p>
      <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
        {items.map((item, i) => (
          <div
            key={i}
            style={{
              display: "flex",
              alignItems: "center",
              gap: 12,
              padding: "12px 18px",
              borderRadius: 10,
              border: "1px solid #dcfce7",
              background: "#f0fdf4",
            }}
          >
            <CheckCircle2 size={18} color="#16a34a" />
            <span
              style={{
                fontSize: 13,
                fontWeight: 600,
                color: "#0f172a",
              }}
            >
              {item}
            </span>
          </div>
        ))}
      </div>
    </div>
  );
}
