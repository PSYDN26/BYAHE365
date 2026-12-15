import { useState } from 'react';
import { FLOWS, TRACES, FlowStep } from '../../lib/architectureRegistry';

type FlowTab = 'app' | 'auth' | 'food_order' | 'trace';

const LAYER_STYLE: Record<string, { bg: string; color: string; icon: string; label: string }> = {
  user:      { bg: '#f0fdf4', color: '#166534',  icon: 'fa-user',          label: 'User' },
  frontend:  { bg: '#eff6ff', color: '#1e40af',  icon: 'fa-display',       label: 'Frontend' },
  gateway:   { bg: '#fdf4ff', color: '#7c3aed',  icon: 'fa-server',        label: 'Gateway' },
  edge_fn:   { bg: '#fff7ed', color: '#c2410c',  icon: 'fa-bolt',          label: 'Edge Function' },
  database:  { bg: '#f0fdfa', color: '#0f766e',  icon: 'fa-database',      label: 'Database' },
  external:  { bg: '#f1f5f9', color: '#475569',  icon: 'fa-arrow-up-right-from-square', label: 'External' },
};

interface StepNodeProps {
  step: FlowStep;
  isActive: boolean;
  isLast: boolean;
  onClick: () => void;
}

function StepNode({ step, isActive, isLast, onClick }: StepNodeProps) {
  const style = LAYER_STYLE[step.layer];
  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
      <div
        onClick={onClick}
        style={{
          display: 'flex', alignItems: 'center', gap: 14,
          background: isActive ? style.bg : '#fff',
          border: `1.5px solid ${isActive ? style.color : '#e2e8f0'}`,
          borderRadius: 12, padding: '12px 16px', cursor: 'pointer', width: '100%',
          boxShadow: isActive ? `0 0 0 3px ${style.color}22` : 'none',
          transition: 'all 0.15s',
        }}
        onMouseEnter={e => { if (!isActive) e.currentTarget.style.borderColor = '#94a3b8'; }}
        onMouseLeave={e => { if (!isActive) e.currentTarget.style.borderColor = '#e2e8f0'; }}
      >
        <div style={{ width: 36, height: 36, borderRadius: 10, background: isActive ? style.color : '#f1f5f9', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
          <i className={`fa-solid ${style.icon}`} style={{ fontSize: 15, color: isActive ? '#fff' : '#94a3b8' }} />
        </div>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 3 }}>
            <span style={{ fontSize: 8, fontWeight: 700, color: style.color, background: `${style.color}18`, padding: '2px 6px', borderRadius: 4, textTransform: 'uppercase', letterSpacing: 0.5 }}>{style.label}</span>
            {step.file && <code style={{ fontSize: 9, color: '#94a3b8', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{step.file}</code>}
          </div>
          <div style={{ fontSize: 13, fontWeight: 700, color: '#0f172a', marginBottom: isActive ? 4 : 0 }}>{step.label}</div>
          {isActive && <div style={{ fontSize: 11, color: '#64748b', lineHeight: 1.6 }}>{step.description}</div>}
          {isActive && step.detail && <div style={{ fontSize: 11, color: '#475569', marginTop: 4, fontStyle: 'italic' }}>{step.detail}</div>}
        </div>
        <i className={`fa-solid ${isActive ? 'fa-chevron-up' : 'fa-chevron-down'}`} style={{ fontSize: 10, color: '#cbd5e1', flexShrink: 0 }} />
      </div>
      {!isLast && (
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', margin: '4px 0' }}>
          <div style={{ width: 2, height: 12, background: '#e2e8f0' }} />
          <i className="fa-solid fa-chevron-down" style={{ fontSize: 9, color: '#cbd5e1' }} />
        </div>
      )}
    </div>
  );
}

export default function FlowDiagram() {
  const [activeTab, setActiveTab] = useState<FlowTab>('app');
  const [activeStep, setActiveStep] = useState<string | null>(null);
  const [traceId, setTraceId] = useState(TRACES[0]?.id ?? null);
  const [traceStep, setTraceStep] = useState<string | null>(null);
  const [isAnimating, setIsAnimating] = useState(false);
  const [animStep, setAnimStep] = useState(-1);

  const TABS: Array<{ id: FlowTab; label: string; icon: string }> = [
    { id: 'app', label: 'App Flow', icon: 'fa-arrow-right-arrow-left' },
    { id: 'auth', label: 'Auth Flow', icon: 'fa-lock' },
    { id: 'food_order', label: 'Food Order Flow', icon: 'fa-utensils' },
    { id: 'trace', label: 'Execution Trace', icon: 'fa-bug' },
  ];

  const flowMap: Record<string, string> = { app: 'app_flow', auth: 'auth_flow', food_order: 'food_order_flow' };
  const currentFlow = activeTab !== 'trace' ? FLOWS.find(f => f.id === flowMap[activeTab]) : null;
  const currentTrace = TRACES.find(t => t.id === traceId);

  function runAnimation() {
    if (!currentTrace) return;
    setIsAnimating(true);
    setAnimStep(0);
    currentTrace.steps.forEach((_, i) => {
      setTimeout(() => {
        setAnimStep(i);
        if (i === currentTrace.steps.length - 1) setIsAnimating(false);
      }, i * 600);
    });
  }

  const stepsToRender: FlowStep[] = activeTab === 'trace' ? (currentTrace?.steps ?? []) : (currentFlow?.steps ?? []);

  return (
    <div style={{ height: '100%', display: 'flex', flexDirection: 'column', fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      {/* Tabs */}
      <div style={{ borderBottom: '1px solid #e2e8f0', padding: '0 24px', background: '#fff', flexShrink: 0, display: 'flex', gap: 4 }}>
        {TABS.map(t => (
          <button key={t.id} onClick={() => { setActiveTab(t.id); setActiveStep(null); setAnimStep(-1); }} style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '12px 14px', border: 'none', background: 'transparent', cursor: 'pointer', fontSize: 12, fontWeight: 700, color: activeTab === t.id ? '#0F5C4D' : '#94a3b8', borderBottom: `2px solid ${activeTab === t.id ? '#0F5C4D' : 'transparent'}`, marginBottom: -1, fontFamily: 'inherit' }}>
            <i className={`fa-solid ${t.icon}`} style={{ fontSize: 11 }} />
            {t.label}
          </button>
        ))}
      </div>

      <div style={{ flex: 1, overflowY: 'auto', padding: '24px' }}>
        {/* Header */}
        {currentFlow && (
          <div style={{ marginBottom: 24 }}>
            <div style={{ fontSize: 16, fontWeight: 900, color: '#0f172a', marginBottom: 4 }}>{currentFlow.name}</div>
            <div style={{ fontSize: 12, color: '#64748b' }}>{currentFlow.description}</div>
          </div>
        )}

        {/* Trace header */}
        {activeTab === 'trace' && (
          <div style={{ marginBottom: 24 }}>
            <div style={{ fontSize: 16, fontWeight: 900, color: '#0f172a', marginBottom: 8 }}>Execution Trace</div>
            <div style={{ display: 'flex', gap: 10, alignItems: 'center', marginBottom: 14 }}>
              {TRACES.map(t => (
                <button key={t.id} onClick={() => { setTraceId(t.id); setAnimStep(-1); }} style={{ padding: '7px 14px', borderRadius: 8, border: `1.5px solid ${traceId === t.id ? '#0F5C4D' : '#e2e8f0'}`, background: traceId === t.id ? '#f0fdf4' : '#fff', color: traceId === t.id ? '#0F5C4D' : '#64748b', fontSize: 12, fontWeight: 700, cursor: 'pointer', fontFamily: 'inherit' }}>
                  {t.name}
                </button>
              ))}
            </div>
            {currentTrace && (
              <div style={{ display: 'flex', gap: 10, alignItems: 'center' }}>
                <div style={{ fontSize: 12, color: '#64748b', flex: 1 }}>{currentTrace.description}</div>
                <button onClick={runAnimation} disabled={isAnimating} style={{ display: 'flex', alignItems: 'center', gap: 7, padding: '8px 16px', borderRadius: 9, border: 'none', background: isAnimating ? '#e2e8f0' : '#0F5C4D', color: isAnimating ? '#94a3b8' : '#fff', fontSize: 12, fontWeight: 700, cursor: isAnimating ? 'not-allowed' : 'pointer', fontFamily: 'inherit' }}>
                  <i className={`fa-solid ${isAnimating ? 'fa-spinner fa-spin' : 'fa-play'}`} style={{ fontSize: 11 }} />
                  {isAnimating ? 'Tracing...' : 'Trace Request'}
                </button>
              </div>
            )}
          </div>
        )}

        {/* Layer legend */}
        <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap', marginBottom: 20 }}>
          {Object.entries(LAYER_STYLE).map(([layer, style]) => (
            <div key={layer} style={{ display: 'flex', alignItems: 'center', gap: 5, padding: '3px 8px', background: style.bg, borderRadius: 6 }}>
              <i className={`fa-solid ${style.icon}`} style={{ fontSize: 9, color: style.color }} />
              <span style={{ fontSize: 10, fontWeight: 700, color: style.color }}>{style.label}</span>
            </div>
          ))}
        </div>

        {/* Steps */}
        <div style={{ maxWidth: 620 }}>
          {stepsToRender.map((step, i) => {
            const isAnim = activeTab === 'trace' && animStep >= 0;
            const isActive = isAnim ? animStep >= i : activeStep === step.id;
            const isFocused = isAnim ? animStep === i : false;
            return (
              <div key={step.id} style={{ opacity: isAnim && animStep < i ? 0.3 : 1, transition: 'opacity 0.3s', transform: isFocused ? 'scale(1.01)' : 'none' }}>
                <StepNode step={step} isActive={isActive} isLast={i === stepsToRender.length - 1} onClick={() => setActiveStep(activeStep === step.id ? null : step.id)} />
              </div>
            );
          })}
        </div>

        {stepsToRender.length === 0 && (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', height: 200, color: '#94a3b8', fontSize: 13 }}>
            Select a trace scenario to begin.
          </div>
        )}
      </div>
    </div>
  );
}
