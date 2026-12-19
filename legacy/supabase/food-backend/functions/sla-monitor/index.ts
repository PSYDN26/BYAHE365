import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey",
};

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const body = await req.json().catch(() => ({}));
    const targetOrderId = body.order_id;
    const now = new Date();

    let query = supabase
      .from("orders")
      .select("id, sla_log, status")
      .in("status", ["pending", "accepted", "preparing", "ready", "assigned", "on_the_way"]);

    if (targetOrderId) query = query.eq("id", targetOrderId);

    const { data: orders } = await query;
    const breaches: Array<{ order_id: string; phase: string; minutes_overdue: number }> = [];

    for (const order of orders ?? []) {
      const slaLog = order.sla_log as any;
      if (!slaLog?.phases) continue;
      let updated = false;

      for (const [phase, p] of Object.entries(slaLog.phases) as Array<[string, any]>) {
        if (!p?.started_at || p.completed_at || p.breached) continue;
        if (!p.deadline_at) continue;
        const deadline = new Date(p.deadline_at);
        if (now > deadline) {
          const minsOverdue = Math.round((now.getTime() - deadline.getTime()) / 60000);
          slaLog.phases[phase].breached = true;
          updated = true;
          breaches.push({ order_id: order.id, phase, minutes_overdue: minsOverdue });
          await supabase.from("sla_breaches").upsert({
            order_id: order.id,
            phase,
            deadline_at: p.deadline_at,
            breached_at: now.toISOString(),
            minutes_overdue: minsOverdue,
          }, { onConflict: "order_id,phase" });
        }
      }

      if (updated) {
        await supabase.from("orders").update({ sla_log: slaLog }).eq("id", order.id);
      }
    }

    return json({ checked_orders: orders?.length ?? 0, breached_orders: breaches.length, breaches });
  } catch (e: any) {
    return json({ error: e.message }, 400);
  }
});
