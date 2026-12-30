#!/usr/bin/env bash
# QA reset of STAGING only. Usage: reset.sh inventory | dry-run | wipe
# Needs PROJECT_REF and SUPABASE_ACCESS_TOKEN. Prints counts only: logs are public.
set -euo pipefail
cd "$(dirname "$0")"
[ "$PROJECT_REF" = jpvzoqzzxdulxlvomofe ] || { echo "::error::not the staging project"; exit 1; }
api="https://api.supabase.com/v1/projects/$PROJECT_REF"
query() { # SQL on stdin; prints the JSON answer, database errors included
  jq -Rs '{query: .}' | curl -sS -X POST "$api/database/query" \
    -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" -H "Content-Type: application/json" -d @-
}
inventory() { query < inventory.sql | jq -e '.[0].inventory'; }

case "$1" in
  inventory) inventory ;;
  dry-run)
    # The last statement raises, so the whole request is rolled back.
    out=$({ cat wipe.sql; echo "do \$d\$ begin raise exception 'dry run ok, rolled back: % logins, % stores left',
      (select count(*) from auth.users), (select count(*) from food.stores); end \$d\$;"; } | query)
    echo "$out" | jq -r '.message // .'
    grep -q 'dry run ok' <<< "$out"
    ;;
  wipe)
    out=$(query < wipe.sql)
    jq -e 'type == "array"' <<< "$out" > /dev/null || { jq -r '.message // .' <<< "$out"; exit 1; }
    # Files go through the Storage API, so the stored file goes too and not only its row.
    key=$(curl -fsS -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" "$api/api-keys?reveal=true" |
      jq -r '[.[] | select(.type == "secret" or .name == "service_role")][0].api_key')
    echo "::add-mask::$key"
    # Banner and ad pictures (media/home, media/promo) are set-up and stay.
    files=$(echo "select bucket_id, jsonb_agg(name) as names from storage.objects
      where not (bucket_id = 'media' and (storage.foldername(name))[1] in ('home', 'promo')) and bucket_id <> 'kyc-engine' group by 1" | query)
    jq -c '.[]' <<< "$files" | while read -r row; do
      bucket=$(jq -r .bucket_id <<< "$row")
      jq -c '.names as $n | range(0; $n | length; 100) as $i | {prefixes: $n[$i:$i + 100]}' <<< "$row" | while read -r body; do
        curl -fsS -X DELETE "https://$PROJECT_REF.supabase.co/storage/v1/object/$bucket" \
          -H "apikey: $key" -H "Authorization: Bearer $key" -H "Content-Type: application/json" -d "$body" |
          jq -r --arg b "$bucket" '"\($b): \(length) files deleted"'
      done
    done
    inventory
    ;;
  *) echo "usage: reset.sh inventory | dry-run | wipe"; exit 1 ;;
esac
