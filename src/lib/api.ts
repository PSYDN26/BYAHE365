import { getToken, clearToken, ByaheUser } from "./auth";

export const SESSION_INVALID_CODE = "SESSION_INVALID";

const SUPABASE_URL = import.meta.env.VITE_SUPABASE_URL;

async function request<T>(
  path: string,
  options: RequestInit = {}
): Promise<T> {
  const token = getToken();
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    ...(options.headers as Record<string, string>),
  };

  if (token) {
    headers["Authorization"] = `Bearer ${token}`;
  }

  const res = await fetch(`${SUPABASE_URL}/functions/v1/${path}`, {
    ...options,
    headers,
  });

  if (res.status === 401) {
    const body = await res.json().catch(() => ({})) as { error?: string; code?: string };
    clearToken();
    const isSessionInvalid = body.code === SESSION_INVALID_CODE || body.error === "Another session is active";
    window.dispatchEvent(new CustomEvent("byahe:unauthorized", { detail: { sessionInvalid: isSessionInvalid } }));
    throw new Error(body.error || "Unauthorized");
  }

  const data = await res.json();

  if (!res.ok) {
    throw new Error(data.error || `Request failed: ${res.status}`);
  }

  return data as T;
}

export async function register(params: {
  email: string;
  password: string;
  display_name: string;
  phone?: string;
}): Promise<{ token: string; user: ByaheUser }> {
  return request("auth-register", {
    method: "POST",
    body: JSON.stringify(params),
  });
}

export async function login(params: {
  email: string;
  password: string;
}): Promise<{ token: string; user: ByaheUser }> {
  return request("auth-login", {
    method: "POST",
    body: JSON.stringify(params),
  });
}

export async function getMe(): Promise<ByaheUser> {
  return request("auth-me", { method: "GET" });
}

export async function refreshToken(): Promise<{ token: string }> {
  return request("auth-refresh", { method: "POST" });
}

export async function logout(): Promise<void> {
  try {
    await request("auth-logout", { method: "POST" });
  } catch {
    // best-effort; always clear locally
  }
  clearToken();
}

export async function syncUser(): Promise<{
  byahe_id: string;
  email: string;
  display_name: string;
  roles: string[];
}> {
  return request("user-sync", { method: "POST" });
}

export interface PartnerApplication {
  id: string;
  role_name: string;
  status: "pending" | "approved" | "rejected";
  form_data: Record<string, string>;
  submitted_at: string;
  reviewed_at?: string;
  reviewer_note?: string;
}

export async function getMyApplications(): Promise<{ applications: PartnerApplication[] }> {
  return request("partner-apply", { method: "GET" });
}

export async function submitApplication(params: {
  role_name: string;
  form_data: Record<string, string>;
}): Promise<{ success: boolean; application: PartnerApplication }> {
  return request("partner-apply", {
    method: "POST",
    body: JSON.stringify(params),
  });
}

export async function uploadKycDocument(file: File): Promise<{ path: string }> {
  const token = getToken();
  const formData = new FormData();
  formData.append("file", file);

  const res = await fetch(`${SUPABASE_URL}/functions/v1/kyc-upload`, {
    method: "POST",
    headers: token ? { Authorization: `Bearer ${token}` } : {},
    body: formData,
  });

  if (res.status === 401) {
    const body = await res.json().catch(() => ({})) as { error?: string; code?: string };
    clearToken();
    const isSessionInvalid = body.code === SESSION_INVALID_CODE || body.error === "Another session is active";
    window.dispatchEvent(new CustomEvent("byahe:unauthorized", { detail: { sessionInvalid: isSessionInvalid } }));
    throw new Error(body.error || "Unauthorized");
  }

  const data = await res.json();
  if (!res.ok) throw new Error(data.error || `Upload failed: ${res.status}`);
  return data as { path: string };
}

export async function submitKyc(data: {
  full_name: string;
  birthdate: string;
  id_type: string;
  id_number: string;
  address: string;
  municipality?: string;
  region_psgc?: string;
  province_psgc?: string;
  city_psgc?: string;
  barangay_psgc?: string;
  id_image_path: string;
}): Promise<{ success: boolean; kyc_status: string }> {
  return request("kyc-submit", {
    method: "POST",
    body: JSON.stringify(data),
  });
}

// ── Admin ────────────────────────────────────────────────────────────────────

export interface AdminApplication {
  id: string;
  role_name: string;
  status: "pending" | "approved" | "rejected";
  form_data: Record<string, string>;
  submitted_at: string;
  reviewed_at?: string;
  reviewer_note?: string;
  user: { id: string; byahe_id: string; email: string; display_name: string };
}

export interface AdminUser {
  id: string;
  byahe_id: string;
  email: string;
  phone: string;
  status: string;
  created_at: string;
  display_name: string;
  kyc_status: string;
  roles: string[];
}

export async function getAdminStats(): Promise<{
  total_users: number;
  pending_applications: number;
  active_partners: number;
  applications_this_week: number;
}> {
  return request("admin-stats", { method: "GET" });
}

export async function getAdminApplications(params?: {
  status?: string;
  page?: number;
  limit?: number;
}): Promise<{ applications: AdminApplication[]; total: number }> {
  const qs = new URLSearchParams();
  if (params?.status && params.status !== "all") qs.set("status", params.status);
  if (params?.page) qs.set("page", String(params.page));
  if (params?.limit) qs.set("limit", String(params.limit));
  const suffix = qs.toString() ? `?${qs}` : "";
  return request(`admin-applications${suffix}`, { method: "GET" });
}

export async function reviewApplication(params: {
  application_id: string;
  action: "approve" | "reject";
  reviewer_note?: string;
}): Promise<{ success: boolean }> {
  return request("admin-review-application", {
    method: "POST",
    body: JSON.stringify(params),
  });
}

export async function getAdminUsers(params?: {
  search?: string;
  page?: number;
  limit?: number;
}): Promise<{ users: AdminUser[]; total: number }> {
  const qs = new URLSearchParams();
  if (params?.search) qs.set("search", params.search);
  if (params?.page) qs.set("page", String(params.page));
  if (params?.limit) qs.set("limit", String(params.limit));
  const suffix = qs.toString() ? `?${qs}` : "";
  return request(`admin-users${suffix}`, { method: "GET" });
}

export interface AdminKycDetail {
  user: { id: string; byahe_id: string; email: string; display_name: string; phone: string };
  kyc: {
    status: string;
    submitted_at: string | null;
    reviewed_at: string | null;
    reviewer_note: string | null;
    data: {
      full_name?: string;
      birthdate?: string;
      id_type?: string;
      id_number?: string;
      address?: string;
      municipality?: string;
      region_psgc?: string;
      province_psgc?: string;
      city_psgc?: string;
      barangay_psgc?: string;
      id_image_path?: string;
    } | null;
    id_image_url: string | null;
  };
}

export async function getAdminKycDetail(userId: string): Promise<AdminKycDetail> {
  return request(`admin-kyc-review?user_id=${encodeURIComponent(userId)}`, { method: "GET" });
}

export async function reviewKyc(params: {
  user_id: string;
  action: "approve" | "reject";
  reviewer_note?: string;
}): Promise<{ success: boolean; kyc_status: string }> {
  return request("admin-kyc-review", {
    method: "POST",
    body: JSON.stringify(params),
  });
}

export interface AuditEntry {
  id: string;
  actor_id: string | null;
  actor_byahe_id: string | null;
  actor_name: string | null;
  action: string;
  target_user_id: string | null;
  target_byahe_id: string | null;
  target_name: string | null;
  details: Record<string, unknown> | null;
  created_at: string;
}

// ── Organizations ─────────────────────────────────────────────────────────────

export interface Organization {
  id: string;
  name: string;
  type: "lgu" | "business" | "internal";
  region: string | null;
  created_at: string;
  updated_at: string;
  member_count: number;
}

export interface OrgMember {
  user_id: string;
  byahe_id: string | null;
  email: string | null;
  display_name: string | null;
  role_within_org: string;
  joined_at: string;
}

export async function getAdminOrgs(params?: {
  search?: string;
  type?: string;
  page?: number;
  limit?: number;
}): Promise<{ orgs: Organization[]; total: number }> {
  const qs = new URLSearchParams();
  if (params?.search) qs.set("search", params.search);
  if (params?.type) qs.set("type", params.type);
  if (params?.page) qs.set("page", String(params.page));
  if (params?.limit) qs.set("limit", String(params.limit));
  const suffix = qs.toString() ? `?${qs}` : "";
  return request(`admin-organizations${suffix}`, { method: "GET" });
}

export async function createOrg(params: {
  name: string;
  type: string;
  region?: string;
}): Promise<{ org: Organization }> {
  return request("admin-organizations", {
    method: "POST",
    body: JSON.stringify(params),
  });
}

export async function getOrgDetail(org_id: string): Promise<{ org: Organization; members: OrgMember[] }> {
  return request(`admin-organization-detail?org_id=${encodeURIComponent(org_id)}`, { method: "GET" });
}

export async function updateOrg(params: {
  org_id: string;
  name?: string;
  type?: string;
  region?: string;
}): Promise<{ org: Organization }> {
  return request("admin-organization-detail", {
    method: "PATCH",
    body: JSON.stringify(params),
  });
}

export async function deleteOrg(org_id: string): Promise<{ success: boolean }> {
  return request("admin-organization-detail", {
    method: "DELETE",
    body: JSON.stringify({ org_id }),
  });
}

export async function addOrgMember(params: {
  org_id: string;
  user_id: string;
  role_within_org?: string;
}): Promise<{ success: boolean }> {
  return request("admin-org-members", {
    method: "POST",
    body: JSON.stringify(params),
  });
}

export async function removeOrgMember(params: {
  org_id: string;
  user_id: string;
}): Promise<{ success: boolean }> {
  return request("admin-org-members", {
    method: "DELETE",
    body: JSON.stringify(params),
  });
}

// ── Permissions ───────────────────────────────────────────────────────────────

export interface Permission {
  id: string;
  name: string;
  description: string;
  created_at: string;
}

export interface RolePermissions {
  [role: string]: string[];
}

export async function getPermissions(): Promise<{ permissions: Permission[]; role_permissions: RolePermissions }> {
  return request("admin-permissions", { method: "GET" });
}

export async function grantPermission(params: { role_name: string; permission_name: string }): Promise<{ success: boolean }> {
  return request("admin-permissions", {
    method: "POST",
    body: JSON.stringify(params),
  });
}

export async function revokePermission(params: { role_name: string; permission_name: string }): Promise<{ success: boolean }> {
  return request("admin-permissions", {
    method: "DELETE",
    body: JSON.stringify(params),
  });
}

export async function getAdminAuditLog(params?: {
  action?: string;
  search?: string;
  date_from?: string;
  date_to?: string;
  page?: number;
  limit?: number;
}): Promise<{ entries: AuditEntry[]; total: number }> {
  const qs = new URLSearchParams();
  if (params?.action) qs.set("action", params.action);
  if (params?.search) qs.set("search", params.search);
  if (params?.date_from) qs.set("date_from", params.date_from);
  if (params?.date_to) qs.set("date_to", params.date_to);
  if (params?.page) qs.set("page", String(params.page));
  if (params?.limit) qs.set("limit", String(params.limit));
  const suffix = qs.toString() ? `?${qs}` : "";
  return request(`admin-audit-log${suffix}`, { method: "GET" });
}

// ── Role assignment ───────────────────────────────────────────────────────────

export async function assignRole(params: {
  user_id: string;
  role_name: string;
  application_id?: string;
}): Promise<{ success: boolean; user_id: string; role_name: string }> {
  return request("assign-role", { method: "POST", body: JSON.stringify(params) });
}

// ── Notifications ─────────────────────────────────────────────────────────────

export interface Notification {
  id: string;
  title: string;
  body: string;
  type: string;
  read_at: string | null;
  ref_id: string | null;
  ref_type: string | null;
  created_at: string;
}

export async function getNotifications(params?: {
  unread?: boolean;
  limit?: number;
  offset?: number;
}): Promise<{ notifications: Notification[]; total: number; unread_count: number }> {
  const qs = new URLSearchParams();
  if (params?.unread) qs.set("unread", "true");
  if (params?.limit) qs.set("limit", String(params.limit));
  if (params?.offset) qs.set("offset", String(params.offset));
  const suffix = qs.toString() ? `?${qs}` : "";
  return request(`notifications-list${suffix}`, { method: "GET" });
}

export async function markNotificationsRead(id?: string): Promise<{ success: boolean }> {
  return request("notifications-read", {
    method: "POST",
    body: JSON.stringify({ id: id || "all" }),
  });
}
