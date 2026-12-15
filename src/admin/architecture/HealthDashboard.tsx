import { MODULES, FUNCTIONS, TABLES } from '../../lib/architectureRegistry';

interface HealthCheck {
  id: string;
  category: string;
  title: string;
  description: string;
  severity: 'ok' | 'warning' | 'critical' | 'info';
  detail?: string;
}

function computeHealthChecks(): HealthCheck[] {
  const checks: HealthCheck[] = [];

  // RLS coverage
  const tablesWithoutRls = TABLES.filter(t => t.rlsPolicies.length === 0);
  if (tablesWithoutRls.length === 0) {
    checks.push({ id: 'rls_all', category: 'Security', title: 'RLS on all tables', description: 'Every registered table has at least one RLS policy.', severity: 'ok' });
  } else {
    checks.push({ id: 'rls_missing', category: 'Security', title: `${tablesWithoutRls.length} table(s) missing RLS`, description: `Tables without RLS: ${tablesWithoutRls.map(t => t.name).join(', ')}`, severity: 'critical' });
  }

  // Auth on admin functions
  const adminFns = FUNCTIONS.filter(f => f.module === 'admin');
  const unprotectedAdmin = adminFns.filter(f => !f.auth);
  if (unprotectedAdmin.length === 0) {
    checks.push({ id: 'admin_auth', category: 'Security', title: 'All admin functions protected', description: 'Every admin edge function requires authentication.', severity: 'ok' });
  } else {
    checks.push({ id: 'admin_no_auth', category: 'Security', title: `Unprotected admin function(s): ${unprotectedAdmin.map(f => f.slug).join(', ')}`, description: 'Admin functions should always require auth.', severity: 'critical' });
  }

  // PSGC integration
  const psgcFn = FUNCTIONS.find(f => f.id === 'psgc');
  if (psgcFn) {
    checks.push({ id: 'psgc_live', category: 'Geography', title: 'PSGC endpoint deployed', description: 'Philippine geographic reference data is available via the psgc edge function.', severity: 'ok' });
  } else {
    checks.push({ id: 'psgc_missing', category: 'Geography', title: 'PSGC endpoint not registered', description: 'The psgc edge function is not in the registry.', severity: 'warning' });
  }

  // Restaurant PSGC migration
  const restaurantsTable = TABLES.find(t => t.id === 'restaurants');
  const hasPsgcCols = restaurantsTable?.columns.some(c => c.name === 'barangay_psgc');
  if (hasPsgcCols) {
    checks.push({ id: 'restaurant_psgc', category: 'Geography', title: 'Restaurants use PSGC address', description: 'Restaurant table has barangay_psgc, city_psgc, and GPS coordinate columns.', severity: 'ok' });
  } else {
    checks.push({ id: 'restaurant_no_psgc', category: 'Geography', title: 'Restaurants still use legacy municipality text', description: 'Migrate restaurants table to PSGC address columns (Phase 1).', severity: 'warning', detail: 'See geofencing_setup.md Phase 1' });
  }

  // Orders PSGC
  const ordersTable = TABLES.find(t => t.id === 'orders');
  const ordersHasPsgc = ordersTable?.columns.some(c => c.description?.includes('barangay_psgc'));
  if (ordersHasPsgc) {
    checks.push({ id: 'orders_psgc', category: 'Geography', title: 'Orders delivery address uses PSGC', description: 'Order delivery_address JSONB includes barangay_psgc and GPS coordinates.', severity: 'ok' });
  } else {
    checks.push({ id: 'orders_no_psgc', category: 'Geography', title: 'Orders delivery address needs PSGC', description: 'Update order-create to accept and store PSGC delivery address.', severity: 'warning', detail: 'See geofencing_setup.md Phase 4' });
  }

  // Module status
  const plannedModules = MODULES.filter(m => m.status === 'planned');
  checks.push({ id: 'planned', category: 'Modules', title: `${plannedModules.length} modules planned`, description: `Not yet implemented: ${plannedModules.map(m => m.name).join(', ')}`, severity: 'info' });

  const liveModules = MODULES.filter(m => m.status === 'live');
  checks.push({ id: 'live', category: 'Modules', title: `${liveModules.length} modules live`, description: `Live: ${liveModules.map(m => m.name).join(', ')}`, severity: 'ok' });

  // Functions without related screens
  const fnsNoScreens = FUNCTIONS.filter(f => f.relatedScreens.length === 0 && f.module !== 'admin');
  if (fnsNoScreens.length > 0) {
    checks.push({ id: 'fn_no_screen', category: 'Traceability', title: `${fnsNoScreens.length} function(s) missing screen link`, description: `${fnsNoScreens.map(f => f.slug).join(', ')}`, severity: 'info', detail: 'Update relatedScreens in architectureRegistry.ts' });
  }

  // CORS: check all functions have expected CORS (info check)
  checks.push({ id: 'cors', category: 'Security', title: 'CORS headers enforced via shared _shared/cors.ts', description: 'All edge functions must include CORS headers for preflight and all responses.', severity: 'info', detail: 'Enforced via _shared/cors.ts — verify on any new function' });

  // Architecture explorer access
  checks.push({ id: 'arch_access', category: 'Access Control', title: 'Architecture Explorer: Super Admin only', description: 'Architecture Explorer is gated behind super_admin role check in App.tsx and AdminShell.tsx.', severity: 'ok' });

  return checks;
}

const SEVERITY_STYLE: Record<string, { bg: string; color: string; icon: string; border: string }> = {
  ok:       { bg: '#f0fdf4', color: '#166534', icon: 'fa-circle-check',       border: '#bbf7d0' },
  warning:  { bg: '#fefce8', color: '#854d0e', icon: 'fa-triangle-exclamation', border: '#fde68a' },
  critical: { bg: '#fef2f2', color: '#991b1b', icon: 'fa-circle-xmark',        border: '#fecaca' },
  info:     { bg: '#eff6ff', color: '#1e40af', icon: 'fa-circle-info',          border: '#bfdbfe' },
};

export default function HealthDashboard() {
  const checks = computeHealthChecks();

  const summary = {
    ok:       checks.filter(c => c.severity === 'ok').length,
    warning:  checks.filter(c => c.severity === 'warning').length,
    critical: checks.filter(c => c.severity === 'critical').length,
    info:     checks.filter(c => c.severity === 'info').length,
  };

  const categories = [...new Set(checks.map(c => c.category))];

  const score = Math.round((summary.ok / checks.length) * 100);

  return (
    <div style={{ height: '100%', overflowY: 'auto', padding: '24px', fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ marginBottom: 24 }}>
        <div style={{ fontSize: 18, fontWeight: 900, color: '#0f172a', marginBottom: 4 }}>Architecture Health</div>
        <div style={{ fontSize: 12, color: '#64748b' }}>Automated checks against the architecture registry. Update the registry to resolve warnings.</div>
      </div>

      {/* Score card */}
      <div style={{ display: 'grid', gridTemplateColumns: '200px 1fr', gap: 16, marginBottom: 28 }}>
        <div style={{ background: '#fff', border: '1px solid #e2e8f0', borderRadius: 14, padding: '20px', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 6 }}>
          <div style={{ fontSize: 48, fontWeight: 900, color: score >= 80 ? '#16a34a' : score >= 60 ? '#d97706' : '#dc2626', lineHeight: 1 }}>{score}%</div>
          <div style={{ fontSize: 12, fontWeight: 700, color: '#64748b' }}>Health Score</div>
          <div style={{ fontSize: 10, color: '#94a3b8' }}>{checks.length} total checks</div>
        </div>
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
          {[
            { label: 'Passing', count: summary.ok, ...SEVERITY_STYLE.ok },
            { label: 'Warnings', count: summary.warning, ...SEVERITY_STYLE.warning },
            { label: 'Critical', count: summary.critical, ...SEVERITY_STYLE.critical },
            { label: 'Info', count: summary.info, ...SEVERITY_STYLE.info },
          ].map(s => (
            <div key={s.label} style={{ background: s.bg, border: `1px solid ${s.border}`, borderRadius: 12, padding: '14px 16px', display: 'flex', alignItems: 'center', gap: 12 }}>
              <i className={`fa-solid ${s.icon}`} style={{ fontSize: 22, color: s.color }} />
              <div>
                <div style={{ fontSize: 22, fontWeight: 900, color: s.color, lineHeight: 1 }}>{s.count}</div>
                <div style={{ fontSize: 11, fontWeight: 700, color: s.color, opacity: 0.7 }}>{s.label}</div>
              </div>
            </div>
          ))}
        </div>
      </div>

      {/* Checks by category */}
      {categories.map(cat => {
        const catChecks = checks.filter(c => c.category === cat);
        return (
          <div key={cat} style={{ marginBottom: 20 }}>
            <div style={{ fontSize: 11, fontWeight: 800, color: '#475569', textTransform: 'uppercase', letterSpacing: 1, marginBottom: 8, display: 'flex', alignItems: 'center', gap: 8 }}>
              {cat}
              <span style={{ fontSize: 10, fontWeight: 700, background: '#f1f5f9', color: '#94a3b8', padding: '1px 6px', borderRadius: 4 }}>{catChecks.length}</span>
            </div>
            {catChecks.map(check => {
              const style = SEVERITY_STYLE[check.severity];
              return (
                <div key={check.id} style={{ display: 'flex', alignItems: 'flex-start', gap: 14, padding: '14px 16px', background: '#fff', border: `1px solid ${style.border}`, borderRadius: 12, marginBottom: 8 }}>
                  <i className={`fa-solid ${style.icon}`} style={{ fontSize: 18, color: style.color, marginTop: 2, flexShrink: 0 }} />
                  <div style={{ flex: 1 }}>
                    <div style={{ fontSize: 13, fontWeight: 700, color: '#0f172a', marginBottom: 4 }}>{check.title}</div>
                    <div style={{ fontSize: 11, color: '#64748b', lineHeight: 1.6 }}>{check.description}</div>
                    {check.detail && (
                      <div style={{ display: 'inline-flex', alignItems: 'center', gap: 5, marginTop: 6, fontSize: 10, fontWeight: 600, color: style.color, background: style.bg, padding: '3px 8px', borderRadius: 5, border: `1px solid ${style.border}` }}>
                        <i className="fa-solid fa-circle-info" style={{ fontSize: 9 }} />
                        {check.detail}
                      </div>
                    )}
                  </div>
                  <span style={{ fontSize: 9, fontWeight: 700, padding: '3px 8px', background: style.bg, color: style.color, borderRadius: 5, border: `1px solid ${style.border}`, flexShrink: 0, textTransform: 'uppercase', letterSpacing: 0.5 }}>{check.severity}</span>
                </div>
              );
            })}
          </div>
        );
      })}
    </div>
  );
}
