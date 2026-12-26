-- B365-033 In-app voice calls (WebRTC). Sherwin approved the Cloudflare TURN
-- relay on 2026-12-26 (free up to 1,000 GB a month). Numbers are never
-- shared: people call each other through the order.
-- * Who: the customer, the assigned rider and the store owner of an ACTIVE
--   order can call each other (D30: in the store, the FOH or one-phone
--   device shows the call button).
-- * One live call per order. Ringing ends as missed after 45 s.
-- * Signals (offer, answer, ICE candidates) go through food.call_signals;
--   only the two people on the call can read them.

create table food.calls (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references food.orders (id) on delete cascade,
  caller_id uuid not null references core.profiles (id),
  callee_id uuid not null references core.profiles (id),
  status text not null default 'ringing' check (status in ('ringing', 'active', 'ended', 'declined', 'missed')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  ended_at timestamptz,
  check (caller_id <> callee_id)
);
create unique index calls_one_live_per_order on food.calls (order_id) where status in ('ringing', 'active');
create index calls_callee_idx on food.calls (callee_id, created_at desc);

create table food.call_signals (
  id bigint generated always as identity primary key,
  call_id uuid not null references food.calls (id) on delete cascade,
  from_id uuid not null references core.profiles (id),
  kind text not null check (kind in ('offer', 'answer', 'ice')),
  payload jsonb not null check (octet_length(payload::text) <= 16000),
  created_at timestamptz not null default now()
);
create index call_signals_call_idx on food.call_signals (call_id, id);

alter table food.calls enable row level security;
alter table food.call_signals enable row level security;
create policy calls_party_read on food.calls for select to authenticated
  using ((select auth.uid()) in (caller_id, callee_id));
create policy call_signals_party_read on food.call_signals for select to authenticated
  using (exists (select 1 from food.calls c where c.id = call_id and (select auth.uid()) in (c.caller_id, c.callee_id)));
grant select on food.calls, food.call_signals to authenticated;
grant all on food.calls, food.call_signals to service_role;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table food.calls, food.call_signals;
  end if;
end $$;

-- Ringing calls older than 45 s become missed.
create or replace function food.expire_calls()
returns void language sql security definer set search_path = '' as $$
  update food.calls set status = 'missed', ended_at = now()
  where status = 'ringing' and created_at < now() - interval '45 seconds'
$$;
revoke all on function food.expire_calls() from public, anon, authenticated;

-- p_to: 'customer', 'rider' or 'store'. Returns the new call id.
create or replace function food.start_call(p_order uuid, p_to text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  o food.orders;
  owner uuid;
  target uuid;
  call_id uuid;
begin
  perform food.expire_calls();
  select * into o from food.orders where id = p_order;
  if not found then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select s.owner_id into owner from food.stores s where s.id = o.store_id;
  if me is null or (me <> o.customer_id and me is distinct from o.rider_id and me is distinct from owner) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if o.status not in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up') then
    raise exception 'order_not_active' using errcode = '22023';
  end if;
  target := case p_to when 'customer' then o.customer_id when 'rider' then o.rider_id when 'store' then owner end;
  if target is null or target = me then
    raise exception 'no_one_to_call' using errcode = '22023';
  end if;
  if (select count(*) from food.calls where order_id = o.id and caller_id = me
      and created_at > now() - interval '1 hour') >= 10 then
    raise exception 'too_many_calls' using errcode = '22023';
  end if;
  begin
    insert into food.calls (order_id, caller_id, callee_id) values (o.id, me, target) returning id into call_id;
  exception when unique_violation then
    raise exception 'line_busy' using errcode = '22023';
  end;
  insert into core.notification_outbox (user_id, title, body, data, channel)
  values (target, 'Incoming call', 'Call about order ' || o.code || '.',
    jsonb_build_object('type', 'call', 'order_id', o.id::text, 'call_id', call_id::text), 'alert');
  return call_id;
end;
$$;
revoke all on function food.start_call(uuid, text) from public, anon;
grant execute on function food.start_call(uuid, text) to authenticated;

create or replace function food.answer_call(p_call uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform food.expire_calls();
  update food.calls set status = 'active', answered_at = now()
  where id = p_call and callee_id = auth.uid() and status = 'ringing';
  if not found then
    raise exception 'call_over' using errcode = '22023';
  end if;
end;
$$;
revoke all on function food.answer_call(uuid) from public, anon;
grant execute on function food.answer_call(uuid) to authenticated;

-- Hang up (either side), or decline (callee while ringing). Safe to repeat.
create or replace function food.end_call(p_call uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
  c food.calls;
begin
  select * into c from food.calls where id = p_call for update;
  if not found or auth.uid() not in (c.caller_id, c.callee_id) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if c.status in ('ringing', 'active') then
    update food.calls set
      status = case when c.status = 'active' then 'ended'
                    when auth.uid() = c.callee_id then 'declined' else 'missed' end,
      ended_at = now()
    where id = p_call
    returning status into c.status;
  end if;
  return c.status;
end;
$$;
revoke all on function food.end_call(uuid) from public, anon;
grant execute on function food.end_call(uuid) to authenticated;

create or replace function food.send_call_signal(p_call uuid, p_kind text, p_payload jsonb)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  sid bigint;
begin
  if not exists (select 1 from food.calls where id = p_call and auth.uid() in (caller_id, callee_id)
                 and status in ('ringing', 'active')) then
    raise exception 'call_over' using errcode = '22023';
  end if;
  if (select count(*) from food.call_signals where call_id = p_call) >= 400 then
    raise exception 'too_many_signals' using errcode = '22023';
  end if;
  insert into food.call_signals (call_id, from_id, kind, payload)
  values (p_call, auth.uid(), p_kind, p_payload) returning id into sid;
  return sid;
end;
$$;
revoke all on function food.send_call_signal(uuid, text, jsonb) from public, anon;
grant execute on function food.send_call_signal(uuid, text, jsonb) to authenticated;

-- Calls and signals are kept 30 days.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('purge-calls', '17 3 * * *',
      $c$delete from food.calls where created_at < now() - interval '30 days'$c$);
  end if;
end $$;
