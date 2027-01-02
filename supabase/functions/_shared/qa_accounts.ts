// Input rules of the QA accounts (B365-091). The numbers and the password are
// typed in the app and saved on staging only, never in this repository.
import { toE164 } from "./otp_guard.ts";

export type QaAccounts = { merchant: string; rider: string; password: string };

/** What was typed, with what was saved for the fields left empty. */
export function readAccounts(body: Record<string, unknown>, saved: Partial<QaAccounts> | null): QaAccounts | string {
  const pick = (k: keyof QaAccounts) => (typeof body[k] === "string" && body[k] !== "" ? body[k] as string : saved?.[k] ?? "");
  const merchant = toE164(pick("merchant")), rider = toE164(pick("rider")), password = pick("password");
  if (!merchant) return "Enter the merchant's mobile number, like 09XX XXX XXXX.";
  if (!rider) return "Enter the rider's mobile number, like 09XX XXX XXXX.";
  if (merchant === rider) return "Use two different numbers.";
  if (password.length < 6 || password.length > 72) return "The password needs 6 characters or more.";
  return { merchant, rider, password };
}
