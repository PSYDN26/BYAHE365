// Cloudflare Worker in front of the OSRM container (D35).
// - Only callers with the shared x-routing-token header (our Edge Functions) get through.
// - Only /route/v1/driving/ and /table/v1/driving/ GETs are allowed.
// - A cron keeps the container warm 6 AM to 11 PM Manila.
import { Container, getContainer } from "@cloudflare/containers";

export class OsrmContainer extends Container {
  defaultPort = 5000;
  sleepAfter = "20m";
}

interface Env {
  OSRM: DurableObjectNamespace<OsrmContainer>;
  ROUTING_TOKEN: string;
}

const ALLOWED = /^\/(route|table)\/v1\/driving\/[-0-9.,;]+$/;

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/health") return new Response("ok");
    const token = request.headers.get("x-routing-token") ?? "";
    if (!env.ROUTING_TOKEN || !timingSafeEqual(token, env.ROUTING_TOKEN)) {
      return new Response("forbidden", { status: 403 });
    }
    if (request.method !== "GET" || !ALLOWED.test(url.pathname)) {
      return new Response("not found", { status: 404 });
    }
    const container = getContainer(env.OSRM, "mindoro");
    return container.fetch(new Request(url.toString(), { method: "GET" }));
  },

  // Runs every 10 min 06:00-22:59 Manila (22:00-14:59 UTC): one tiny route wakes the container.
  async scheduled(_event: ScheduledController, env: Env): Promise<void> {
    const container = getContainer(env.OSRM, "mindoro");
    await container.fetch(
      new Request("http://osrm/route/v1/driving/121.1803,13.4115;121.1966,13.4235?overview=false"),
    );
  },
};
