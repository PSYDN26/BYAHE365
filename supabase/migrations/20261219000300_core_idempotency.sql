-- M1 step 3: server side of "No double actions" (layer 3).
-- Every write endpoint calls core.idempotency_begin() first and
-- core.idempotency_finish() last, in the same transaction as the change.

create type core.idempotency_state as enum ('in_progress', 'done');

create table core.idempotency_keys (
  user_id uuid not null references auth.users (id) on delete cascade,
  key uuid not null,
  endpoint text not null check (char_length(endpoint) between 1 and 100),
  request_hash text not null check (char_length(request_hash) = 64),
  state core.idempotency_state not null default 'in_progress',
  http_status smallint,
  response jsonb,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '24 hours',
  primary key (user_id, key)
);

comment on table core.idempotency_keys is 'One row per user intent. Service role only. Purged after 24 h.';

create index idempotency_keys_expires_at_idx on core.idempotency_keys (expires_at);

alter table core.idempotency_keys enable row level security;
-- No policies: apps can never read or write this table directly.
grant all on core.idempotency_keys to service_role;

-- Result of idempotency_begin:
--   outcome 'new'        -> run the action, then call idempotency_finish
--   outcome 'replay'     -> return the stored http_status + response
--   outcome 'in_progress'-> the first request is still running (HTTP 409)
--   outcome 'mismatch'   -> same key, different body (HTTP 422)
create type core.idempotency_result as (
  outcome text,
  http_status smallint,
  response jsonb
);

create or replace function core.idempotency_begin(
  p_user_id uuid,
  p_key uuid,
  p_endpoint text,
  p_request_hash text
)
returns core.idempotency_result
language plpgsql
set search_path = ''
as $$
declare
  existing core.idempotency_keys%rowtype;
begin
  insert into core.idempotency_keys (user_id, key, endpoint, request_hash)
  values (p_user_id, p_key, p_endpoint, p_request_hash)
  on conflict (user_id, key) do nothing;

  if found then
    return ('new', null, null)::core.idempotency_result;
  end if;

  select * into existing
  from core.idempotency_keys k
  where k.user_id = p_user_id and k.key = p_key
  for update;

  -- An expired key is free to use again.
  if existing.expires_at <= now() then
    update core.idempotency_keys k
    set endpoint = p_endpoint,
        request_hash = p_request_hash,
        state = 'in_progress',
        http_status = null,
        response = null,
        created_at = now(),
        expires_at = now() + interval '24 hours'
    where k.user_id = p_user_id and k.key = p_key;
    return ('new', null, null)::core.idempotency_result;
  end if;

  if existing.endpoint <> p_endpoint or existing.request_hash <> p_request_hash then
    return ('mismatch', 422, null)::core.idempotency_result;
  end if;

  if existing.state = 'in_progress' then
    return ('in_progress', 409, null)::core.idempotency_result;
  end if;

  return ('replay', existing.http_status, existing.response)::core.idempotency_result;
end;
$$;

create or replace function core.idempotency_finish(
  p_user_id uuid,
  p_key uuid,
  p_http_status smallint,
  p_response jsonb
)
returns void
language plpgsql
set search_path = ''
as $$
begin
  update core.idempotency_keys k
  set state = 'done',
      http_status = p_http_status,
      response = p_response
  where k.user_id = p_user_id and k.key = p_key and k.state = 'in_progress';

  if not found then
    raise exception 'idempotency key % not in progress', p_key
      using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function core.idempotency_begin(uuid, uuid, text, text) from public, anon, authenticated;
revoke all on function core.idempotency_finish(uuid, uuid, smallint, jsonb) from public, anon, authenticated;
grant execute on function core.idempotency_begin(uuid, uuid, text, text) to service_role;
grant execute on function core.idempotency_finish(uuid, uuid, smallint, jsonb) to service_role;

-- Hourly purge of expired keys.
select cron.schedule(
  'purge-idempotency-keys',
  '17 * * * *',
  $$delete from core.idempotency_keys where expires_at < now() - interval '1 hour'$$
);
