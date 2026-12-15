import { useState, useRef, useEffect, useCallback } from 'react';
import { MODULES, ArchModule } from '../../lib/architectureRegistry';

const CANVAS_W = 1400;
const CANVAS_H = 760;

const STATUS_COLOR: Record<string, string> = {
  live: '#16a34a',
  beta: '#d97706',
  planned: '#94a3b8',
};

const STATUS_BG: Record<string, string> = {
  live: '#dcfce7',
  beta: '#fef3c7',
  planned: '#f1f5f9',
};

interface Props {
  selectedId: string | null;
  onSelect: (id: string) => void;
}

// Build connection edges from module dependencies
function buildEdges(): Array<{ from: string; to: string }> {
  const edges: Array<{ from: string; to: string }> = [];
  MODULES.forEach(m => {
    m.dependencies.forEach(dep => {
      edges.push({ from: dep, to: m.id });
    });
  });
  return edges;
}

export default function EcosystemCanvas({ selectedId, onSelect }: Props) {
  const containerRef = useRef<HTMLDivElement>(null);
  const [transform, setTransform] = useState({ x: 0, y: 0, scale: 0.85 });
  const [isPanning, setIsPanning] = useState(false);
  const panStart = useRef({ x: 0, y: 0, tx: 0, ty: 0 });
  const [hoveredId, setHoveredId] = useState<string | null>(null);

  const edges = buildEdges();

  // Map module id → position
  const pos = Object.fromEntries(MODULES.map(m => [m.id, m.position]));

  const handleWheel = useCallback((e: WheelEvent) => {
    e.preventDefault();
    setTransform(t => {
      const delta = e.deltaY < 0 ? 0.1 : -0.1;
      const next = Math.min(2, Math.max(0.3, t.scale + delta));
      return { ...t, scale: next };
    });
  }, []);

  useEffect(() => {
    const el = containerRef.current;
    if (!el) return;
    el.addEventListener('wheel', handleWheel, { passive: false });
    return () => el.removeEventListener('wheel', handleWheel);
  }, [handleWheel]);

  function onMouseDown(e: React.MouseEvent) {
    if ((e.target as HTMLElement).closest('[data-node]')) return;
    setIsPanning(true);
    panStart.current = { x: e.clientX, y: e.clientY, tx: transform.x, ty: transform.y };
  }

  function onMouseMove(e: React.MouseEvent) {
    if (!isPanning) return;
    const dx = e.clientX - panStart.current.x;
    const dy = e.clientY - panStart.current.y;
    setTransform(t => ({ ...t, x: panStart.current.tx + dx, y: panStart.current.ty + dy }));
  }

  function onMouseUp() { setIsPanning(false); }

  function resetView() { setTransform({ x: 0, y: 0, scale: 0.85 }); }

  return (
    <div style={{ position: 'relative', width: '100%', height: '100%', background: '#0f172a', overflow: 'hidden', borderRadius: 16 }}>
      {/* Controls */}
      <div style={{ position: 'absolute', top: 16, right: 16, zIndex: 20, display: 'flex', flexDirection: 'column', gap: 6 }}>
        {[
          { icon: 'fa-plus', action: () => setTransform(t => ({ ...t, scale: Math.min(2, t.scale + 0.15) })) },
          { icon: 'fa-minus', action: () => setTransform(t => ({ ...t, scale: Math.max(0.3, t.scale - 0.15) })) },
          { icon: 'fa-compress', action: resetView },
        ].map(({ icon, action }) => (
          <button key={icon} onClick={action} style={{ width: 34, height: 34, borderRadius: 8, border: '1px solid rgba(255,255,255,0.12)', background: 'rgba(255,255,255,0.06)', color: 'rgba(255,255,255,0.6)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', backdropFilter: 'blur(8px)' }}>
            <i className={`fa-solid ${icon}`} style={{ fontSize: 12 }} />
          </button>
        ))}
      </div>

      {/* Legend */}
      <div style={{ position: 'absolute', bottom: 16, left: 16, zIndex: 20, display: 'flex', gap: 16, padding: '8px 14px', background: 'rgba(255,255,255,0.05)', borderRadius: 10, border: '1px solid rgba(255,255,255,0.08)', backdropFilter: 'blur(8px)' }}>
        {Object.entries(STATUS_COLOR).map(([status, color]) => (
          <div key={status} style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <div style={{ width: 8, height: 8, borderRadius: '50%', background: color }} />
            <span style={{ fontSize: 11, color: 'rgba(255,255,255,0.45)', fontWeight: 600, textTransform: 'capitalize' }}>{status}</span>
          </div>
        ))}
      </div>

      {/* Scale indicator */}
      <div style={{ position: 'absolute', bottom: 16, right: 16, zIndex: 20, padding: '4px 10px', background: 'rgba(255,255,255,0.05)', borderRadius: 6, fontSize: 11, color: 'rgba(255,255,255,0.35)', border: '1px solid rgba(255,255,255,0.08)' }}>
        {Math.round(transform.scale * 100)}%
      </div>

      {/* Hint */}
      <div style={{ position: 'absolute', top: 16, left: 16, zIndex: 20, padding: '6px 12px', background: 'rgba(255,255,255,0.05)', borderRadius: 8, fontSize: 11, color: 'rgba(255,255,255,0.3)', border: '1px solid rgba(255,255,255,0.06)' }}>
        <i className="fa-solid fa-hand-pointer" style={{ marginRight: 6 }} />
        Drag to pan · Scroll to zoom · Click module to explore
      </div>

      {/* Canvas */}
      <div
        ref={containerRef}
        style={{ width: '100%', height: '100%', cursor: isPanning ? 'grabbing' : 'grab', userSelect: 'none' }}
        onMouseDown={onMouseDown}
        onMouseMove={onMouseMove}
        onMouseUp={onMouseUp}
        onMouseLeave={onMouseUp}
      >
        <div style={{ transformOrigin: 'center center', transform: `translate(${transform.x}px, ${transform.y}px) scale(${transform.scale})`, position: 'relative', width: CANVAS_W, height: CANVAS_H, margin: 'auto', top: '50%', marginTop: -(CANVAS_H / 2) }}>

          {/* SVG Relationship Lines */}
          <svg style={{ position: 'absolute', inset: 0, width: CANVAS_W, height: CANVAS_H, overflow: 'visible', pointerEvents: 'none' }}>
            <defs>
              <marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto">
                <path d="M 0 0 L 10 5 L 0 10 z" fill="rgba(148,163,184,0.4)" />
              </marker>
            </defs>
            {edges.map(({ from, to }, i) => {
              const f = pos[from], t = pos[to];
              if (!f || !t) return null;
              const fx = f.x + 80, fy = f.y + 36;
              const tx2 = t.x + 80, ty = t.y + 36;
              const isHighlighted = from === (selectedId || hoveredId) || to === (selectedId || hoveredId);
              return (
                <line
                  key={i}
                  x1={fx} y1={fy} x2={tx2} y2={ty}
                  stroke={isHighlighted ? 'rgba(148,163,184,0.7)' : 'rgba(148,163,184,0.15)'}
                  strokeWidth={isHighlighted ? 1.5 : 1}
                  strokeDasharray={isHighlighted ? '4 3' : '3 4'}
                  markerEnd="url(#arrow)"
                />
              );
            })}
          </svg>

          {/* Module Nodes */}
          {MODULES.map(module => {
            const isSelected = selectedId === module.id;
            const isHovered = hoveredId === module.id;
            const isActive = isSelected || isHovered;
            const isLive = module.status === 'live';

            return (
              <div
                key={module.id}
                data-node="true"
                onClick={() => onSelect(module.id)}
                onMouseEnter={() => setHoveredId(module.id)}
                onMouseLeave={() => setHoveredId(null)}
                style={{
                  position: 'absolute',
                  left: module.position.x,
                  top: module.position.y,
                  width: 160,
                  cursor: 'pointer',
                  transition: 'transform 0.15s',
                  transform: isActive ? 'translateY(-3px)' : 'none',
                  zIndex: isActive ? 10 : 1,
                }}
              >
                <div style={{
                  background: isSelected ? module.color : isActive ? 'rgba(255,255,255,0.1)' : 'rgba(255,255,255,0.05)',
                  border: `2px solid ${isSelected ? module.color : isActive ? 'rgba(255,255,255,0.25)' : 'rgba(255,255,255,0.1)'}`,
                  borderRadius: 14,
                  padding: '14px 16px',
                  backdropFilter: 'blur(10px)',
                  boxShadow: isSelected ? `0 0 0 3px ${module.color}44, 0 8px 24px rgba(0,0,0,0.4)` : isActive ? '0 4px 20px rgba(0,0,0,0.3)' : 'none',
                  transition: 'all 0.15s',
                }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 8 }}>
                    <div style={{ width: 36, height: 36, borderRadius: 10, background: isSelected ? 'rgba(255,255,255,0.2)' : `${module.color}22`, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
                      <i className={`fa-solid ${module.icon}`} style={{ fontSize: 16, color: isSelected ? '#fff' : module.color }} />
                    </div>
                    <div>
                      <div style={{ fontSize: 12, fontWeight: 800, color: isSelected ? '#fff' : 'rgba(255,255,255,0.9)', lineHeight: 1.2, marginBottom: 2 }}>{module.name}</div>
                      <div style={{ display: 'inline-flex', alignItems: 'center', gap: 4, padding: '2px 6px', borderRadius: 4, background: isSelected ? 'rgba(255,255,255,0.2)' : STATUS_BG[module.status], }}>
                        <div style={{ width: 5, height: 5, borderRadius: '50%', background: STATUS_COLOR[module.status] }} />
                        <span style={{ fontSize: 9, fontWeight: 700, color: isSelected ? '#fff' : STATUS_COLOR[module.status], textTransform: 'uppercase', letterSpacing: 0.5 }}>{module.status}</span>
                      </div>
                    </div>
                  </div>
                  {isLive && (
                    <div style={{ display: 'flex', gap: 8 }}>
                      {module.functions.length > 0 && (
                        <div style={{ display: 'flex', alignItems: 'center', gap: 4, fontSize: 10, color: isSelected ? 'rgba(255,255,255,0.7)' : 'rgba(255,255,255,0.35)', fontWeight: 600 }}>
                          <i className="fa-solid fa-bolt" style={{ fontSize: 9 }} />
                          {module.functions.length} fn
                        </div>
                      )}
                      {module.tables.length > 0 && (
                        <div style={{ display: 'flex', alignItems: 'center', gap: 4, fontSize: 10, color: isSelected ? 'rgba(255,255,255,0.7)' : 'rgba(255,255,255,0.35)', fontWeight: 600 }}>
                          <i className="fa-solid fa-table" style={{ fontSize: 9 }} />
                          {module.tables.length} tbl
                        </div>
                      )}
                      {module.screens.length > 0 && (
                        <div style={{ display: 'flex', alignItems: 'center', gap: 4, fontSize: 10, color: isSelected ? 'rgba(255,255,255,0.7)' : 'rgba(255,255,255,0.35)', fontWeight: 600 }}>
                          <i className="fa-solid fa-display" style={{ fontSize: 9 }} />
                          {module.screens.length} pg
                        </div>
                      )}
                    </div>
                  )}
                  {!isLive && (
                    <div style={{ fontSize: 10, color: isSelected ? 'rgba(255,255,255,0.5)' : 'rgba(255,255,255,0.2)', fontWeight: 500 }}>Coming soon</div>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}
