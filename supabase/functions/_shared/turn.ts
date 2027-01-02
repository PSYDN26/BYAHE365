// Cloudflare TURN relay helpers (B365-033). Pure parts are tested in
// turn_test.ts. Secrets: TURN_KEY_ID, TURN_KEY_SECRET (relay credentials),
// CLOUDFLARE_ACCOUNT_ID + CLOUDFLARE_ANALYTICS_TOKEN (usage, read only).

export type IceServer = { urls: string | string[]; username?: string; credential?: string };

/** Free STUN only: most calls on Wi-Fi connect with this, some on mobile data do not. */
export const STUN_ONLY: IceServer[] = [{ urls: "stun:stun.cloudflare.com:3478" }];

/** The free monthly allowance (shared by TURN and SFU), in bytes. */
export const FREE_BYTES = 1000 * 1000 ** 3;

/** First day of this month and of next month in Manila, as YYYY-MM-DD. */
export function manilaMonth(now: Date): { from: string; to: string; label: string } {
  const m = new Date(now.getTime() + 8 * 3600_000);
  const y = m.getUTCFullYear();
  const mo = m.getUTCMonth();
  const pad = (n: number) => String(n).padStart(2, "0");
  const next = mo === 11 ? [y + 1, 0] : [y, mo + 1];
  return {
    from: `${y}-${pad(mo + 1)}-01`,
    to: `${next[0]}-${pad(next[1] + 1)}-01`,
    label: `${y}-${pad(mo + 1)}`,
  };
}

export function usageQuery(accountId: string, from: string, to: string): string {
  return JSON.stringify({
    query: `query($a: String!, $f: Date!, $t: Date!) { viewer { accounts(filter: {accountTag: $a}) {
      callsTurnUsageAdaptiveGroups(limit: 10000, filter: {date_geq: $f, date_lt: $t}) {
        sum { egressBytes ingressBytes } } } } }`,
    variables: { a: accountId, f: from, t: to },
  });
}

/** Sums egress and ingress over every row the GraphQL answer has. */
export function sumUsage(body: unknown): number {
  // deno-lint-ignore no-explicit-any
  const b = body as any;
  if (b?.errors?.length) throw new Error("analytics_error");
  const rows = b?.data?.viewer?.accounts?.[0]?.callsTurnUsageAdaptiveGroups ?? [];
  let total = 0;
  for (const r of rows) total += Number(r?.sum?.egressBytes ?? 0) + Number(r?.sum?.ingressBytes ?? 0);
  return total;
}

/** Keeps only well-formed ICE servers from Cloudflare's answer. */
export function cleanIce(body: unknown): IceServer[] {
  // deno-lint-ignore no-explicit-any
  const list = (body as any)?.iceServers;
  if (!Array.isArray(list)) return [];
  return list.filter((s) => typeof s?.urls === "string" || Array.isArray(s?.urls)).map((s) => ({
    urls: s.urls,
    ...(typeof s.username === "string" ? { username: s.username } : {}),
    ...(typeof s.credential === "string" ? { credential: s.credential } : {}),
  }));
}
