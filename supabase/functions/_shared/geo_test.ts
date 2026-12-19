import { assertEquals } from "jsr:@std/assert@1";
import { decodePolyline, isLatLng, routeCacheKey, routeCells } from "./geo.ts";

Deno.test("decodes polyline (precision 5 sample from Google docs)", () => {
  const pts = decodePolyline("_p~iF~ps|U_ulLnnqC_mqNvxq`@", 5);
  assertEquals(pts, [
    { lat: 38.5, lng: -120.2 },
    { lat: 40.7, lng: -120.95 },
    { lat: 43.252, lng: -126.453 },
  ]);
});

Deno.test("validates points", () => {
  assertEquals(isLatLng({ lat: 13.41, lng: 121.18 }), true);
  assertEquals(isLatLng({ lat: "13", lng: 121 }), false);
  assertEquals(isLatLng({ lat: 91, lng: 0 }), false);
  assertEquals(isLatLng(null), false);
});

Deno.test("route cells have no repeats and cache key is stable", () => {
  const a = { lat: 13.4115, lng: 121.1803 };
  const b = { lat: 13.4235, lng: 121.1966 };
  const cells = routeCells([a, a, b]);
  assertEquals(new Set(cells).size, cells.length);
  assertEquals(routeCacheKey(a, b, "moto-cheapest"), routeCacheKey(a, b, "moto-cheapest"));
});
