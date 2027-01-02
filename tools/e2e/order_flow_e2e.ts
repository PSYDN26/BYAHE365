// End-to-end order flow against a LOCAL Supabase stack (never staging).
//
// Runs the real Edge Functions (quote-create, order-place, order-move,
// rider-grab) with Deno against the real local database, real Auth and
// PostgREST, and a fake road-routing server (no OSRM, no outside calls,
// no SMS). It exists because two Dec 22-23 bugs passed every mocked test:
// every order failing with "fee changed" (order-place sent a JSON string),
// and the Partners page showing "Not sent yet" (staff could not read rows).
//
// Run (local or CI), after `supabase start`:
//   eval "$(supabase status -o env)"
//   deno run -A --node-modules-dir=none tools/e2e/order_flow_e2e.ts
// Env: API_URL, DB_URL, ANON_KEY, SERVICE_ROLE_KEY (from `supabase status -o env`).
import postgres from "npm:postgres@3.4.5";

const API = need("API_URL");
const DB_URL = need("DB_URL");
const ANON = need("ANON_KEY");
const SERVICE = need("SERVICE_ROLE_KEY");
if (!/^https?:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(API) || !/@(127\.0\.0\.1|localhost):/.test(DB_URL)) {
  throw new Error("Refusing to run: API_URL and DB_URL must be a local stack.");
}

const ROUTING_PORT = 8765;
const FUNCTIONS = { "quote-create": 8101, "order-place": 8102, "order-move": 8103, "rider-grab": 8104, "account-delete": 8105,
  "order-items-unavailable": 8106, "data-retention": 8107 } as const;
type Fn = keyof typeof FUNCTIONS;
const fnDir = new URL("../../supabase/functions/", import.meta.url);
const run = Date.now().toString(36);
let failures = 0;

function need(name: string): string {
  const v = Deno.env.get(name);
  if (!v) throw new Error(`Missing env ${name} (run: eval "$(supabase status -o env)")`);
  return v;
}

function check(ok: boolean, what: string, detail?: unknown) {
  if (ok) console.log(`ok - ${what}`);
  else {
    failures++;
    console.log(`not ok - ${what}${detail === undefined ? "" : `\n  got: ${JSON.stringify(detail)}`}`);
  }
}

// ---------------------------------------------------------- fake routing
// A straight 11-point line; distance = 1.3 x straight line. Only for tests.
function encodeSigned(v: number): string {
  let n = v < 0 ? ~(v << 1) : v << 1;
  let out = "";
  while (n >= 0x20) {
    out += String.fromCharCode((0x20 | (n & 0x1f)) + 63);
    n >>= 5;
  }
  return out + String.fromCharCode(n + 63);
}
function polyline6(points: [number, number][]): string {
  let s = "", pLat = 0, pLng = 0;
  for (const [lat, lng] of points) {
    const a = Math.round(lat * 1e6), b = Math.round(lng * 1e6);
    s += encodeSigned(a - pLat) + encodeSigned(b - pLng);
    pLat = a;
    pLng = b;
  }
  return s;
}
const routing = Deno.serve({ hostname: "127.0.0.1", port: ROUTING_PORT, onListen() {} }, (req) => {
  const m = new URL(req.url).pathname.match(/\/route\/v1\/driving\/([-\d.]+),([-\d.]+);([-\d.]+),([-\d.]+)/);
  if (!m) return new Response("not found", { status: 404 });
  const [lng1, lat1, lng2, lat2] = m.slice(1).map(Number);
  const pts: [number, number][] = Array.from({ length: 11 }, (_, i) => [lat1 + (lat2 - lat1) * i / 10, lng1 + (lng2 - lng1) * i / 10]);
  const d = Math.hypot((lat2 - lat1) * 111_000, (lng2 - lng1) * 108_000) * 1.3;
  return Response.json({ code: "Ok", routes: [{ distance: d, duration: d / 6, geometry: polyline6(pts) }] });
});

// ---------------------------------------------------------- functions
const procs: Deno.ChildProcess[] = [];
for (const [name, port] of Object.entries(FUNCTIONS)) {
  procs.push(
    new Deno.Command(Deno.execPath(), {
      args: ["run", "-A", `${name}/index.ts`],
      cwd: fnDir.pathname,
      env: {
        DENO_SERVE_ADDRESS: `tcp:127.0.0.1:${port}`,
        SUPABASE_URL: API,
        SUPABASE_SERVICE_ROLE_KEY: SERVICE,
        SUPABASE_ANON_KEY: ANON,
        CRON_SECRET: "e2e-cron",
        SUPABASE_DB_URL: DB_URL,
        ROUTING_URL: `http://127.0.0.1:${ROUTING_PORT}`,
        ROUTING_TOKEN: "e2e",
      },
      stdout: "null",
      stderr: "inherit",
    }).spawn(),
  );
}

async function waitUp(port: number) {
  for (let i = 0; i < 120; i++) {
    try {
      const r = await fetch(`http://127.0.0.1:${port}/`, { method: "OPTIONS" });
      await r.body?.cancel();
      return;
    } catch {
      await new Promise((r) => setTimeout(r, 500));
    }
  }
  throw new Error(`function on port ${port} did not start`);
}

/** PostgREST RPC in the food schema, as the signed-in user. */
async function foodRpc(token: string, fn: string, body: unknown) {
  const r = await fetch(`${API}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { apikey: ANON, Authorization: `Bearer ${token}`, "Content-Profile": "food", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  return { status: r.status, body: await r.json().catch(() => null) };
}

async function rpcCore(token: string, fn: string, body: unknown) {
  const r = await fetch(`${API}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { apikey: ANON, Authorization: `Bearer ${token}`, "Content-Profile": "core", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  return { status: r.status, body: await r.json().catch(() => null) };
}

async function call(fn: Fn, token: string, body: unknown, key = crypto.randomUUID()) {
  const r = await fetch(`http://127.0.0.1:${FUNCTIONS[fn]}/`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json", "Idempotency-Key": key },
    body: JSON.stringify(body),
  });
  return { status: r.status, body: await r.json() as Record<string, unknown> };
}

// ---------------------------------------------------------- people
let people = 0;
async function makeUser(tag: string, meta: Record<string, string> = {}) {
  const email = `e2e-${tag}-${run}@example.test`;
  // Public sign-up is phone only, so test people get a (fake) number too.
  const phone = `6399${String(Date.now() % 1000000).padStart(6, "0")}${String(++people).padStart(2, "0")}`;
  const password = `E2e-${crypto.randomUUID()}`;
  const r = await fetch(`${API}/auth/v1/admin/users`, {
    method: "POST",
    headers: { apikey: SERVICE, Authorization: `Bearer ${SERVICE}`, "Content-Type": "application/json" },
    body: JSON.stringify({ email, password, email_confirm: true, phone, phone_confirm: true, user_metadata: meta }),
  });
  const u = await r.json();
  if (!u.id) throw new Error(`could not create ${tag}: ${JSON.stringify(u)}`);
  return { id: u.id as string, email, password };
}
async function tokenFor(u: { email: string; password: string }) {
  const r = await fetch(`${API}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: ANON, "Content-Type": "application/json" },
    body: JSON.stringify({ email: u.email, password: u.password }),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error(`no token: ${JSON.stringify(j)}`);
  return j.access_token as string;
}

const sql = postgres(DB_URL, { max: 1, prepare: false, onnotice: () => {} });
try {
  await Promise.all(Object.values(FUNCTIONS).map(waitUp));

  const customer = await makeUser("customer");
  const merchant = await makeUser("merchant", { signup_as: "merchant" });
  const rider = await makeUser("rider", { signup_as: "delivery_rider" });
  const applicant = await makeUser("applicant", { signup_as: "merchant" });
  const csr = await makeUser("csr");

  // Same set-up as the pgTAP tests, done as the database owner.
  const STORE = { lat: 13.4115, lng: 121.1803 }, HOME = { lat: 13.4235, lng: 121.1966 };
  const [{ store_id, item_id, address_id }] = await sql.begin(async (tx) => {
    await tx`update core.account_roles set status = 'active' where user_id in (${merchant.id}, ${rider.id})`;
    await tx`delete from core.account_roles where user_id = ${csr.id}`;
    await tx`update core.profiles set role = 'csr' where id = ${csr.id}`;
    const [s] = await tx`insert into food.stores (owner_id, status, name, barangay_code, street, location)
      values (${merchant.id}, 'live', ${"E2E Kusina " + run}, '1705205051', 'Rizal St.',
        ${`SRID=4326;POINT(${STORE.lng} ${STORE.lat})`}) returning id`;
    await tx`insert into food.store_hours (store_id, weekday, opens, closes)
      select ${s.id}, d, '00:00', '23:59:59' from generate_series(0, 6) d`;
    const [i] = await tx`insert into food.menu_items (store_id, name, price_centavos)
      values (${s.id}, 'Chicken inasal', 12900) returning id`;
    const [a] = await tx`insert into core.addresses (user_id, barangay_code, street, location)
      values (${customer.id}, '1705205049', 'Mabini St. 5', ${`SRID=4326;POINT(${HOME.lng} ${HOME.lat})`}) returning id`;
    // Approved ID + selfie for the customer (cash on delivery needs it).
    await tx`insert into core.kyc_documents (user_id, doc_type, storage_path, status, reviewer_id, reviewed_at, notice_version)
      select ${customer.id}, t, ${customer.id} || '/' || t || '-e2e.webp', 'approved', ${csr.id}, now(), 'kyc-v1'
      from unnest(array['government_id', 'selfie']::core.kyc_doc_type[]) t`;
    // The applicant sent one document, waiting for review.
    await tx`insert into core.kyc_documents (user_id, doc_type, storage_path, notice_version)
      values (${applicant.id}, 'government_id', ${applicant.id} || '/government_id-e2e.webp', 'kyc-v1')`;
    // The rider is online at the store.
    await tx`insert into food.rider_presence (rider_id, position)
      values (${rider.id}, ${`SRID=4326;POINT(${STORE.lng} ${STORE.lat})`})
      on conflict (rider_id) do update set position = excluded.position, online = true, seen_at = now()`;
    return [{ store_id: s.id as string, item_id: i.id as string, address_id: a.id as string }];
  });

  const [tc, tm, tr, ts] = await Promise.all([customer, merchant, rider, csr].map(tokenFor));

  // 1) Customer: quote, then place the order through the real functions.
  const q = await call("quote-create", tc, { service: "food", size: "small", pickup: STORE, dropoff: HOME });
  check(q.status === 200 && typeof q.body.quote_id === "string", "quote-create gives a quote", q);
  const placeBody = {
    store_id, quote_id: q.body.quote_id, address_id,
    items: [{ menu_item_id: item_id, qty: 2 }], if_missing: "remove", note: "e2e",
  };
  const key = crypto.randomUUID();
  const placed = await call("order-place", tc, placeBody, key);
  check(placed.status === 201 && placed.body.status === "placed", "order-place places the order (not 'fee changed')", placed);
  const orderId = placed.body.order_id as string;
  const again = await call("order-place", tc, placeBody, key);
  check(again.body.order_id === orderId, "same key again returns the same order", again);
  const reused = await call("order-place", tc, placeBody);
  check(reused.status === 409 && reused.body.reason === "quote_used", "a used quote is refused (quote_used)", reused);
  const [o] = await sql`select items_total_centavos, delivery_fee_centavos, rider_pay_centavos, booking_fee_centavos, convenience_fee_centavos, cash_due_centavos from food.orders where id = ${orderId}`;
  check(o?.items_total_centavos === 25800, "items priced from the menu", o);
  check(q.body.booking_fee_centavos === 500 && q.body.convenience_fee_centavos === 500, "the quote shows the two fixed fees", q);
  check(o?.cash_due_centavos === o?.items_total_centavos + q.body.fee_centavos + 1000, "cash due = items + delivery fee + fixed fees", o);
  check(o?.rider_pay_centavos === o?.delivery_fee_centavos && o?.delivery_fee_centavos === q.body.fee_centavos, "the rider gets the whole delivery fee", o);

  // 2) Merchant, rider: the whole way to delivered.
  const move = (t: string, from: string, to: string) => call("order-move", t, { order_id: orderId, from, to, ...(to === "accepted" ? { prep_minutes: 10 } : {}) });
  const noTime = await call("order-move", tm, { order_id: orderId, from: "placed", to: "accepted" });
  check(noTime.status === 422 && noTime.body.code === "prep_time_needed", "a restaurant cannot accept without a preparation time", noTime);
  check((await move(tm, "placed", "accepted")).status === 200, "merchant accepts");
  const grab = await call("rider-grab", tr, { order_id: orderId });
  check(grab.status === 200, "rider grabs the job", grab);
  check((await move(tm, "accepted", "preparing")).status === 200, "merchant: preparing");
  check((await move(tm, "preparing", "ready")).status === 200, "merchant: ready");
  const route = await foodRpc(tr, "order_route", { p_order: orderId });
  check(route.status === 200 && route.body?.[0]?.polyline6 === q.body.polyline6 && route.body[0].distance_m === q.body.distance_m,
    "the rider's map route is the route the fee was priced on", route);
  check((await move(tr, "ready", "picked_up")).status === 200, "rider: picked up, no route to confirm");
  check((await move(tr, "picked_up", "delivered")).status === 200, "rider: delivered");

  // 3) Merchant History reads it through PostgREST and row security.
  const hist = await fetch(
    `${API}/rest/v1/orders?select=id,status,items_total_centavos&store_id=eq.${store_id}&status=in.(delivered,cancelled,declined)`,
    { headers: { apikey: ANON, Authorization: `Bearer ${tm}`, "Accept-Profile": "food" } },
  ).then((r) => r.json());
  check(Array.isArray(hist) && hist.length === 1 && hist[0].status === "delivered", "merchant History sees the delivered order", hist);
  const other = await fetch(`${API}/rest/v1/orders?select=id&store_id=eq.${store_id}`, {
    headers: { apikey: ANON, Authorization: `Bearer ${ts}`, "Accept-Profile": "food" },
  }).then((r) => r.json());
  check(Array.isArray(other), "staff can list store orders (support)", other);

  // 4) Partners page: CSR sees the applicant's document status, not the rows.
  const app = await fetch(`${API}/rest/v1/rpc/admin_application`, {
    method: "POST",
    headers: { apikey: ANON, Authorization: `Bearer ${ts}`, "Content-Profile": "core", "Content-Type": "application/json" },
    body: JSON.stringify({ p_user: applicant.id, p_role: "merchant" }),
  }).then((r) => r.json());
  const doc = (app.documents ?? []).find((d: { type: string }) => d.type === "government_id");
  check(doc?.status === "submitted", "Partners: CSR sees 'submitted' for a sent document", app);
  check(!JSON.stringify(app).includes(".webp"), "Partners: no file paths for staff without MFA", app);

  // 4b) More order paths (Dec 24): Express parcel, large-order deposit,
  //     missing items, decline and cancellations. Each ends finished so the
  //     account deletion below still works.
  const place = async (body: Record<string, unknown>) => {
    const qq = await call("quote-create", tc, {
      service: body.service ?? "food", size: "small", pickup: STORE, dropoff: HOME,
    });
    if (qq.status !== 200) return qq;
    const { service: _s, ...rest } = body;
    return await call("order-place", tc, { ...rest, quote_id: qq.body.quote_id });
  };
  const moveId = (t: string, id: string, from: string, to: string) =>
    call("order-move", t, { order_id: id, from, to, ...(to === "accepted" ? { prep_minutes: 10 } : {}) });
  const [extra] = await sql`insert into food.menu_items (store_id, name, price_centavos)
    values (${store_id}, 'Halo-halo', 9000) returning id`;

  // Express: no store, the rider takes it from placed, cash = delivery fee.
  const ex = await place({
    service: "express", pickup_text: "Rizal St. office", dropoff_text: "Mabini St. 5 gate",
    recipient_name: "E2E Recipient", recipient_phone: "+639990000001", payer: "recipient",
    sender_name: "E2E Sender", sender_phone: "+639990000002", parcel_description: "Documents",
  });
  check(ex.status === 201 && ex.body.status === "placed", "Express parcel is placed", ex);
  const exId = ex.body.order_id as string;
  const [exo] = await sql`select store_id, cash_due_centavos, delivery_fee_centavos, payer::text, sender_name, sender_phone from food.orders where id = ${exId}`;
  check(exo?.store_id === null && exo?.cash_due_centavos === exo?.delivery_fee_centavos + 1000 && exo?.payer === "recipient",
    "Express: no store, cash due = delivery fee, recipient pays", exo);
  check(exo?.sender_name === "E2E Sender" && exo?.sender_phone === "+639990000002", "Express: the pick-up person is on the order", exo);
  check((await moveId(tm, exId, "placed", "accepted")).status >= 400, "Express: a merchant cannot move a parcel");
  const exGrab = await call("rider-grab", tr, { order_id: exId });
  check(exGrab.status === 200, "Express: rider takes the parcel", exGrab);
  check((await moveId(tr, exId, "accepted", "picked_up")).status === 200, "Express: rider picked up");
  check((await moveId(tr, exId, "picked_up", "delivered")).status === 200, "Express: rider delivered");

  // Pick-up at the store (B365-073): no quote, no address, no rider.
  const pu = await call("order-place", tc, { store_id, fulfilment: "pickup", items: [{ menu_item_id: item_id, qty: 1 }], if_missing: "remove" });
  check(pu.status === 201 && pu.body.cash_due_centavos === 12900 + 1000, "pick-up: items + 10 pesos, no quote or address", pu);
  const puId = pu.body.order_id as string;
  for (const [from, to] of [["placed", "accepted"], ["accepted", "preparing"], ["preparing", "ready"]]) await moveId(tm, puId, from, to);
  const puGrab = await call("rider-grab", tr, { order_id: puId });
  check(puGrab.status === 409, "pick-up: a rider cannot take it", puGrab);
  check((await moveId(tm, puId, "ready", "delivered")).status === 200, "pick-up: the store hands it over");
  const puBad = await call("order-place", tc, { fulfilment: "pickup", items: [{ menu_item_id: item_id, qty: 1 }] });
  check(puBad.status === 400, "pick-up needs a store", puBad);

  // Deposit: items total >= 300 pesos -> 50% deposit first.
  await sql`update food.stores set deposit_threshold_centavos = 30000, deposit_kind = 'percent', deposit_value = 50
    where id = ${store_id}`;
  const dep = await place({ store_id, address_id, items: [{ menu_item_id: item_id, qty: 3 }], if_missing: "remove" });
  check(dep.status === 201 && dep.body.status === "awaiting_deposit", "large order waits for a deposit", dep);
  const depId = dep.body.order_id as string;
  check(dep.body.deposit_centavos === 19350, "deposit is 50% of items (387 pesos -> 193.50)", dep.body);
  const [depo] = await sql`select cash_due_centavos, delivery_fee_centavos from food.orders where id = ${depId}`;
  check(depo?.cash_due_centavos === 38700 + depo?.delivery_fee_centavos + 1000 - 19350, "cash due = items + fees - deposit", depo);
  check((await moveId(tr, depId, "awaiting_deposit", "placed")).status >= 400, "rider cannot confirm a deposit");
  check((await moveId(tm, depId, "awaiting_deposit", "placed")).status === 200, "merchant confirms the deposit");
  check((await moveId(tc, depId, "placed", "cancelled")).status === 200, "customer cancels before the store accepts");
  await sql`update food.stores set deposit_threshold_centavos = null, deposit_kind = null, deposit_value = null
    where id = ${store_id}`;

  // Missing items: merchant marks one item out before accepting; totals follow.
  const mi = await place({
    store_id, address_id, if_missing: "remove",
    items: [{ menu_item_id: item_id, qty: 1 }, { menu_item_id: extra.id, qty: 1 }],
  });
  check(mi.status === 201, "order with two items is placed", mi);
  const miId = mi.body.order_id as string;
  const [line] = await sql`select id from food.order_items where order_id = ${miId} and menu_item_id = ${extra.id}`;
  const outA = await call("order-items-unavailable", tm, { order_id: miId, order_item_ids: [line.id] });
  check(outA.status === 200, "merchant marks Halo-halo as not available", outA);
  const [mio] = await sql`select items_total_centavos, cash_due_centavos, delivery_fee_centavos from food.orders where id = ${miId}`;
  check(mio?.items_total_centavos === 12900 && mio?.cash_due_centavos === 12900 + mio?.delivery_fee_centavos + 1000,
    "items total and cash due drop the missing item", mio);
  // One-time item change (B365-069): the customer replaces it, the store checks.
  check((await moveId(tm, miId, "placed", "accepted")).body.code === "waiting_customer", "store waits while the customer chooses");
  const [flan] = await sql`insert into food.menu_items (store_id, name, price_centavos)
    values (${store_id}, 'Leche flan', 10000) returning id`;
  const swap = [{ menu_item_id: flan.id, qty: 1 }];
  const prev = await foodRpc(tc, "preview_item_change", { p_order: miId, p_items: swap });
  check(prev.status === 200 && prev.body?.body?.items_total_centavos === 22900, "customer sees the new total first", prev);
  const sent = await foodRpc(tc, "customer_change_items", { p_order: miId, p_key: crypto.randomUUID(), p_items: swap, p_expected: 22900 });
  check(sent.body?.http_status === 200 && sent.body.body.change_turn === "store", "customer sends the replacement", sent);
  const conf = await foodRpc(tm, "store_confirm_items", { p_order: miId, p_key: crypto.randomUUID(), p_missing: [], p_prep_minutes: 15 });
  check(conf.body?.http_status === 200 && conf.body.body.status === "accepted", "store confirms and the order is accepted", conf);
  check((await moveId(tc, miId, "accepted", "cancelled")).status >= 400, "customer cannot cancel after the store accepts");
  check((await moveId(tm, miId, "accepted", "cancelled")).status === 200, "merchant can cancel an accepted order");

  // Decline: the store says no to a new order.
  const dc = await place({ store_id, address_id, items: [{ menu_item_id: item_id, qty: 1 }], if_missing: "remove" });
  const dcId = dc.body.order_id as string;
  const [dcLine] = await sql`select id from food.order_items where order_id = ${dcId}`;
  await call("order-items-unavailable", tm, { order_id: dcId, order_item_ids: [dcLine.id] });
  // The customer did not answer in time (the cron job ends the wait).
  await sql`update food.orders set change_turn = 'done', change_until = null where id = ${dcId}`;
  const dcAccept = await moveId(tm, dcId, "placed", "accepted");
  check(dcAccept.status === 409 && dcAccept.body.code === "all_items_missing", "cannot accept with every item missing", dcAccept);
  check((await moveId(tc, dcId, "placed", "declined")).status >= 400, "customer cannot decline (merchant only)");
  check((await moveId(tm, dcId, "placed", "declined")).status === 200, "merchant declines instead");
  // Support ticket (B365-027): customer asks about the cancelled deposit
  // order; the CSR answers and closes it, through PostgREST and row security.
  const rpc = (t: string, fn: string, body: unknown) =>
    fetch(`${API}/rest/v1/rpc/${fn}`, {
      method: "POST",
      headers: { apikey: ANON, Authorization: `Bearer ${t}`, "Content-Profile": "food", "Content-Type": "application/json" },
      body: JSON.stringify(body),
    }).then(async (r) => ({ status: r.status, body: await r.json().catch(() => null) }));
  const tk = await rpc(tc, "open_support_ticket", { p_order_id: depId, p_topic: "deposit_refund", p_message: "Store cancelled, refund my deposit" });
  check(tk.status === 200 && typeof tk.body === "string", "customer files a support ticket from the order", tk);
  check((await rpc(tm, "close_support_ticket", { p_ticket: tk.body, p_note: null })).status >= 400, "a merchant cannot close support tickets");
  check((await rpc(ts, "reply_support_ticket", { p_ticket: tk.body, p_body: "Checking with the store." })).status < 300, "CSR answers the ticket");
  check((await rpc(ts, "close_support_ticket", { p_ticket: tk.body, p_note: "Deposit returned." })).status < 300, "CSR closes the ticket");
  const [tkRow] = await sql`select status from food.support_tickets where id = ${tk.body}`;
  check(tkRow?.status === "closed", "ticket is closed", tkRow);

  const [{ open }] = await sql`select count(*)::int as open from food.orders where customer_id = ${customer.id}
    and status not in ('delivered', 'cancelled', 'declined')`;
  check(open === 0, "no open orders left for the customer", open);

  // 5) Account deletion (B365-063): password, 30-day lock, keep, then the
  //    daily job erases it with its files and its sign-in. The order stays.
  const signIn = () =>
    fetch(`${API}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: ANON, "Content-Type": "application/json" },
      body: JSON.stringify({ email: customer.email, password: customer.password }),
    }).then(async (r) => ({ status: r.status, token: (await r.json()).access_token as string }));
  check((await call("account-delete", tc, {})).status === 400, "an old app without a password is told to update");
  check((await call("account-delete", tc, { scope: "account", password: "Wrong-pass-1" })).status === 403, "a wrong password does not delete");
  const del = await call("account-delete", tc, { scope: "account", password: customer.password });
  check(del.status === 200 && del.body.closing === true, "customer with a past order can delete the account", del);
  const signedBack = await signIn();
  check(signedBack.status === 200, "can sign in again within 30 days", signedBack.status);
  const keep = await rpcCore(signedBack.token, "keep_account", { p_scope: "account" });
  check(keep.status < 300, "and keep the account", keep);
  const [kept] = await sql`select status::text from core.profiles where id = ${customer.id}`;
  check(kept?.status === "active", "the kept account is active", kept);

  const file = `${customer.id}/selfie-e2e.webp`;
  const up = await fetch(`${API}/storage/v1/object/kyc/${file}`, {
    method: "POST",
    headers: { apikey: SERVICE, Authorization: `Bearer ${SERVICE}`, "Content-Type": "image/webp" },
    body: new Uint8Array([1, 2, 3]),
  });
  await up.body?.cancel();
  check(up.status === 200, "an ID photo is stored", up.status);
  await call("account-delete", (await signIn()).token, { scope: "account", password: customer.password });
  await sql`update core.account_deletions set erase_after = now() where user_id = ${customer.id}`;
  const retention = (secret: string) =>
    fetch(`http://127.0.0.1:${FUNCTIONS["data-retention"]}/`, { method: "POST", headers: { "x-cron-secret": secret } })
      .then(async (r) => ({ status: r.status, body: await r.json() }));
  check((await retention("wrong")).status === 401, "the clean-up needs the cron secret");
  const ret = await retention("e2e-cron");
  check(ret.status === 200 && ret.body.sign_ins === 1 && ret.body.files >= 1, "the daily clean-up runs", ret);
  const [p] = await sql`select status::text, phone, display_name from core.profiles where id = ${customer.id}`;
  check(p?.status === "deleted" && p?.phone === null && p?.display_name === null, "name and number are erased", p);
  const [{ left }] = await sql`select count(*)::int as left from storage.objects where name = ${file}`;
  check(left === 0, "the ID photo file is gone", left);
  const [au] = await sql`select email, phone, raw_user_meta_data from auth.users where id = ${customer.id}`;
  check(!!au && au.email !== customer.email && !JSON.stringify(au).includes(run), "the sign-in holds no personal data", au);
  const [{ n }] = await sql`select count(*)::int as n from food.orders where id = ${orderId}`;
  check(n === 1, "the order record is kept", n);
  check((await signIn()).status >= 400, "an erased account cannot sign in again");
  // One login per app (B365-095): PostgREST runs core.check_login first, so
  // the replaced phone is refused at once although its token is still good.
  const twoPhones = await makeUser("two-phones");
  const phoneA = await tokenFor(twoPhones);
  await rpcCore(phoneA, "claim_app_login", { p_app: "customer" });
  const phoneB = await tokenFor(twoPhones);
  const moved = await rpcCore(phoneB, "claim_app_login", { p_app: "customer" });
  check(moved.body === "moved", "the second phone takes the login", moved);
  const oldPhone = await rpcCore(phoneA, "unread_notifications", { p_app: "customer" });
  check(oldPhone.status === 401 && oldPhone.body?.message === "login_ended", "the first phone is refused at once", oldPhone);
  const newPhone = await rpcCore(phoneB, "unread_notifications", { p_app: "customer" });
  check(newPhone.status === 200, "the second phone works", newPhone);
  const oldFn = await call("quote-create", phoneA, {});
  check(oldFn.status === 401, "Edge Functions refuse the first phone too", oldFn);
  const oldLogin = JSON.parse(atob(phoneA.split(".")[1].replace(/-/g, "+").replace(/_/g, "/"))).session_id;
  const why = await rpcCore(ANON, "login_ended_at", { p_login: oldLogin });
  check(why.status === 200 && typeof why.body === "string", "the first phone can ask why it was logged out", why);

} finally {
  await sql.end();
  for (const p of procs) {
    try {
      p.kill("SIGTERM");
    } catch { /* already stopped */ }
  }
  await Promise.allSettled(procs.map((p) => p.status));
  await routing.shutdown();
}

console.log(failures === 0 ? "\nAll end-to-end checks passed." : `\n${failures} end-to-end check(s) FAILED.`);
Deno.exit(failures === 0 ? 0 : 1);
