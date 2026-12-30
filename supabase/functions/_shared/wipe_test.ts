import { assertEquals } from "jsr:@std/assert@1";
import { fileGroups, isStaging, STAGING_URL } from "./wipe.ts";

Deno.test("only the staging project may wipe", () => {
  assertEquals(isStaging(STAGING_URL), true);
  assertEquals(isStaging(`${STAGING_URL}/`), true);
  assertEquals(isStaging("https://someotherproject.supabase.co"), false);
  assertEquals(isStaging(`${STAGING_URL}.example.com`), false);
  assertEquals(isStaging(""), false);
  assertEquals(isStaging(undefined), false);
});

Deno.test("files are grouped per bucket", () => {
  const files = ["a", "b", "c"].map((path) => ({ bucket: "kyc", path }));
  assertEquals(fileGroups([...files, { bucket: "chat", path: "x" }], 2), [
    { bucket: "kyc", paths: ["a", "b"] },
    { bucket: "kyc", paths: ["c"] },
    { bucket: "chat", paths: ["x"] },
  ]);
  assertEquals(fileGroups([]), []);
});
