// Firebase Cloud Messaging HTTP v1 sender. Uses a service account key that
// is stored ONLY in Supabase secrets (FIREBASE_SERVICE_ACCOUNT, JSON text).

type ServiceAccount = { project_id: string; client_email: string; private_key: string };

const cached = new Map<string, { token: string; until: number }>();

function b64url(data: Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): ArrayBuffer {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const raw = atob(body);
  const out = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
  return out.buffer;
}

export function serviceAccount(): ServiceAccount | null {
  const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  if (!raw) return null;
  const sa = JSON.parse(raw) as ServiceAccount;
  if (!sa.project_id || !sa.client_email || !sa.private_key) throw new Error("Bad FIREBASE_SERVICE_ACCOUNT");
  return sa;
}

/** A token of our Google service account for one kind of work. */
export async function googleToken(
  sa: ServiceAccount,
  scope = "https://www.googleapis.com/auth/firebase.messaging",
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const known = cached.get(scope);
  if (known && known.until > now + 60) return known.token;
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope,
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`)));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${b64url(sig)}`,
    }),
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) throw new Error(`oauth http ${res.status}`);
  const body = await res.json();
  cached.set(scope, { token: body.access_token, until: now + (body.expires_in ?? 3600) });
  return body.access_token;
}

export type Push = {
  token: string;
  title: string;
  body: string;
  data: Record<string, string>;
  alert: boolean;
  /** Same key = the new notification replaces the old one (one per order). */
  collapse?: string;
};

/** Seconds a call still rings; 0 = too late, do not send (B365-066). */
export function ringSeconds(data: Record<string, string>, now = Date.now()): number {
  return Math.max(0, Math.min(45, Math.ceil((Number(data.expires_at) - now) / 1000))) || 0;
}

/**
 * An incoming call. Android gets data only, so our own code
 * (packages/byahe_notify, CallPushReceiver) shows the ring screen while the app
 * is closed. iPhone and browsers show the alert themselves.
 */
export function buildCallMessage(p: Push) {
  const ttl = ringSeconds(p.data);
  const tag = `call-${p.data.call_id}`;
  return {
    token: p.token,
    data: p.data,
    android: { priority: "HIGH", ttl: `${ttl}s` },
    apns: {
      headers: {
        "apns-priority": "10",
        "apns-collapse-id": tag,
        "apns-expiration": String(Math.floor(Date.now() / 1000) + ttl),
      },
      payload: {
        aps: { alert: { title: p.title, body: p.body }, sound: "default", "interruption-level": "time-sensitive" },
      },
    },
    webpush: {
      headers: { Urgency: "high", TTL: String(ttl) },
      notification: {
        title: p.title,
        body: p.body,
        tag,
        renotify: true,
        requireInteraction: true,
        vibrate: [1000, 1000, 1000, 1000, 1000, 1000, 1000],
      },
    },
  };
}

/** The FCM v1 message for one device (exported for tests). */
export function buildMessage(p: Push) {
  // A missed call takes the place of its ringing alert.
  const key = p.data.type === "call_missed" ? `call-${p.data.call_id}` : p.collapse;
  const tag = key && key.length <= 64 ? key : undefined;
  // Stores hear a voice, "New order" (B365-072). The channel is made by
  // packages/byahe_notify.
  const newOrder = p.alert && p.data.sound === "new_order";
  return {
    token: p.token,
    notification: { title: p.title, body: p.body },
    data: p.data,
    android: {
      priority: "HIGH",
      notification: {
        channel_id: newOrder ? "byahe_new_order" : p.alert ? "byahe_alert" : "byahe_default",
        sound: newOrder ? "new_order" : p.alert ? "alert" : "default",
        ...(tag ? { tag } : {}),
      },
    },
    apns: {
      headers: { "apns-priority": "10", ...(tag ? { "apns-collapse-id": tag } : {}) },
      payload: { aps: { sound: p.alert ? "alert.caf" : "default", "interruption-level": p.alert ? "time-sensitive" : "active" } },
    },
    webpush: {
      headers: { Urgency: "high" },
      ...(tag ? { notification: { tag, renotify: true } } : {}),
    },
  };
}

/** "ok" | "dead" (token no longer valid, delete it) | "retry". */
export async function sendPush(sa: ServiceAccount, p: Push): Promise<"ok" | "dead" | "retry"> {
  const message = p.data.type === "call" ? buildCallMessage(p) : buildMessage(p);
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
    method: "POST",
    headers: { Authorization: `Bearer ${await googleToken(sa)}`, "Content-Type": "application/json" },
    body: JSON.stringify({ message }),
    signal: AbortSignal.timeout(8000),
  });
  if (res.ok) return "ok";
  const text = await res.text();
  if (res.status === 404 || text.includes("UNREGISTERED") || (res.status === 400 && text.includes("registration token"))) {
    return "dead";
  }
  return "retry";
}
