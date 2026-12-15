import { useState } from 'react';
import { TABLES, MODULES, ArchTable } from '../../lib/architectureRegistry';

function Pill({ color, bg, children }: { color: string; bg: string; children: React.ReactNode }) {
  return <span style={{ background: bg, color, fontSize: 10, fontWeight: 700, padding: '2px 8px', borderRadius: 5, whiteSpace: 'nowrap' }}>{children}</span>;
}

const MODULE_COLOR: Record<string, string> = Object.fromEntries(MODULES.map(m => [m.id, m.color]));

export default function DatabaseExplorer() {
  const [selectedId, setSelectedId] = useState<string | null>(TABLES[0]?.id ?? null);
  const [search, setSearch] = useState('');
  const [view, setView] = useState<'list' | 'er'>('list');

  const filtered = TABLES.filter(t =>
    t.name.toLowerCase().includes(search.toLowerCase()) ||
    t.description.toLowerCase().includes(search.toLowerCase())
  );
  const selected = TABLES.find(t => t.id === selectedId);

  return (
    <div style={{ display: 'flex', height: '100%', fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Left sidebar */}
      <div style={{ width: 260, flexShrink: 0, borderRight: '1px solid #e2e8f0', display: 'flex', flexDirection: 'column', background: '#fff' }}>
        <div style={{ padding: '16px 16px 12px', borderBottom: '1px solid #f1f5f9' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 10 }}>
            <div style={{ fontSize: 13, fontWeight: 800, color: '#0f172a' }}>Tables</div>
            <span style={{ fontSize: 10, fontWeight: 700, background: '#f1f5f9', color: '#64748b', padding: '2px 7px', borderRadius: 5 }}>{TABLES.length}</span>
            <button onClick={() => setView(view === 'list' ? 'er' : 'list')} style={{ marginLeft: 'auto', fontSize: 10, fontWeight: 700, color: view === 'er' ? '#7c3aed' : '#94a3b8', background: view === 'er' ? '#f5f3ff' : 'transparent', border: `1px solid ${view === 'er' ? '#7c3aed' : '#e2e8f0'}`, borderRadius: 6, padding: '3px 8px', cursor: 'pointer', fontFamily: 'inherit' }}>
              {view === 'er' ? 'List View' : 'ER View'}
            </button>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: 8, padding: '0 10px', gap: 6, height: 32 }}>
            <i className="fa-solid fa-magnifying-glass" style={{ fontSize: 11, color: '#94a3b8' }} />
            <input value={search} onChange={e => setSearch(e.target.value)} placeholder="Search tables..." style={{ flex: 1, border: 'none', outline: 'none', background: 'transparent', fontSize: 12, color: '#0f172a', fontFamily: 'inherit' }} />
          </div>
        </div>
        <div style={{ flex: 1, overflowY: 'auto', padding: '8px 8px' }}>
          {MODULES.filter(m => TABLES.some(t => t.module === m.id)).map(module => {
            const moduleTables = filtered.filter(t => t.module === module.id);
            if (moduleTables.length === 0) return null;
            return (
              <div key={module.id} style={{ marginBottom: 12 }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '4px 8px', marginBottom: 4 }}>
                  <i className={`fa-solid ${module.icon}`} style={{ fontSize: 10, color: module.color }} />
                  <span style={{ fontSize: 9, fontWeight: 700, color: '#94a3b8', textTransform: 'uppercase', letterSpacing: 0.8 }}>{module.name}</span>
                </div>
                {moduleTables.map(t => (
                  <button key={t.id} onClick={() => setSelectedId(t.id)} style={{ width: '100%', display: 'flex', alignItems: 'center', gap: 8, padding: '8px 10px', border: 'none', borderRadius: 8, cursor: 'pointer', background: selectedId === t.id ? `${module.color}12` : 'transparent', transition: 'background 0.1s', fontFamily: 'inherit', textAlign: 'left' }}
                    onMouseEnter={e => { if (selectedId !== t.id) e.currentTarget.style.background = '#f8fafc'; }}
                    onMouseLeave={e => { if (selectedId !== t.id) e.currentTarget.style.background = 'transparent'; }}
                  >
                    <i className="fa-solid fa-table" style={{ fontSize: 11, color: selectedId === t.id ? module.color : '#94a3b8', flexShrink: 0 }} />
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontSize: 12, fontWeight: 700, color: selectedId === t.id ? '#0f172a' : '#334155', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{t.name}</div>
                      <div style={{ fontSize: 10, color: '#94a3b8' }}>{t.columns.length} cols</div>
                    </div>
                  </button>
                ))}
              </div>
            );
          })}
        </div>
      </div>

      {/* Right detail */}
      <div style={{ flex: 1, overflowY: 'auto', background: '#f8fafc' }}>
        {view === 'er' ? (
          <ERDiagram onSelectTable={setSelectedId} selectedId={selectedId} />
        ) : selected ? (
          <TableDetail table={selected} />
        ) : (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', height: '100%', color: '#94a3b8', fontSize: 13 }}>Select a table</div>
        )}
      </div>
    </div>
  );
}

function TableDetail({ table }: { table: ArchTable }) {
  const module = MODULES.find(m => m.id === table.module);
  return (
    <div style={{ padding: '24px 28px', maxWidth: 860 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 14, marginBottom: 20 }}>
        <div style={{ width: 44, height: 44, borderRadius: 12, background: `${module?.color ?? '#0F5C4D'}18`, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <i className="fa-solid fa-table" style={{ fontSize: 20, color: module?.color ?? '#0F5C4D' }} />
        </div>
        <div>
          <div style={{ fontSize: 18, fontWeight: 900, color: '#0f172a', fontFamily: 'monospace' }}>{table.name}</div>
          <div style={{ fontSize: 12, color: '#64748b', marginTop: 2 }}>{table.description}</div>
        </div>
        {module && <div style={{ marginLeft: 'auto', display: 'flex', alignItems: 'center', gap: 6, padding: '4px 10px', background: `${module.color}12`, border: `1px solid ${module.color}30`, borderRadius: 8 }}>
          <i className={`fa-solid ${module.icon}`} style={{ fontSize: 11, color: module.color }} />
          <span style={{ fontSize: 11, fontWeight: 700, color: module.color }}>{module.name}</span>
        </div>}
      </div>

      {/* Columns */}
      <div style={{ background: '#fff', borderRadius: 12, border: '1px solid #e2e8f0', overflow: 'hidden', marginBottom: 16 }}>
        <div style={{ padding: '12px 16px', borderBottom: '1px solid #f1f5f9', fontSize: 11, fontWeight: 800, color: '#0f172a', display: 'flex', alignItems: 'center', gap: 8 }}>
          <i className="fa-solid fa-columns" style={{ color: '#94a3b8' }} />
          Columns
          <span style={{ fontSize: 10, background: '#f1f5f9', color: '#64748b', padding: '1px 6px', borderRadius: 4, fontWeight: 700 }}>{table.columns.length}</span>
        </div>
        <table style={{ width: '100%', borderCollapse: 'collapse' }}>
          <thead>
            <tr style={{ background: '#f8fafc' }}>
              {['Column', 'Type', 'Null', 'Default', 'Notes'].map(h => (
                <th key={h} style={{ padding: '8px 14px', textAlign: 'left', fontSize: 9, fontWeight: 700, color: '#94a3b8', textTransform: 'uppercase', letterSpacing: 0.8, borderBottom: '1px solid #f1f5f9' }}>{h}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            {table.columns.map((col, i) => (
              <tr key={col.name} style={{ borderBottom: i < table.columns.length - 1 ? '1px solid #f8fafc' : 'none' }}>
                <td style={{ padding: '9px 14px' }}>
                  <code style={{ fontSize: 12, fontWeight: 800, color: col.name === table.primaryKey ? '#0F5C4D' : '#0f172a' }}>{col.name}</code>
                  {col.name === table.primaryKey && <span style={{ marginLeft: 6, fontSize: 9, fontWeight: 700, color: '#0F5C4D', background: '#f0fdf4', padding: '1px 5px', borderRadius: 3 }}>PK</span>}
                  {table.foreignKeys.find(fk => fk.column === col.name) && <span style={{ marginLeft: 4, fontSize: 9, fontWeight: 700, color: '#2563eb', background: '#eff6ff', padding: '1px 5px', borderRadius: 3 }}>FK</span>}
                </td>
                <td style={{ padding: '9px 14px' }}><code style={{ fontSize: 11, color: '#7c3aed', background: '#f5f3ff', padding: '1px 5px', borderRadius: 3 }}>{col.type}</code></td>
                <td style={{ padding: '9px 14px' }}><span style={{ fontSize: 10, color: col.nullable ? '#d97706' : '#16a34a', fontWeight: 700 }}>{col.nullable ? 'YES' : 'NO'}</span></td>
                <td style={{ padding: '9px 14px' }}><code style={{ fontSize: 10, color: '#64748b' }}>{col.default ?? '—'}</code></td>
                <td style={{ padding: '9px 14px', fontSize: 11, color: '#64748b' }}>{col.description}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      {/* FK + Indexes + RLS */}
      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 14, marginBottom: 16 }}>
        <InfoBox title="Foreign Keys" icon="fa-link">
          {table.foreignKeys.length === 0 ? <div style={{ fontSize: 11, color: '#94a3b8' }}>None</div> :
            table.foreignKeys.map(fk => (
              <div key={fk.column} style={{ fontSize: 11, marginBottom: 6 }}>
                <code style={{ fontWeight: 700, color: '#1e40af' }}>{fk.column}</code>
                <span style={{ color: '#64748b' }}> → </span>
                <code style={{ color: '#0f766e' }}>{fk.references}</code>
                <div style={{ fontSize: 10, color: '#94a3b8', marginTop: 1 }}>ON DELETE {fk.onDelete}</div>
              </div>
            ))
          }
        </InfoBox>
        <InfoBox title="Indexes" icon="fa-bolt">
          {table.indexes.length === 0 ? <div style={{ fontSize: 11, color: '#94a3b8' }}>None</div> :
            table.indexes.map(idx => <div key={idx} style={{ fontSize: 11, fontFamily: 'monospace', color: '#334155', marginBottom: 3 }}>{idx}</div>)
          }
        </InfoBox>
      </div>

      <InfoBox title="RLS Policies" icon="fa-shield-halved">
        {table.rlsPolicies.length === 0 ? <div style={{ fontSize: 11, color: '#ef4444', fontWeight: 700 }}>⚠ No RLS policies</div> :
          table.rlsPolicies.map(p => (
            <div key={p} style={{ display: 'flex', alignItems: 'center', gap: 6, marginBottom: 4 }}>
              <i className="fa-solid fa-shield-check" style={{ fontSize: 10, color: '#16a34a' }} />
              <span style={{ fontSize: 11, color: '#334155', fontFamily: 'monospace' }}>{p}</span>
            </div>
          ))
        }
      </InfoBox>

      <div style={{ marginTop: 14, fontSize: 10, color: '#94a3b8', fontFamily: 'monospace', background: '#f8fafc', padding: '8px 12px', borderRadius: 8, border: '1px solid #e2e8f0' }}>
        Migration: {table.migration}
      </div>
    </div>
  );
}

function InfoBox({ title, icon, children }: { title: string; icon: string; children: React.ReactNode }) {
  return (
    <div style={{ background: '#fff', borderRadius: 12, border: '1px solid #e2e8f0', overflow: 'hidden' }}>
      <div style={{ padding: '10px 14px', borderBottom: '1px solid #f1f5f9', display: 'flex', alignItems: 'center', gap: 6 }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 11, color: '#94a3b8' }} />
        <span style={{ fontSize: 11, fontWeight: 700, color: '#0f172a' }}>{title}</span>
      </div>
      <div style={{ padding: '12px 14px' }}>{children}</div>
    </div>
  );
}

// ─── ER Diagram ───────────────────────────────────────────────────────────────

function ERDiagram({ onSelectTable, selectedId }: { onSelectTable: (id: string) => void; selectedId: string | null }) {
  const colW = 180, rowH = 40, headerH = 44;
  const padding = 40;

  // Layout: 3 columns
  const columns = [
    TABLES.filter(t => t.module === 'core_identity'),
    TABLES.filter(t => t.module === 'food'),
    TABLES.filter(t => ['psgc', 'admin'].includes(t.module)),
  ];

  const positions: Record<string, { x: number; y: number; h: number }> = {};
  columns.forEach((col, ci) => {
    let y = padding;
    col.forEach(t => {
      const h = headerH + t.columns.length * rowH + 12;
      positions[t.id] = { x: ci * (colW + 80) + padding, y, h };
      y += h + 30;
    });
  });

  const totalH = Math.max(...Object.values(positions).map(p => p.y + p.h)) + padding;
  const totalW = 3 * (colW + 80) + padding;

  // FK edges
  const edges: Array<{ from: string; fromCol: string; to: string }> = [];
  TABLES.forEach(t => {
    t.foreignKeys.forEach(fk => {
      const toTable = fk.references.split('.')[0];
      const toId = TABLES.find(tbl => tbl.name === toTable)?.id;
      if (toId && positions[t.id] && positions[toId]) {
        edges.push({ from: t.id, fromCol: fk.column, to: toId });
      }
    });
  });

  return (
    <div style={{ overflow: 'auto', padding: 16 }}>
      <div style={{ fontSize: 12, fontWeight: 700, color: '#64748b', marginBottom: 12, display: 'flex', alignItems: 'center', gap: 8 }}>
        <i className="fa-solid fa-diagram-project" style={{ color: '#94a3b8' }} />
        Entity-Relationship Diagram — Click a table node for detail
      </div>
      <svg width={totalW} height={totalH} style={{ fontFamily: "'Plus Jakarta Sans', sans-serif", overflow: 'visible' }}>
        {/* FK lines */}
        {edges.map(({ from, to }, i) => {
          const fp = positions[from], tp = positions[to];
          if (!fp || !tp) return null;
          const x1 = fp.x + colW, y1 = fp.y + headerH / 2;
          const x2 = tp.x, y2 = tp.y + headerH / 2;
          return <line key={i} x1={x1} y1={y1} x2={x2} y2={y2} stroke="#cbd5e1" strokeWidth={1.5} strokeDasharray="4 3" />;
        })}
        {/* Table nodes */}
        {TABLES.map(t => {
          const p = positions[t.id];
          if (!p) return null;
          const module = MODULES.find(m => m.id === t.module);
          const isSelected = selectedId === t.id;
          return (
            <g key={t.id} onClick={() => onSelectTable(t.id)} style={{ cursor: 'pointer' }}>
              <rect x={p.x} y={p.y} width={colW} height={p.h} rx={10} fill={isSelected ? `${module?.color ?? '#0F5C4D'}12` : '#fff'} stroke={isSelected ? (module?.color ?? '#0F5C4D') : '#e2e8f0'} strokeWidth={isSelected ? 2 : 1} />
              <rect x={p.x} y={p.y} width={colW} height={headerH} rx={10} fill={module?.color ?? '#0F5C4D'} />
              <rect x={p.x} y={p.y + headerH - 10} width={colW} height={10} fill={module?.color ?? '#0F5C4D'} />
              <text x={p.x + 12} y={p.y + 16} fill="#fff" fontSize={11} fontWeight="bold">{t.name}</text>
              <text x={p.x + 12} y={p.y + 32} fill="rgba(255,255,255,0.65)" fontSize={9}>{t.columns.length} columns</text>
              {t.columns.map((col, ci) => (
                <g key={col.name}>
                  <text x={p.x + 12} y={p.y + headerH + 14 + ci * rowH} fill={col.name === t.primaryKey ? '#0F5C4D' : '#334155'} fontSize={10} fontWeight={col.name === t.primaryKey ? 'bold' : 'normal'}>
                    {col.name === t.primaryKey ? '🔑 ' : ''}{col.name}
                  </text>
                  <text x={p.x + colW - 8} y={p.y + headerH + 14 + ci * rowH} fill="#94a3b8" fontSize={9} textAnchor="end">{col.type}</text>
                </g>
              ))}
            </g>
          );
        })}
      </svg>
    </div>
  );
}
