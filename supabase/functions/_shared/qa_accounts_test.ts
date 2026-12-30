import { assertEquals } from "jsr:@std/assert@1";
import { readAccounts } from "./qa_accounts.ts";

const saved = { merchant: "+639170000001", rider: "+639170000002", password: "secret1" };

Deno.test("typed values win, empty fields use what was saved", () => {
  assertEquals(readAccounts({ merchant: "0917 000 0003", rider: "", password: "" }, saved), { ...saved, merchant: "+639170000003" });
  assertEquals(readAccounts({}, saved), saved);
});

Deno.test("bad input is explained", () => {
  assertEquals(typeof readAccounts({}, null), "string");
  assertEquals(typeof readAccounts({ merchant: "09170000002" }, saved), "string"); // same as the rider
  assertEquals(typeof readAccounts({ password: "abc" }, saved), "string");
});
