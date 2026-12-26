import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { osrmRoute, RoutingNotConfigured } from "./routing.ts";

const calapan = { lat: 13.4115, lng: 121.1803 };
const port = { lat: 13.4235, lng: 121.1966 };

function fixture(status: number, body: unknown): { fn: typeof fetch; urls: string[] } {
  const urls: string[] = [];
  const fn = ((input: string | URL | Request) => {
    urls.push(String(input));
    return Promise.resolve(new Response(JSON.stringify(body), { status }));
  }) as typeof fetch;
  return { fn, urls };
}

Deno.test("no ROUTING_URL -> RoutingNotConfigured (never a made-up fare)", async () => {
  await assertRejects(() => osrmRoute(calapan, port, { baseUrl: "" }), RoutingNotConfigured);
});

Deno.test("OSRM Ok -> rounded road distance, duration and geometry", async () => {
  const f = fixture(200, { code: "Ok", routes: [{ distance: 2412.6, duration: 301.4, geometry: "abc" }] });
  const r = await osrmRoute(calapan, port, { baseUrl: "https://routing.test/", token: "t", fetchFn: f.fn });
  assertEquals(r, { distance_m: 2413, duration_s: 301, polyline6: "abc" });
  assertEquals(
    f.urls[0],
    "https://routing.test/route/v1/driving/121.1803,13.4115;121.1966,13.4235?overview=full&geometries=polyline6&alternatives=false",
  );
});

Deno.test("OSRM NoRoute -> null", async () => {
  const f = fixture(200, { code: "NoRoute", routes: [] });
  assertEquals(await osrmRoute(calapan, port, { baseUrl: "https://routing.test", token: "t", fetchFn: f.fn }), null);
});

Deno.test("OSRM down -> error (caller answers busy)", async () => {
  const f = fixture(502, {});
  await assertRejects(() => osrmRoute(calapan, port, { baseUrl: "https://routing.test", token: "t", fetchFn: f.fn }));
});
