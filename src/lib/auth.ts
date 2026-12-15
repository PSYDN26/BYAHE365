const TOKEN_KEY = "byahe_token";

export interface ByaheUser {
  id: string;
  byahe_id: string;
  email: string;
  display_name: string;
  avatar_url: string | null;
  phone?: string;
  kyc_status?: string;
  roles: string[];
  organizations?: Array<{
    org_id: string;
    role_within_org: string;
    organizations: { name: string; type: string };
  }>;
}

interface JwtPayload {
  sub: string;
  sid: string;
  byahe_id: string;
  email: string;
  name: string;
  roles: string[];
  iss: string;
  iat: number;
  exp: number;
}

export function getToken(): string | null {
  return localStorage.getItem(TOKEN_KEY);
}

export function setToken(token: string): void {
  localStorage.setItem(TOKEN_KEY, token);
}

export function clearToken(): void {
  localStorage.removeItem(TOKEN_KEY);
}

export function decodeToken(): JwtPayload | null {
  const token = getToken();
  if (!token) return null;

  try {
    const parts = token.split(".");
    if (parts.length !== 3) return null;
    const padded = parts[1] + "=".repeat((4 - (parts[1].length % 4)) % 4);
    const payload = JSON.parse(
      atob(padded.replace(/-/g, "+").replace(/_/g, "/"))
    );
    if (payload.exp && payload.exp < Math.floor(Date.now() / 1000)) {
      return null;
    }
    return payload;
  } catch {
    return null;
  }
}

export function isAuthenticated(): boolean {
  return decodeToken() !== null;
}

export function getSessionId(): string | null {
  return decodeToken()?.sid ?? null;
}

export function getUserInitials(name: string): string {
  return name
    .split(" ")
    .map((w) => w[0])
    .join("")
    .toUpperCase()
    .slice(0, 2);
}
