import { useState } from 'react';
import { FUNCTIONS, MODULES, ArchFunction } from '../../lib/architectureRegistry';

function Pill({ color, bg, children }: { color: string; bg: string; children: React.ReactNode }) {
  return <span style={{ background: bg, color, fontSize: 10, fontWeight: 700, padding: '2px 8px', borderRadius: 5, whiteSpace: 'nowrap' }}>{children}</span>;
}

const METHOD_STYLE: Record<string, { bg: string; color: string }> = {
  GET: { bg: '#dcfce7', color: '#166534' },
  POST: { bg: '#dbeafe', color: '#1e40af' },
  PUT: { bg: '#fef9c3', color: '#854d0e' },
  DELETE: { bg: '#fee2e2', color: '#991b1b' },
  PATCH: { bg: '#faf5ff', color: '#6b21a8' },
};

export default function ApiExplorer() {
  const [search, setSearch] = useState('');
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [moduleFilter, setModuleFilter] = useState<string>('all');
  const [authFilter, setAuthFilter] = useState<'all' | 'auth' | 'public'>('all');

  const filtered = FUNCTIONS.filter(f => {
    const matchSearch = f.name.toLowerCase().includes(search.toLowerCase()) || f.slug.toLowerCase().includes(search.toLowerCase()) || f.description.toLowerCase().includes(search.toLowerCase());
    const matchModule = moduleFilter === 'all' || f.module === moduleFilter;
    const matchAuth = authFilter === 'all' || (authFilter === 'auth' ? f.auth : !f.auth);
    return matchSearch && matchModule && matchAuth;
  });

  const selected = FUNCTIONS.find(f => f.id === selectedId);

  const liveModules = MODULES.filter(m => m.functions.length > 0);

  return (
    <div style={{ display: 'flex', height: '100%', fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Left list */}
      <div style={{ width: 300, flexShrink: 0, borderRight: '1px solid #e2e8f0', display: 'flex', flexDirection: 'column', background: '#fff' }}>
        <div style={{ padding: '16px 16px 12px', borderBottom: '1px solid #f1f5f9' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 10 }}>
            <div style={{ fontSize: 13, fontWeight: 800, color: '#0f172a' }}>Edge Functions</div>
            <span style={{ fontSize: 10, fontWeight: 700, background: '#f1f5f9', color: '#64748b', padding: '2px 7px', borderRadius: 5 }}>{FUNCTIONS.length}</span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: 8, padding: '0 10px', gap: 6, height: 32, marginBottom: 8 }}>
            <i className="fa-solid fa-magnifying-glass" style={{ fontSize: 11, color: '#94a3b8' }} />
            <input value={search} onChange={e => setSearch(e.target.value)} placeholder="Search functions..." style={{ flex: 1, border: 'none', outline: 'none', background: 'transparent', fontSize: 12, color: '#0f172a', fontFamily: 'inherit' }} />
          </div>
          <div style={{ display: 'flex', gap: 6 }}>
            <select value={moduleFilter} onChange={e => setModuleFilter(e.target.value)} style={{ flex: 1, border: '1px solid #e2e8f0', borderRadius: 7, padding: '4px 8px', fontSize: 11, fontWeight: 600, color: '#334155', background: '#f8fafc', outline: 'none', fontFamily: 'inherit', cursor: 'pointer' }}>
              <option value="all">All Modules</option>
              {liveModules.map(m => <option key={m.id} value={m.id}>{m.name}</option>)}
            </select>
            <select value={authFilter} onChange={e => setAuthFilter(e.target.value as 'all' | 'auth' | 'public')} style={{ border: '1px solid #e2e8f0', borderRadius: 7, padding: '4px 8px', fontSize: 11, fontWeight: 600, color: '#334155', background: '#f8fafc', outline: 'none', fontFamily: 'inherit', cursor: 'pointer' }}>
              <option value="all">Auth: All</option>
              <option value="auth">Protected</option>
              <option value="public">Public</option>
            </select>
          </div>
        </div>

        <div style={{ flex: 1, overflowY: 'auto', padding: '8px' }}>
          {filtered.length === 0 && <div style={{ padding: '24px 12px', color: '#94a3b8', fontSize: 12, textAlign: 'center' }}>No functions match filter</div>}
          {filtered.map(fn => {
            const module = MODULES.find(m => m.id === fn.module);
            return (
              <button key={fn.id} onClick={() => setSelectedId(fn.id)} style={{ width: '100%', display: 'flex', alignItems: 'flex-start', gap: 10, padding: '10px 10px', border: 'none', borderRadius: 8, cursor: 'pointer', background: selectedId === fn.id ? `${module?.color ?? '#0F5C4D'}12` : 'transparent', transition: 'background 0.1s', fontFamily: 'inherit', textAlign: 'left', marginBottom: 2 }}
                onMouseEnter={e => { if (selectedId !== fn.id) e.currentTarget.style.background = '#f8fafc'; }}
                onMouseLeave={e => { if (selectedId !== fn.id) e.currentTarget.style.background = 'transparent'; }}
              >
                <div style={{ width: 30, height: 30, borderRadius: 8, background: module ? `${module.color}18` : '#f1f5f9', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, marginTop: 2 }}>
                  <i className="fa-solid fa-bolt" style={{ fontSize: 12, color: module?.color ?? '#64748b' }} />
                </div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: 12, fontWeight: 700, color: '#0f172a', marginBottom: 3 }}>{fn.name}</div>
                  <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap', marginBottom: 3 }}>
                    {fn.methods.map(m => <Pill key={m} color={METHOD_STYLE[m]?.color ?? '#475569'} bg={METHOD_STYLE[m]?.bg ?? '#f1f5f9'}>{m}</Pill>)}
                    {fn.auth ? <Pill color="#166534" bg="#dcfce7">Auth</Pill> : <Pill color="#92400e" bg="#fef3c7">Public</Pill>}
                  </div>
                  <code style={{ fontSize: 10, color: '#94a3b8' }}>{fn.slug}</code>
                </div>
              </button>
            );
          })}
        </div>
      </div>

      {/* Right detail */}
      <div style={{ flex: 1, overflowY: 'auto', background: '#f8fafc' }}>
        {selected ? <FunctionDetail fn={selected} /> : (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', height: '100%', flexDirection: 'column', gap: 12, color: '#94a3b8' }}>
            <i className="fa-solid fa-bolt" style={{ fontSize: 28 }} />
            <div style={{ fontSize: 13, fontWeight: 600 }}>Select a function to view details</div>
          </div>
        )}
      </div>
    </div>
  );
}

function FunctionDetail({ fn }: { fn: ArchFunction }) {
  const module = MODULES.find(m => m.id === fn.module);
  return (
    <div style={{ padding: '24px 28px', maxWidth: 760 }}>
      <div style={{ display: 'flex', alignItems: 'flex-start', gap: 14, marginBottom: 20 }}>
        <div style={{ width: 48, height: 48, borderRadius: 12, background: module ? `${module.color}18` : '#f1f5f9', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <i className="fa-solid fa-bolt" style={{ fontSize: 22, color: module?.color ?? '#0F5C4D' }} />
        </div>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 18, fontWeight: 900, color: '#0f172a', marginBottom: 4 }}>{fn.name}</div>
          <div style={{ fontSize: 12, color: '#64748b', lineHeight: 1.6 }}>{fn.description}</div>
        </div>
      </div>

      <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 20 }}>
        {fn.methods.map(m => <Pill key={m} color={METHOD_STYLE[m]?.color ?? '#475569'} bg={METHOD_STYLE[m]?.bg ?? '#f1f5f9'}>{m}</Pill>)}
        {fn.auth ? <Pill color="#166534" bg="#dcfce7">Auth Required</Pill> : <Pill color="#92400e" bg="#fef3c7">Public Endpoint</Pill>}
        {fn.roles.map(r => <Pill key={r} color="#4f46e5" bg="#eef2ff">{r}</Pill>)}
        {module && <Pill color={module.color} bg={`${module.color}12`}>{module.name}</Pill>}
      </div>

      <Section title="Purpose">
        <div style={{ fontSize: 13, color: '#334155' }}>{fn.purpose}</div>
      </Section>

      <Section title="Input Parameters">
        {fn.inputs.length === 0 ? <div style={{ fontSize: 12, color: '#94a3b8' }}>No input parameters</div> :
          <div style={{ background: '#fff', border: '1px solid #e2e8f0', borderRadius: 10, overflow: 'hidden' }}>
            {fn.inputs.map((p, i) => (
              <div key={p.name} style={{ display: 'flex', gap: 12, padding: '10px 14px', borderBottom: i < fn.inputs.length - 1 ? '1px solid #f8fafc' : 'none', alignItems: 'flex-start' }}>
                <code style={{ fontSize: 11, fontWeight: 800, color: p.required ? '#0f172a' : '#94a3b8', minWidth: 130 }}>{p.name}{p.required ? '' : '?'}</code>
                <code style={{ fontSize: 11, color: '#7c3aed', minWidth: 80 }}>{p.type}</code>
                <span style={{ fontSize: 11, color: '#64748b', flex: 1 }}>{p.description}</span>
                <span style={{ fontSize: 9, fontWeight: 700, padding: '2px 6px', borderRadius: 4, background: p.required ? '#fef3c7' : '#f1f5f9', color: p.required ? '#92400e' : '#94a3b8', flexShrink: 0 }}>{p.required ? 'required' : 'optional'}</span>
              </div>
            ))}
          </div>
        }
      </Section>

      <Section title="Output">
        {fn.outputs.length === 0 ? <div style={{ fontSize: 12, color: '#94a3b8' }}>No documented outputs</div> :
          <div style={{ background: '#fff', border: '1px solid #e2e8f0', borderRadius: 10, overflow: 'hidden' }}>
            {fn.outputs.map((p, i) => (
              <div key={p.name} style={{ display: 'flex', gap: 12, padding: '10px 14px', borderBottom: i < fn.outputs.length - 1 ? '1px solid #f8fafc' : 'none' }}>
                <code style={{ fontSize: 11, fontWeight: 800, color: '#0f766e', minWidth: 130 }}>{p.name}</code>
                <code style={{ fontSize: 11, color: '#7c3aed', minWidth: 80 }}>{p.type}</code>
                <span style={{ fontSize: 11, color: '#64748b' }}>{p.description}</span>
              </div>
            ))}
          </div>
        }
      </Section>

      {fn.tables.length > 0 && (
        <Section title="Database Access">
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
            {fn.tables.map(t => (
              <div key={t} style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '6px 10px', background: '#fff', border: '1px solid #e2e8f0', borderRadius: 8 }}>
                <i className="fa-solid fa-table" style={{ fontSize: 10, color: '#94a3b8' }} />
                <code style={{ fontSize: 11, fontWeight: 700, color: '#0f172a' }}>{t}</code>
              </div>
            ))}
          </div>
        </Section>
      )}

      {fn.relatedScreens.length > 0 && (
        <Section title="Related Screens">
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
            {fn.relatedScreens.map(s => <Pill key={s} color="#334155" bg="#f1f5f9">{s}</Pill>)}
          </div>
        </Section>
      )}

      <Section title="Source File">
        <code style={{ display: 'block', fontSize: 11, color: '#475569', background: '#fff', padding: '10px 14px', borderRadius: 10, border: '1px solid #e2e8f0', lineHeight: 1.6 }}>{fn.file}</code>
      </Section>
    </div>
  );
}

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <div style={{ marginBottom: 20 }}>
      <div style={{ fontSize: 10, fontWeight: 700, color: '#94a3b8', textTransform: 'uppercase', letterSpacing: 1, marginBottom: 8 }}>{title}</div>
      {children}
    </div>
  );
}
