# Routing server (OSRM, cheapest road distance)

Decision D35: OSRM runs on **Cloudflare Containers** behind a Worker at
`routing.byahe365.com`. Only our Edge Functions call it (shared header
`x-routing-token`). Fees use the `moto-cheapest` profile: shortest road km (D22).

| File | What |
|---|---|
| `Dockerfile` | Downloads the Philippines OSM extract (Geofabrik), cuts Mindoro, builds OSRM (MLD). |
| `moto-cheapest.lua` | OSRM car rules with `weight_name = distance`. |
| `worker/` | Worker + Container class, token check, keep-warm cron 6 AM–11 PM Manila. |

## Deploy (needs Docker and a Cloudflare account on Workers Paid, $5/month)
```
cd infra/routing/worker
npm ci
npx wrangler secret put ROUTING_TOKEN     # same value as the Supabase secret
npx wrangler deploy                       # builds the image and the Worker
```
Or run the **Routing deploy** GitHub Action (needs repo secrets
`CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`).

## Check
```
curl -H "x-routing-token: $TOKEN" \
  "https://routing.byahe365.com/route/v1/driving/121.1803,13.4115;121.1966,13.4235?overview=false"
```
Expect `"code":"Ok"` and a distance in metres.

## Monthly map update
Re-run the deploy. The Dockerfile always downloads the newest extract.
Map data © OpenStreetMap contributors (ODbL).
