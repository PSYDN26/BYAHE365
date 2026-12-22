// postgres.js encodes a string sent to a json/jsonb parameter AGAIN, so
// `${JSON.stringify(x)}::jsonb` reaches SQL as a JSON string, not an object
// (every ->> read is null). That broke every order on Dec 22 ("fee changed"
// loop). Send objects with sql.json(x) instead. This test keeps it out.
import { assertEquals } from "jsr:@std/assert@1";

const BAD = /JSON\.stringify\([^`]*?\)\}\s*::\s*jsonb?\b/;

Deno.test("no function sends JSON.stringify(...) to a jsonb parameter", async () => {
  const offenders: string[] = [];
  const root = new URL("../", import.meta.url);
  for await (const dir of Deno.readDir(root)) {
    if (!dir.isDirectory) continue;
    for await (const f of Deno.readDir(new URL(`${dir.name}/`, root))) {
      if (!f.name.endsWith(".ts") || f.name.endsWith("_test.ts")) continue;
      const src = await Deno.readTextFile(new URL(`${dir.name}/${f.name}`, root));
      if (BAD.test(src)) offenders.push(`${dir.name}/${f.name}`);
    }
  }
  assertEquals(offenders, []);
});

Deno.test("the guard catches the old order-place line", () => {
  const old = "await db()`select food.place_order(${userId}::uuid, ${key}::uuid, ${hash}, ${JSON.stringify(body)}::jsonb) as r`;";
  assertEquals(BAD.test(old), true);
  assertEquals(BAD.test("${sql.json(body as never)}"), false);
});
