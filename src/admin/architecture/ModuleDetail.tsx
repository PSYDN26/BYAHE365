import { useState } from 'react';
import { MODULES, SCREENS, FUNCTIONS, TABLES, getModule, getScreen, getFunction, getTable } from '../../lib/architectureRegistry';

const GREEN = '#0F5C4D';

interface Props {
  moduleId: string;
  onClose: () => void;
  onNavigateToTable: (id: string) => void;
  onNavigateToFunction: (id: string) => void;
}

type DetailTab = 'overview' | 'screens' | 'functions' | 'tables' | 'dependencies';

function Pill({ color, bg, children }: { color: string; bg: string; children: React.ReactNode }) {
  return (
    <span style={{ background: bg, color, fontSize: 10, fontWeight: 700, padding: '2px 8px', borderRadius: 5, whiteSpace: 'nowrap' }}>
      {children}
    </span>
  );
}

function SectionLabel({ children }: { children: React.ReactNode }) {
  return (
    <div style={{ fontSize: 10, fontWeight: 700, color: '#94a3b8', textTransform: 'uppercase', letterSpacing: 1, marginBottom: 8, marginTop: 20 }}>
      {children}
    </div>
  );
}

function ItemRow({ icon, label, sub, onClick, badge }: { icon: string; label: string; sub?: string; onClick?: () => void; badge?: string }) {
  return (
    <div
      onClick={onClick}
      style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '9px 12px', borderRadius: 8, cursor: onClick ? 'pointer' : 'default', transition: 'background 0.1s', marginBottom: 2 }}
      onMouseEnter={e => { if (onClick) e.currentTarget.style.background = '#f8fafc'; }}
      onMouseLeave={e => { e.currentTarget.style.background = 'transparent'; }}
    >
      <div style={{ width: 28, height: 28, borderRadius: 7, background: '#f1f5f9', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
        <i className={`fa-solid ${icon}`} style={{ fontSize: 11, color: '#64748b' }} />
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 12, fontWeight: 700, color: '#0f172a' }}>{label}</div>
        {sub && <div style={{ fontSize: 10, color: '#94a3b8', marginTop: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{sub}</div>}
      </div>
      {badge && <Pill color="#475569" bg="#f1f5f9">{badge}</Pill>}
      {onClick && <i className="fa-solid fa-chevron-right" style={{ fontSize: 9, color: '#cbd5e1' }} />}
    </div>
  );
}

export default function ModuleDetail({ moduleId, onClose, onNavigateToTable, onNavigateToFunction }: Props) {
  const [tab, setTab] = useState<DetailTab>('overview');
  const [selectedFunction, setSelectedFunction] = useState<string | null>(null);

  const module = getModule(moduleId);
  if (!module) return null;

  const screens = SCREENS.filter(s => module.screens.includes(s.id));
  const functions = FUNCTIONS.filter(f => module.functions.includes(f.id));
  const tables = TABLES.filter(t => module.tables.includes(t.id));
  const deps = MODULES.filter(m => module.dependencies.includes(m.id));
  const dependents = MODULES.filter(m => m.dependencies.includes(module.id));

  const selectedFn = selectedFunction ? getFunction(selectedFunction) : null;

  const TABS: Array<{ id: DetailTab; label: string; icon: string; count?: number }> = [
    { id: 'overview', label: 'Overview', icon: 'fa-circle-info' },
    { id: 'screens', label: 'Screens', icon: 'fa-display', count: screens.length },
    { id: 'functions', label: 'Functions', icon: 'fa-bolt', count: functions.length },
    { id: 'tables', label: 'Tables', icon: 'fa-table', count: tables.length },
    { id: 'dependencies', label: 'Deps', icon: 'fa-diagram-project', count: deps.length + dependents.length },
  ];

  return (
    <div style={{ width: 420, height: '100%', background: '#fff', borderLeft: '1px solid #e2e8f0', display: 'flex', flexDirection: 'column', fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Header */}
      <div style={{ padding: '18px 20px 0', flexShrink: 0 }}>
        <div style={{ display: 'flex', alignItems: 'flex-start', gap: 12, marginBottom: 16 }}>
          <div style={{ width: 44, height: 44, borderRadius: 12, background: `${module.color}18`, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
            <i className={`fa-solid ${module.icon}`} style={{ fontSize: 20, color: module.color }} />
          </div>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 15, fontWeight: 900, color: '#0f172a', marginBottom: 2 }}>{module.name}</div>
            <div style={{ fontSize: 11, color: '#64748b', lineHeight: 1.5 }}>{module.description}</div>
          </div>
          <button onClick={onClose} style={{ background: '#f1f5f9', border: 'none', borderRadius: 8, width: 30, height: 30, cursor: 'pointer', color: '#64748b', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
            <i className="fa-solid fa-xmark" style={{ fontSize: 12 }} />
          </button>
        </div>

        {/* Status + stats row */}
        <div style={{ display: 'flex', gap: 8, marginBottom: 16, flexWrap: 'wrap' }}>
          <Pill color={module.status === 'live' ? '#166534' : module.status === 'beta' ? '#92400e' : '#475569'} bg={module.status === 'live' ? '#dcfce7' : module.status === 'beta' ? '#fef3c7' : '#f1f5f9'}>
            {module.status.toUpperCase()}
          </Pill>
          {screens.length > 0 && <Pill color="#1e40af" bg="#eff6ff">{screens.length} screens</Pill>}
          {functions.length > 0 && <Pill color="#7c3aed" bg="#f5f3ff">{functions.length} edge functions</Pill>}
          {tables.length > 0 && <Pill color="#0f766e" bg="#f0fdfa">{tables.length} tables</Pill>}
        </div>

        {/* Tabs */}
        <div style={{ display: 'flex', gap: 2, borderBottom: '1px solid #f1f5f9', marginBottom: 0 }}>
          {TABS.map(t => (
            <button key={t.id} onClick={() => { setTab(t.id); setSelectedFunction(null); }} style={{ display: 'flex', alignItems: 'center', gap: 5, padding: '8px 10px', border: 'none', background: 'transparent', cursor: 'pointer', fontSize: 11, fontWeight: 700, color: tab === t.id ? module.color : '#94a3b8', borderBottom: `2px solid ${tab === t.id ? module.color : 'transparent'}`, marginBottom: -1, transition: 'color 0.1s', fontFamily: 'inherit' }}>
              <i className={`fa-solid ${t.icon}`} style={{ fontSize: 10 }} />
              {t.label}
              {t.count !== undefined && t.count > 0 && <span style={{ background: tab === t.id ? `${module.color}22` : '#f1f5f9', color: tab === t.id ? module.color : '#94a3b8', fontSize: 9, fontWeight: 800, padding: '1px 5px', borderRadius: 4 }}>{t.count}</span>}
            </button>
          ))}
        </div>
      </div>

      {/* Content */}
      <div style={{ flex: 1, overflowY: 'auto', padding: '16px 20px 24px' }}>

        {/* Function detail overlay */}
        {selectedFn && (
          <div>
            <button onClick={() => setSelectedFunction(null)} style={{ display: 'flex', alignItems: 'center', gap: 6, background: 'transparent', border: 'none', cursor: 'pointer', color: '#64748b', fontSize: 12, fontWeight: 600, marginBottom: 14, fontFamily: 'inherit', padding: 0 }}>
              <i className="fa-solid fa-arrow-left" style={{ fontSize: 10 }} /> Back to Functions
            </button>
            <div style={{ background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: 12, padding: 16, marginBottom: 12 }}>
              <div style={{ fontSize: 13, fontWeight: 800, color: '#0f172a', marginBottom: 4 }}>{selectedFn.name}</div>
              <code style={{ fontSize: 10, color: '#7c3aed', background: '#f5f3ff', padding: '2px 6px', borderRadius: 4 }}>{selectedFn.slug}</code>
              <div style={{ fontSize: 11, color: '#64748b', marginTop: 8, lineHeight: 1.6 }}>{selectedFn.description}</div>
            </div>
            <div style={{ display: 'flex', gap: 8, marginBottom: 12, flexWrap: 'wrap' }}>
              {selectedFn.methods.map(m => <Pill key={m} color="#1e40af" bg="#eff6ff">{m}</Pill>)}
              {selectedFn.auth ? <Pill color="#166534" bg="#dcfce7">Auth Required</Pill> : <Pill color="#92400e" bg="#fef3c7">Public</Pill>}
              {selectedFn.roles.map(r => <Pill key={r} color="#475569" bg="#f1f5f9">{r}</Pill>)}
            </div>
            <SectionLabel>Inputs</SectionLabel>
            {selectedFn.inputs.map(p => (
              <div key={p.name} style={{ display: 'flex', gap: 8, padding: '7px 10px', background: '#f8fafc', borderRadius: 7, marginBottom: 4, border: '1px solid #f1f5f9' }}>
                <code style={{ fontSize: 10, fontWeight: 700, color: p.required ? '#1e40af' : '#94a3b8', minWidth: 120 }}>{p.name}</code>
                <span style={{ fontSize: 10, color: '#7c3aed', minWidth: 60 }}>{p.type}</span>
                <span style={{ fontSize: 10, color: '#64748b' }}>{p.description}</span>
              </div>
            ))}
            <SectionLabel>Outputs</SectionLabel>
            {selectedFn.outputs.map(p => (
              <div key={p.name} style={{ display: 'flex', gap: 8, padding: '7px 10px', background: '#f8fafc', borderRadius: 7, marginBottom: 4, border: '1px solid #f1f5f9' }}>
                <code style={{ fontSize: 10, fontWeight: 700, color: '#0f766e', minWidth: 120 }}>{p.name}</code>
                <span style={{ fontSize: 10, color: '#7c3aed' }}>{p.type}</span>
              </div>
            ))}
            {selectedFn.tables.length > 0 && <>
              <SectionLabel>Reads / Writes Tables</SectionLabel>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                {selectedFn.tables.map(t => <Pill key={t} color="#0f766e" bg="#f0fdfa">{t}</Pill>)}
              </div>
            </>}
            <SectionLabel>File</SectionLabel>
            <code style={{ fontSize: 10, color: '#475569', background: '#f8fafc', padding: '6px 10px', borderRadius: 6, display: 'block', border: '1px solid #e2e8f0' }}>{selectedFn.file}</code>
          </div>
        )}

        {!selectedFn && tab === 'overview' && (
          <div>
            <SectionLabel>Quick Stats</SectionLabel>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
              {[
                { icon: 'fa-display', label: 'Screens', value: screens.length },
                { icon: 'fa-bolt', label: 'Edge Functions', value: functions.length },
                { icon: 'fa-table', label: 'Database Tables', value: tables.length },
                { icon: 'fa-arrow-right-arrow-left', label: 'Dependencies', value: deps.length },
              ].map(s => (
                <div key={s.label} style={{ background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: 10, padding: '12px 14px' }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 6, marginBottom: 6 }}>
                    <i className={`fa-solid ${s.icon}`} style={{ fontSize: 12, color: '#94a3b8' }} />
                    <span style={{ fontSize: 10, fontWeight: 700, color: '#94a3b8', textTransform: 'uppercase', letterSpacing: 0.5 }}>{s.label}</span>
                  </div>
                  <div style={{ fontSize: 22, fontWeight: 900, color: '#0f172a' }}>{s.value}</div>
                </div>
              ))}
            </div>
            {deps.length > 0 && <>
              <SectionLabel>Depends On</SectionLabel>
              {deps.map(d => (
                <div key={d.id} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '8px 10px', background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: 8, marginBottom: 6 }}>
                  <div style={{ width: 26, height: 26, borderRadius: 7, background: `${d.color}18`, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                    <i className={`fa-solid ${d.icon}`} style={{ fontSize: 12, color: d.color }} />
                  </div>
                  <span style={{ fontSize: 12, fontWeight: 700, color: '#0f172a' }}>{d.name}</span>
                </div>
              ))}
            </>}
          </div>
        )}

        {!selectedFn && tab === 'screens' && (
          <div>
            {screens.length === 0 ? <div style={{ color: '#94a3b8', fontSize: 13, padding: '24px 0' }}>No screens registered for this module.</div> :
              screens.map(s => (
                <ItemRow key={s.id} icon="fa-display" label={s.name} sub={`${s.path} · ${s.file}`} badge={s.personas.join(', ')} />
              ))
            }
          </div>
        )}

        {!selectedFn && tab === 'functions' && (
          <div>
            {functions.length === 0 ? <div style={{ color: '#94a3b8', fontSize: 13, padding: '24px 0' }}>No edge functions registered for this module.</div> :
              functions.map(f => (
                <ItemRow key={f.id} icon="fa-bolt" label={f.name} sub={`${f.slug} · ${f.methods.join('/')}`} onClick={() => setSelectedFunction(f.id)} badge={f.auth ? 'Auth' : 'Public'} />
              ))
            }
          </div>
        )}

        {!selectedFn && tab === 'tables' && (
          <div>
            {tables.length === 0 ? <div style={{ color: '#94a3b8', fontSize: 13, padding: '24px 0' }}>No tables registered for this module.</div> :
              tables.map(t => (
                <ItemRow key={t.id} icon="fa-table" label={t.name} sub={`${t.columns.length} columns · ${t.indexes.length} indexes`} onClick={() => onNavigateToTable(t.id)} badge={`${t.rlsPolicies.length} RLS`} />
              ))
            }
          </div>
        )}

        {!selectedFn && tab === 'dependencies' && (
          <div>
            {deps.length > 0 && <>
              <SectionLabel>This module depends on</SectionLabel>
              {deps.map(d => <ItemRow key={d.id} icon={d.icon} label={d.name} sub={d.description} />)}
            </>}
            {dependents.length > 0 && <>
              <SectionLabel>Modules that depend on this</SectionLabel>
              {dependents.map(d => <ItemRow key={d.id} icon={d.icon} label={d.name} sub={d.description} />)}
            </>}
            {deps.length === 0 && dependents.length === 0 && <div style={{ color: '#94a3b8', fontSize: 13, padding: '24px 0' }}>No dependencies.</div>}
          </div>
        )}
      </div>
    </div>
  );
}
