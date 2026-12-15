import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey",
};

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

async function verifyToken(req: Request) {
  const auth = req.headers.get("Authorization") ?? "";
  const token = auth.replace("Bearer ", "").trim();
  if (!token) throw new Error("Missing token");
  const secret = Deno.env.get("BYAHE_JWT_SECRET")!;
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" }, false, ["verify"]
  );
  const payload = await verify(token, key);
  return payload as { sub: string; byahe_id: string; roles: string[] };
}

const RIDER_TRANSITIONS: Record<string, string[]> = {
  assigned: ["on_the_way"],
  on_the_way: ["delivered"],
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    const { order_id, status } = await req.json();
    if (!order_id || !status) return json({ error: "order_id and status are required" }, 400);

    const { data: order } = await supabase
      .from("orders")
      .select("*")
      .eq("id", order_id)
      .eq("rider_name", claims.byahe_id)
      .maybeSingle();

    if (!order) return json({ error: "Order not found or not assigned to you" }, 404);

    const allowed = RIDER_TRANSITIONS[order.status] ?? [];
    if (!allowed.includes(status)) {
      return json({ error: `Cannot transition from ${order.status} to ${status}` }, 400);
    }

    const now = new Date().toISOString();
    const updates: Record<string, unknown> = { status };

    if (status === "on_the_way") updates.on_the_way_at = now;

    if (status === "delivered") {
      updates.delivered_at = now;

      const { data: rider } = await supabase
        .from("riders")
        .select("id, active_order_count, total_deliveries")
        .eq("byahe_id", claims.byahe_id)
        .maybeSingle();

      const newCount = Math.max(0, (rider?.active_order_count ?? 1) - 1);
      await supabase.from("riders").update({
        active_order_count: newCount,
        status: newCount > 0 ? "busy" : "online",
        total_deliveries: (rider?.total_deliveries ?? 0) + 1,
      }).eq("byahe_id", claims.byahe_id);

      const slaLog = (order.sla_log as any) ?? { phases: {} };
      if (slaLog.phases.delivery) slaLog.phases.delivery.completed_at = now;
      slaLog.cycle_completed_at = now;
      if (slaLog.cycle_started_at) {
        slaLog.total_cycle_minutes = Math.round(
          (new Date(now).getTime() - new Date(slaLog.cycle_started_at).getTime()) / 60000
        );
      }
      updates.sla_log = slaLog;
    }

    const { data: updated, error } = await supabase
      .from("orders")
      .update(updates)
      .eq("id", order_id)
      .select()
      .single();

    if (error) throw error;
    return json({ success: true, order: updated });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
