import { useState } from 'react';
import { PERSONAS, SCREENS, FUNCTIONS, TABLES, ArchPersona } from '../../lib/architectureRegistry';

const LAYER_COLOR: Record<string, string> = {
  screens: '#1e40af', functions: '#c2410c', tables: '#0f766e', restrictions: '#991b1b',
};

function Pill({ color, bg, children }: { color: string; bg: string; children: React.ReactNode }) {
  return <span style={{ background: bg, color, fontSize: 10, fontWeight: 700, padding: '2px 8px', borderRadius: 5, whiteSpace: 'nowrap', display: 'inline-block', marginBottom: 4 }}>{children}</span>;
}

function PersonaCard({ persona, isSelected, onClick }: { persona: ArchPersona; isSelected: boolean; onClick: () => void }) {
  return (
    <div onClick={onClick} style={{ background: isSelected ? '#0f172a' : '#fff', border: `2px solid ${isSelected ? persona.color : '#e2e8f0'}`, borderRadius: 14, padding: '16px', cursor: 'pointer', transition: 'all 0.15s', boxShadow: isSelected ? `0 4px 20px ${persona.color}44` : 'none', minWidth: 140 }}
      onMouseEnter={e => { if (!isSelected) e.currentTarget.style.borderColor = persona.color; }}
      onMouseLeave={e => { if (!isSelected) e.currentTarget.style.borderColor = '#e2e8f0'; }}
    >
      <div style={{ width: 40, height: 40, borderRadius: 12, background: isSelected ? `${persona.color}44` : `${persona.color}18`, display: 'flex', alignItems: 'center', justifyContent: 'center', marginBottom: 10 }}>
        <i className={`fa-solid ${persona.icon}`} style={{ fontSize: 18, color: isSelected ? '#fff' : persona.color }} />
      </div>
      <div style={{ fontSize: 13, fontWeight: 800, color: isSelected ? '#fff' : '#0f172a', marginBottom: 4 }}>{persona.label}</div>
      <div style={{ fontSize: 10, color: isSelected ? 'rgba(255,255,255,0.5)' : '#94a3b8', lineHeight: 1.5 }}>{persona.roles.join(', ')}</div>
    </div>
  );
}

function Section({ title, color, children }: { title: string; color: string; children: React.ReactNode }) {
  return (
    <div style={{ marginBottom: 20 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 10 }}>
        <div style={{ width: 3, height: 14, borderRadius: 2, background: color }} />
        <div style={{ fontSize: 11, fontWeight: 800, color: '#0f172a', textTransform: 'uppercase', letterSpacing: 0.8 }}>{title}</div>
      </div>
      {children}
    </div>
  );
}

export default function PersonaExplorer() {
  const [selectedId, setSelectedId] = useState<string>(PERSONAS[0].id);
  const selected = PERSONAS.find(p => p.id === selectedId)!;

  const screenData = SCREENS.filter(s => selected.screens.includes(s.id));
  const fnData = FUNCTIONS.filter(f => selected.functions.includes(f.id));
  const tableData = TABLES.filter(t => selected.tables.includes(t.id));

  return (
    <div style={{ height: '100%', display: 'flex', flexDirection: 'column', fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Persona grid */}
      <div style={{ padding: '20px 24px', borderBottom: '1px solid #e2e8f0', background: '#fff', flexShrink: 0 }}>
        <div style={{ fontSize: 13, fontWeight: 800, color: '#0f172a', marginBottom: 12 }}>Select Persona</div>
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap' }}>
          {PERSONAS.map(p => (
            <PersonaCard key={p.id} persona={p} isSelected={selectedId === p.id} onClick={() => setSelectedId(p.id)} />
          ))}
        </div>
      </div>

      {/* Detail */}
      <div style={{ flex: 1, overflowY: 'auto', padding: '24px' }}>
        <div style={{ display: 'flex', alignItems: 'flex-start', gap: 14, marginBottom: 24 }}>
          <div style={{ width: 52, height: 52, borderRadius: 14, background: `${selected.color}18`, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <i className={`fa-solid ${selected.icon}`} style={{ fontSize: 24, color: selected.color }} />
          </div>
          <div>
            <div style={{ fontSize: 20, fontWeight: 900, color: '#0f172a', marginBottom: 4 }}>{selected.label}</div>
            <div style={{ fontSize: 12, color: '#64748b', lineHeight: 1.6, maxWidth: 600 }}>{selected.description}</div>
          </div>
        </div>

        {/* Stats row */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: 10, marginBottom: 24 }}>
          {[
            { label: 'Screens', count: screenData.length, color: LAYER_COLOR.screens, icon: 'fa-display' },
            { label: 'Edge Functions', count: fnData.length, color: LAYER_COLOR.functions, icon: 'fa-bolt' },
            { label: 'DB Tables', count: tableData.length, color: LAYER_COLOR.tables, icon: 'fa-table' },
            { label: 'Restrictions', count: selected.restrictions.length, color: LAYER_COLOR.restrictions, icon: 'fa-ban' },
          ].map(s => (
            <div key={s.label} style={{ background: '#fff', border: '1px solid #e2e8f0', borderRadius: 12, padding: '14px 16px' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 6, marginBottom: 6 }}>
                <i className={`fa-solid ${s.icon}`} style={{ fontSize: 11, color: s.color }} />
                <span style={{ fontSize: 10, fontWeight: 700, color: '#94a3b8', textTransform: 'uppercase', letterSpacing: 0.5 }}>{s.label}</span>
              </div>
              <div style={{ fontSize: 24, fontWeight: 900, color: '#0f172a' }}>{s.count}</div>
            </div>
          ))}
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 16, marginBottom: 16 }}>
          <Section title="Accessible Screens" color={LAYER_COLOR.screens}>
            {screenData.length === 0 ? <div style={{ fontSize: 12, color: '#94a3b8' }}>No screens</div> :
              screenData.map(s => (
                <div key={s.id} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 10px', background: '#fff', border: '1px solid #e2e8f0', borderRadius: 8, marginBottom: 6 }}>
                  <i className="fa-solid fa-display" style={{ fontSize: 10, color: '#94a3b8' }} />
                  <div>
                    <div style={{ fontSize: 12, fontWeight: 700, color: '#0f172a' }}>{s.name}</div>
                    <code style={{ fontSize: 10, color: '#94a3b8' }}>{s.path}</code>
                  </div>
                </div>
              ))
            }
          </Section>

          <Section title="Accessible Edge Functions" color={LAYER_COLOR.functions}>
            {fnData.length === 0 ? <div style={{ fontSize: 12, color: '#94a3b8' }}>No functions</div> :
              fnData.map(f => (
                <div key={f.id} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 10px', background: '#fff', border: '1px solid #e2e8f0', borderRadius: 8, marginBottom: 6 }}>
                  <i className="fa-solid fa-bolt" style={{ fontSize: 10, color: '#94a3b8' }} />
                  <div>
                    <div style={{ fontSize: 12, fontWeight: 700, color: '#0f172a' }}>{f.name}</div>
                    <code style={{ fontSize: 10, color: '#94a3b8' }}>{f.slug}</code>
                  </div>
                </div>
              ))
            }
          </Section>
        </div>

        <Section title="Database Tables Access" color={LAYER_COLOR.tables}>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
            {tableData.map(t => (
              <div key={t.id} style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '6px 10px', background: '#fff', border: '1px solid #e2e8f0', borderRadius: 8 }}>
                <i className="fa-solid fa-table" style={{ fontSize: 10, color: '#94a3b8' }} />
                <code style={{ fontSize: 11, fontWeight: 700, color: '#0f172a' }}>{t.name}</code>
              </div>
            ))}
          </div>
        </Section>

        <Section title="Access Restrictions" color={LAYER_COLOR.restrictions}>
          <div style={{ background: '#fff', border: '1px solid #e2e8f0', borderRadius: 10, overflow: 'hidden' }}>
            {selected.restrictions.map((r, i) => (
              <div key={i} style={{ display: 'flex', alignItems: 'flex-start', gap: 10, padding: '10px 14px', borderBottom: i < selected.restrictions.length - 1 ? '1px solid #f8fafc' : 'none' }}>
                <i className="fa-solid fa-ban" style={{ fontSize: 11, color: '#ef4444', marginTop: 1, flexShrink: 0 }} />
                <span style={{ fontSize: 12, color: '#334155' }}>{r}</span>
              </div>
            ))}
            {selected.restrictions.length === 0 && (
              <div style={{ padding: '12px 14px', fontSize: 12, color: '#94a3b8' }}>No restrictions for this persona.</div>
            )}
          </div>
        </Section>
      </div>
    </div>
  );
}
