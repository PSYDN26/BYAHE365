import { assertEquals } from "jsr:@std/assert@1";
import { ruleError } from "./action.ts";

Deno.test("SQL rule errors become clear answers", async () => {
  const r = ruleError('ERROR: no_riders_online (SQLSTATE 22023)');
  assertEquals(r?.status, 409);
  assertEquals((await r!.json()).error.code, "no_riders_online");
  assertEquals(ruleError("beyond_store_limit")?.status, 422);
  assertEquals(ruleError("own_store_order")?.status, 403);
});

Deno.test("other errors are not mapped", () => {
  assertEquals(ruleError("connection reset"), null);
});
