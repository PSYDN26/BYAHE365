export interface SlaPhase {
  started_at: string | null;
  deadline_at: string | null;
  completed_at: string | null;
  sla_minutes: number | null;
  breached: boolean;
}

export interface SlaLog {
  phases: {
    merchant_acceptance?: SlaPhase;
    preparation?: SlaPhase;
    rider_assignment?: SlaPhase;
    delivery?: SlaPhase;
  };
  total_eta_minutes: number | null;
  cycle_started_at: string | null;
  cycle_completed_at: string | null;
  total_cycle_minutes: number | null;
}

export function makePhase(startedAt: string, slaMinutes: number): SlaPhase {
  const started = new Date(startedAt);
  const deadline = new Date(started.getTime() + slaMinutes * 60000);
  return {
    started_at: started.toISOString(),
    deadline_at: deadline.toISOString(),
    completed_at: null,
    sla_minutes: slaMinutes,
    breached: false,
  };
}

export function completePhase(phase: SlaPhase, completedAt: string): SlaPhase {
  return { ...phase, completed_at: completedAt };
}

export function initSlaLog(now: string): SlaLog {
  return {
    phases: {
      merchant_acceptance: makePhase(now, 5),
    },
    total_eta_minutes: 40,
    cycle_started_at: now,
    cycle_completed_at: null,
    total_cycle_minutes: null,
  };
}
