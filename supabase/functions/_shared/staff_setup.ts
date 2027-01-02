// Checks for the staff set-up request (pure, unit tested).

export interface SetupInput {
  email: string;
  code: string;
  password: string;
}

export const SETUP_MESSAGES: Record<string, string> = {
  bad_request: "Enter your email, set-up code and a new password.",
  weak_password: "Use at least 8 characters with letters and numbers.",
  no_invite: "No set-up code for this email, or it has expired. Ask a super admin for a new code.",
  wrong_code: "That code is not right. Check it and try again.",
  too_many_tries: "Too many wrong tries. Ask a super admin for a new code.",
  partner_roles_in_use: "This email belongs to a rider or merchant account. Use another email for staff.",
};

export function parseSetup(body: unknown): SetupInput | string {
  if (typeof body !== "object" || body === null) return "bad_request";
  const b = body as Record<string, unknown>;
  const email = typeof b.email === "string" ? b.email.trim().toLowerCase() : "";
  const code = typeof b.code === "string" ? b.code.trim() : "";
  const password = typeof b.password === "string" ? b.password : "";
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || email.length > 200) return "bad_request";
  if (code.length < 10 || code.length > 20) return "bad_request";
  if (!strongEnough(password)) return "weak_password";
  return { email, code, password };
}

/** Same rule as the app: 8+ characters with a letter and a number. */
export function strongEnough(p: string): boolean {
  return p.length >= 8 && p.length <= 72 && /[A-Za-z]/.test(p) && /\d/.test(p);
}
