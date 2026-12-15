import { useState } from 'react';
import { useAuth } from '../lib/AuthContext';
import { useNavigate } from '../lib/router';
import EcosystemCanvas from './architecture/EcosystemCanvas';
import ModuleDetail from './architecture/ModuleDetail';
import DatabaseExplorer from './architecture/DatabaseExplorer';
import ApiExplorer from './architecture/ApiExplorer';
import FlowDiagram from './architecture/FlowDiagram';
import PersonaExplorer from './architecture/PersonaExplorer';
import ArchSearch from './architecture/ArchSearch';
import HealthDashboard from './architecture/HealthDashboard';
import { MODULES, TABLES, FUNCTIONS, SCREENS } from '../lib/architectureRegistry';

type Tab = 'ecosystem' | 'database' | 'api' | 'flows' | 'personas' | 'search' | 'health';

const TABS: Array<{ id: Tab; label: string; icon: string }> = [
  { id: 'ecosystem', label: 'Ecosystem', icon: 'fa-diagram-project' },
  { id: 'database',  label: 'Database',  icon: 'fa-database' },
  { id: 'api',       label: 'API',        icon: 'fa-bolt' },
  { id: 'flows',     label: 'Flows',      icon: 'fa-arrow-right-arrow-left' },
  { id: 'personas',  label: 'Personas',   icon: 'fa-users' },
  { id: 'search',    label: 'Search',     icon: 'fa-magnifying-glass' },
  { id: 'health',    label: 'Health',     icon: 'fa-heart-pulse' },
];

const GREEN = '#0F5C4D';
const ORANGE = '#F7941D';

export default function ArchitectureExplorer() {
  const { user } = useAuth();
  const navigate = useNavigate();
  const [tab, setTab] = useState<Tab>('ecosystem');
  const [selectedModule, setSelectedModule] = useState<string | null>(null);

  const isSuperAdmin = user?.roles?.includes('super_admin');

  if (!isSuperAdmin) {
    return (
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', height: '100%', flexDirection: 'column', gap: 16, fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
        <div style={{ width: 60, height: 60, borderRadius: 16, background: '#fee2e2', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <i className="fa-solid fa-lock" style={{ fontSize: 24, color: '#dc2626' }} />
        </div>
        <div style={{ fontSize: 16, fontWeight: 800, color: '#0f172a' }}>Super Admin Only</div>
        <div style={{ fontSize: 13, color: '#64748b' }}>The Architecture Explorer is restricted to super_admin role.</div>
        <button onClick={() => navigate('/admin')} style={{ padding: '8px 18px', borderRadius: 9, border: 'none', background: GREEN, color: '#fff', fontSize: 13, fontWeight: 700, cursor: 'pointer', fontFamily: 'inherit' }}>Back to Dashboard</button>
      </div>
    );
  }

  const liveCount = MODULES.filter(m => m.status === 'live').length;
  const plannedCount = MODULES.filter(m => m.status === 'planned').length;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', height: '100%', fontFamily: "'Plus Jakarta Sans', sans-serif", background: '#f8fafc' }}>
      {/* Top bar */}
      <div style={{ background: '#0f172a', padding: '0 28px', display: 'flex', alignItems: 'center', gap: 24, height: 56, flexShrink: 0 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <div style={{ width: 32, height: 32, borderRadius: 9, background: `${GREEN}cc`, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <i className="fa-solid fa-diagram-project" style={{ fontSize: 15, color: '#fff' }} />
          </div>
          <div>
            <div style={{ fontSize: 13, fontWeight: 900, color: '#fff', lineHeight: 1 }}>Architecture Explorer</div>
            <div style={{ fontSize: 10, color: 'rgba(255,255,255,0.4)', marginTop: 1 }}>Byahe365 · Super Admin</div>
          </div>
        </div>

        {/* Quick stats */}
        <div style={{ display: 'flex', gap: 16, marginLeft: 8 }}>
          {[
            { icon: 'fa-cube',    value: liveCount,          label: 'live modules',  color: '#34d399' },
            { icon: 'fa-bolt',    value: FUNCTIONS.length,   label: 'edge fns',      color: '#fb923c' },
            { icon: 'fa-table',   value: TABLES.length,      label: 'tables',        color: '#22d3ee' },
            { icon: 'fa-display', value: SCREENS.length,     label: 'screens',       color: '#a78bfa' },
          ].map(s => (
            <div key={s.label} style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <i className={`fa-solid ${s.icon}`} style={{ fontSize: 11, color: s.color }} />
              <span style={{ fontSize: 11, fontWeight: 800, color: '#fff' }}>{s.value}</span>
              <span style={{ fontSize: 10, color: 'rgba(255,255,255,0.35)', fontWeight: 500 }}>{s.label}</span>
            </div>
          ))}
          {plannedCount > 0 && (
            <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <i className="fa-solid fa-clock" style={{ fontSize: 11, color: '#94a3b8' }} />
              <span style={{ fontSize: 11, fontWeight: 700, color: '#94a3b8' }}>{plannedCount} planned</span>
            </div>
          )}
        </div>

        {/* Tab nav (in top bar for compact layout) */}
        <div style={{ display: 'flex', gap: 2, marginLeft: 'auto' }}>
          {TABS.map(t => (
            <button key={t.id} onClick={() => { setTab(t.id); if (t.id !== 'ecosystem') setSelectedModule(null); }} style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '6px 12px', border: 'none', background: tab === t.id ? `${GREEN}cc` : 'transparent', color: tab === t.id ? '#fff' : 'rgba(255,255,255,0.45)', fontSize: 11, fontWeight: 700, borderRadius: 8, cursor: 'pointer', fontFamily: 'inherit', transition: 'all 0.15s' }}
              onMouseEnter={e => { if (tab !== t.id) e.currentTarget.style.background = 'rgba(255,255,255,0.08)'; }}
              onMouseLeave={e => { if (tab !== t.id) e.currentTarget.style.background = 'transparent'; }}
            >
              <i className={`fa-solid ${t.icon}`} style={{ fontSize: 11 }} />
              {t.label}
            </button>
          ))}
        </div>
      </div>

      {/* Breadcrumb */}
      {tab === 'ecosystem' && (
        <div style={{ padding: '10px 24px', background: '#fff', borderBottom: '1px solid #f1f5f9', display: 'flex', alignItems: 'center', gap: 6, fontSize: 12, color: '#64748b', flexShrink: 0 }}>
          <i className="fa-solid fa-diagram-project" style={{ fontSize: 11 }} />
          <span style={{ fontWeight: 600 }}>Ecosystem</span>
          {selectedModule && (
            <>
              <i className="fa-solid fa-chevron-right" style={{ fontSize: 9, color: '#cbd5e1' }} />
              <span style={{ fontWeight: 700, color: '#0f172a' }}>{MODULES.find(m => m.id === selectedModule)?.name}</span>
              <button onClick={() => setSelectedModule(null)} style={{ marginLeft: 6, background: 'transparent', border: 'none', color: '#94a3b8', cursor: 'pointer', fontSize: 11, display: 'flex', alignItems: 'center', gap: 4, fontFamily: 'inherit', padding: 0 }}>
                <i className="fa-solid fa-xmark" style={{ fontSize: 10 }} /> deselect
              </button>
            </>
          )}
          {!selectedModule && <span style={{ marginLeft: 'auto', fontSize: 11, color: '#94a3b8' }}>Click any module to drill down</span>}
        </div>
      )}

      {/* Main content */}
      <div style={{ flex: 1, overflow: 'hidden', position: 'relative' }}>

        {/* Ecosystem tab */}
        {tab === 'ecosystem' && (
          <div style={{ display: 'flex', height: '100%' }}>
            <div style={{ flex: 1, overflow: 'hidden', padding: 16 }}>
              <EcosystemCanvas
                selectedId={selectedModule}
                onSelect={id => setSelectedModule(selectedModule === id ? null : id)}
              />
            </div>
            {selectedModule && (
              <ModuleDetail
                moduleId={selectedModule}
                onClose={() => setSelectedModule(null)}
                onNavigateToTable={() => { setTab('database'); setSelectedModule(null); }}
                onNavigateToFunction={() => { setTab('api'); setSelectedModule(null); }}
              />
            )}
          </div>
        )}

        {/* Database tab */}
        {tab === 'database' && (
          <div style={{ height: '100%', background: '#fff' }}>
            <DatabaseExplorer />
          </div>
        )}

        {/* API tab */}
        {tab === 'api' && (
          <div style={{ height: '100%', background: '#fff' }}>
            <ApiExplorer />
          </div>
        )}

        {/* Flows tab */}
        {tab === 'flows' && (
          <div style={{ height: '100%', background: '#fff' }}>
            <FlowDiagram />
          </div>
        )}

        {/* Personas tab */}
        {tab === 'personas' && (
          <div style={{ height: '100%', background: '#fff' }}>
            <PersonaExplorer />
          </div>
        )}

        {/* Search tab */}
        {tab === 'search' && (
          <div style={{ height: '100%', background: '#fff' }}>
            <ArchSearch />
          </div>
        )}

        {/* Health tab */}
        {tab === 'health' && (
          <div style={{ height: '100%', background: '#f8fafc' }}>
            <HealthDashboard />
          </div>
        )}
      </div>
    </div>
  );
}
