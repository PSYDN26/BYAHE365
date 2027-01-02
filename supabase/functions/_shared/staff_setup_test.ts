import { assertEquals } from "jsr:@std/assert@1";
import { parseSetup, strongEnough } from "./staff_setup.ts";

Deno.test("set-up input is checked", () => {
  assertEquals(parseSetup(null), "bad_request");
  assertEquals(parseSetup({ email: "bad", code: "ABCDE-FGHJK", password: "abc12345" }), "bad_request");
  assertEquals(parseSetup({ email: "a@b.test", code: "short", password: "abc12345" }), "bad_request");
  assertEquals(parseSetup({ email: "a@b.test", code: "ABCDE-FGHJK", password: "abcdefgh" }), "weak_password");
  assertEquals(parseSetup({ email: " A@B.test ", code: "ABCDE-FGHJK", password: "abc12345" }), {
    email: "a@b.test",
    code: "ABCDE-FGHJK",
    password: "abc12345",
  });
});

Deno.test("password rule", () => {
  assertEquals(strongEnough("abc12345"), true);
  assertEquals(strongEnough("12345678"), false);
  assertEquals(strongEnough("a1"), false);
});
