import { useState } from 'react';
import { searchRegistry, MODULES, SCREENS, FUNCTIONS, TABLES, PERSONAS } from '../../lib/architectureRegistry';

const TYPE_STYLE: Record<string, { icon: string; color: string; bg: string; label: string }> = {
  module:   { icon: 'fa-cube',    color: '#0F5C4D', bg: '#f0fdf4', label: 'Module' },
  screen:   { icon: 'fa-display', color: '#1e40af', bg: '#eff6ff', label: 'Screen' },
  function: { icon: 'fa-bolt',    color: '#c2410c', bg: '#fff7ed', label: 'Edge Fn' },
  table:    { icon: 'fa-table',   color: '#0f766e', bg: '#f0fdfa', label: 'Table' },
  persona:  { icon: 'fa-user',    color: '#7c3aed', bg: '#f5f3ff', label: 'Persona' },
};

function getSubtitle(type: string, item: Record<string, unknown>): string {
  if (type === 'screen') return String(item.path ?? '');
  if (type === 'function') return `${(item.methods as string[] | undefined)?.join('/') ?? ''} · ${item.slug}`;
  if (type === 'table') return `${(item.columns as unknown[] | undefined)?.length ?? 0} columns`;
  if (type === 'persona') return `${(item.roles as string[] | undefined)?.join(', ') ?? ''}`;
  return '';
}

export default function ArchSearch() {
  const [query, setQuery] = useState('');
  const [focused, setFocused] = useState(false);

  const results = query.length > 1 ? searchRegistry(query) : [];

  const counts = {
    total: MODULES.length + SCREENS.length + FUNCTIONS.length + TABLES.length + PERSONAS.length,
    modules: MODULES.length, screens: SCREENS.length, functions: FUNCTIONS.length,
    tables: TABLES.length, personas: PERSONAS.length,
  };

  return (
    <div style={{ height: '100%', display: 'flex', flexDirection: 'column', fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Search bar */}
      <div style={{ padding: '24px', borderBottom: '1px solid #e2e8f0', background: '#fff', flexShrink: 0 }}>
        <div style={{ fontSize: 16, fontWeight: 900, color: '#0f172a', marginBottom: 4 }}>Architecture Search</div>
        <div style={{ fontSize: 12, color: '#64748b', marginBottom: 16 }}>
          Search across {counts.total} registered artifacts: modules, screens, edge functions, tables, and personas.
        </div>
        <div style={{ display: 'flex', alignItems: 'center', background: focused ? '#fff' : '#f8fafc', border: `2px solid ${focused ? '#0F5C4D' : '#e2e8f0'}`, borderRadius: 12, padding: '0 16px', gap: 10, height: 48, transition: 'border-color 0.15s' }}>
          <i className="fa-solid fa-magnifying-glass" style={{ fontSize: 16, color: focused ? '#0F5C4D' : '#94a3b8' }} />
          <input
            value={query}
            onChange={e => setQuery(e.target.value)}
            onFocus={() => setFocused(true)}
            onBlur={() => setFocused(false)}
            placeholder="Search modules, screens, functions, tables, personas..."
            style={{ flex: 1, border: 'none', outline: 'none', background: 'transparent', fontSize: 14, color: '#0f172a', fontFamily: 'inherit' }}
          />
          {query && (
            <button onClick={() => setQuery('')} style={{ background: 'transparent', border: 'none', cursor: 'pointer', color: '#94a3b8', padding: 0, display: 'flex', alignItems: 'center' }}>
              <i className="fa-solid fa-xmark" style={{ fontSize: 14 }} />
            </button>
          )}
        </div>

        {/* Type counts */}
        <div style={{ display: 'flex', gap: 8, marginTop: 12, flexWrap: 'wrap' }}>
          {Object.entries(TYPE_STYLE).map(([type, style]) => (
            <div key={type} style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '4px 10px', background: style.bg, borderRadius: 7 }}>
              <i className={`fa-solid ${style.icon}`} style={{ fontSize: 10, color: style.color }} />
              <span style={{ fontSize: 10, fontWeight: 700, color: style.color }}>{style.label}</span>
              <span style={{ fontSize: 10, fontWeight: 800, color: style.color }}>{counts[type as keyof typeof counts]}</span>
            </div>
          ))}
        </div>
      </div>

      {/* Results */}
      <div style={{ flex: 1, overflowY: 'auto', padding: '16px 24px' }}>
        {query.length <= 1 && (
          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', height: '60%', gap: 12, color: '#94a3b8' }}>
            <i className="fa-solid fa-magnifying-glass" style={{ fontSize: 36 }} />
            <div style={{ fontSize: 14, fontWeight: 600 }}>Type at least 2 characters to search</div>
            <div style={{ fontSize: 12 }}>Try: "auth", "food", "order", "user", "restaurant", "KYC"</div>
          </div>
        )}

        {query.length > 1 && results.length === 0 && (
          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', height: '40%', gap: 12, color: '#94a3b8' }}>
            <i className="fa-solid fa-face-thinking" style={{ fontSize: 32 }} />
            <div style={{ fontSize: 14, fontWeight: 600 }}>No results for "{query}"</div>
          </div>
        )}

        {results.length > 0 && (
          <>
            <div style={{ fontSize: 12, fontWeight: 700, color: '#64748b', marginBottom: 14 }}>
              {results.length} result{results.length !== 1 ? 's' : ''} for "{query}"
            </div>

            {/* Group by type */}
            {(['module','screen','function','table','persona'] as const).map(type => {
              const group = results.filter(r => r.type === type);
              if (group.length === 0) return null;
              const style = TYPE_STYLE[type];
              return (
                <div key={type} style={{ marginBottom: 20 }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 6, marginBottom: 8 }}>
                    <div style={{ width: 20, height: 20, borderRadius: 5, background: style.bg, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                      <i className={`fa-solid ${style.icon}`} style={{ fontSize: 9, color: style.color }} />
                    </div>
                    <span style={{ fontSize: 10, fontWeight: 800, color: style.color, textTransform: 'uppercase', letterSpacing: 0.8 }}>{style.label}s</span>
                    <span style={{ fontSize: 10, fontWeight: 700, color: '#94a3b8', background: '#f1f5f9', padding: '1px 6px', borderRadius: 4 }}>{group.length}</span>
                  </div>
                  {group.map(({ item }, i) => {
                    const itemObj = item as Record<string, unknown>;
                    return (
                      <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '10px 14px', background: '#fff', border: '1px solid #e2e8f0', borderRadius: 10, marginBottom: 6, cursor: 'pointer', transition: 'box-shadow 0.1s' }}
                        onMouseEnter={e => { e.currentTarget.style.boxShadow = '0 2px 8px rgba(0,0,0,0.06)'; }}
                        onMouseLeave={e => { e.currentTarget.style.boxShadow = 'none'; }}
                      >
                        <div style={{ width: 36, height: 36, borderRadius: 10, background: style.bg, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
                          <i className={`fa-solid ${style.icon}`} style={{ fontSize: 15, color: style.color }} />
                        </div>
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <div style={{ fontSize: 13, fontWeight: 700, color: '#0f172a', marginBottom: 2 }}>
                            {String(itemObj.name ?? itemObj.label ?? '')}
                          </div>
                          <div style={{ fontSize: 11, color: '#94a3b8', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                            {getSubtitle(type, itemObj)}
                          </div>
                          <div style={{ fontSize: 11, color: '#64748b', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                            {String(itemObj.description ?? '')}
                          </div>
                        </div>
                        <span style={{ fontSize: 9, fontWeight: 700, padding: '2px 6px', background: style.bg, color: style.color, borderRadius: 4, flexShrink: 0 }}>{style.label}</span>
                      </div>
                    );
                  })}
                </div>
              );
            })}
          </>
        )}
      </div>
    </div>
  );
}
