-- B365-066: calls ring at once, also when the app is closed.
-- * The alert left with the every-minute cron, but a call rings for 45 s, so
--   it often came after the call was over. Calls, missed calls and loud
--   alerts now wake notify-send as soon as the row is saved. The cron stays as
--   the safety net.
-- * data.caller says who calls, data.expires_at (epoch ms) when ringing ends
--   (notify-send drops a late one), data.decline_token lets the phone decline
--   from the lock screen without opening the app.
-- * A call nobody answers becomes a "Missed call" alert, which also stops the
--   ringing on the phone.

alter table food.calls add column decline_token uuid not null default gen_random_uuid();

-- Wakes notify-send now. Needs pg_net and the two Vault secrets of the cron;
-- without them, or on any error, the cron sends the alert within a minute.
create or replace function core.send_notifications_now()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from fresh n where n.channel = 'alert' or n.data ->> 'type' in ('call', 'call_missed')) then
    return null;
  end if;
  begin
    if exists (select 1 from pg_catalog.pg_extension where extname = 'pg_net') then
      execute $q$
        select net.http_post(
          url := u.decrypted_secret || '/functions/v1/notify-send',
          headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', s.decrypted_secret),
          body := '{}'::jsonb, timeout_milliseconds := 20000)
        from vault.decrypted_secrets u, vault.decrypted_secrets s
        where u.name = 'project_url' and s.name = 'cron_secret'
      $q$;
    end if;
  exception when others then
    raise warning 'send_notifications_now: %', sqlerrm;
  end;
  return null;
end;
$$;
revoke all on function core.send_notifications_now() from public, anon, authenticated;

create trigger notification_outbox_send_now
  after insert on core.notification_outbox
  referencing new table as fresh
  for each statement execute function core.send_notifications_now();

-- Same rules as 20261226001000; only the alert changed.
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
  c food.calls;
  caller text;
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
    insert into food.calls (order_id, caller_id, callee_id) values (o.id, me, target) returning * into c;
  exception when unique_violation then
    raise exception 'line_busy' using errcode = '22023';
  end;
  caller := case when me = o.rider_id then 'rider' when me = o.customer_id then 'customer' else 'store' end;
  insert into core.notification_outbox (user_id, title, body, data, channel)
  values (target, 'Incoming call',
    case caller when 'rider' then 'Your rider' when 'customer' then 'The customer' else 'The store' end
      || ' is calling about order ' || o.code || '.',
    jsonb_build_object('type', 'call', 'order_id', o.id::text, 'order_code', o.code, 'call_id', c.id::text,
      'caller', caller, 'decline_token', c.decline_token::text,
      'expires_at', (extract(epoch from c.created_at + interval '45 seconds') * 1000)::bigint::text)
    || case p_to when 'customer' then '{"to_app":"customer"}'::jsonb
                 when 'rider' then '{"to_app":"partner"}'::jsonb
                 -- An owner who ordered here also has the Customer app.
                 else case when target = o.customer_id then '{"to_app":"web"}'::jsonb else '{}'::jsonb end end,
    'alert');
  return c.id;
end;
$$;

-- Nobody answered (the caller hung up, or 45 s passed): tell the callee once.
-- The "Incoming call" row goes away, so the list shows only the missed call.
create or replace function food.notify_missed_call()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  ring core.notification_outbox;
begin
  delete from core.notification_outbox n
  where n.user_id = new.callee_id and n.data ->> 'type' = 'call' and n.data ->> 'call_id' = new.id::text
  returning n.* into ring;
  if found then
    insert into core.notification_outbox (user_id, title, body, data, channel)
    values (new.callee_id, 'Missed call', 'Missed call about order ' || (ring.data ->> 'order_code') || '.',
      (ring.data - 'decline_token' - 'expires_at') || '{"type":"call_missed"}', 'default');
  end if;
  return null;
end;
$$;
revoke all on function food.notify_missed_call() from public, anon, authenticated;

create trigger calls_missed
  after update of status on food.calls
  for each row when (old.status = 'ringing' and new.status = 'missed')
  execute function food.notify_missed_call();

-- Decline from the lock screen: the phone has no sign-in there, so it proves
-- itself with the one-time token of the alert. It can only stop a ringing call.
create or replace function food.decline_call(p_call uuid, p_token uuid)
returns void language sql security definer set search_path = '' as $$
  update food.calls set status = 'declined', ended_at = now()
  where id = p_call and decline_token = p_token and status = 'ringing'
$$;
revoke all on function food.decline_call(uuid, uuid) from public;
grant execute on function food.decline_call(uuid, uuid) to anon, authenticated;

-- Calls whose caller lost the connection also end as missed.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('expire-calls', '* * * * *', 'select food.expire_calls()');
  end if;
end $$;
