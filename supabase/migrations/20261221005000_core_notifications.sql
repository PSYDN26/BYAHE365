-- Phase 2: push notifications (FCM) through an outbox.
-- Order and chat events add rows to core.notification_outbox in the same
-- transaction. The notify-send Edge Function sends them (cron, every minute)
-- and removes dead device tokens. Nothing is lost if FCM is down: rows wait.

create table core.device_tokens (
  token text primary key check (char_length(token) between 20 and 4096),
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null check (platform in ('android', 'ios', 'web')),
  app text not null check (app in ('customer', 'partner', 'web')),
  updated_at timestamptz not null default now()
);

create index device_tokens_user_idx on core.device_tokens (user_id);

alter table core.device_tokens enable row level security;
create policy device_tokens_own_read on core.device_tokens for select to authenticated
  using (user_id = (select auth.uid()));
create policy device_tokens_own_delete on core.device_tokens for delete to authenticated
  using (user_id = (select auth.uid()));
grant select, delete on core.device_tokens to authenticated;
grant all on core.device_tokens to service_role;

-- A token moves to the person who signed in last on that device.
create or replace function core.register_device(p_token text, p_platform text, p_app text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'no_session' using errcode = '42501';
  end if;
  insert into core.device_tokens (token, user_id, platform, app)
  values (p_token, (select auth.uid()), p_platform, p_app)
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, app = excluded.app, updated_at = now();
  -- Keep at most 5 devices per person.
  delete from core.device_tokens
  where user_id = (select auth.uid()) and token not in (
    select token from core.device_tokens where user_id = (select auth.uid())
    order by updated_at desc limit 5
  );
end;
$$;

revoke all on function core.register_device(text, text, text) from public, anon;
grant execute on function core.register_device(text, text, text) to authenticated;

create table core.notification_outbox (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null,
  body text not null,
  -- Small string map for the app, e.g. {"type":"order","order_id":"…"}.
  data jsonb not null default '{}',
  -- 'alert' = loud sound channel (new order for merchants, new job for riders).
  channel text not null default 'default' check (channel in ('default', 'alert')),
  created_at timestamptz not null default now(),
  attempts smallint not null default 0,
  locked_until timestamptz,
  sent_at timestamptz,
  last_error text
);

create index notification_outbox_pending_idx on core.notification_outbox (id) where sent_at is null;

alter table core.notification_outbox enable row level security;
grant all on core.notification_outbox to service_role;

create or replace function core.notify(p_user_id uuid, p_title text, p_body text, p_data jsonb, p_channel text default 'default')
returns void
language sql
security definer
set search_path = ''
as $$
  insert into core.notification_outbox (user_id, title, body, data, channel)
  select p_user_id, p_title, p_body, p_data, p_channel where p_user_id is not null
$$;

revoke all on function core.notify(uuid, text, text, jsonb, text) from public, anon, authenticated;

-- The sender claims a batch (skip locked, so two runs never send twice).
create or replace function core.claim_notifications(p_limit int default 200)
returns table (id bigint, user_id uuid, title text, body text, data jsonb, channel text, tokens text[])
language sql
security definer
set search_path = ''
as $$
  with picked as (
    select n.id from core.notification_outbox n
    where n.sent_at is null and n.attempts < 5
      and (n.locked_until is null or n.locked_until < now())
      and n.created_at > now() - interval '1 hour'
    order by n.id
    limit p_limit
    for update skip locked
  ), locked as (
    update core.notification_outbox n
    set attempts = n.attempts + 1, locked_until = now() + interval '2 minutes'
    from picked where n.id = picked.id
    returning n.*
  )
  select l.id, l.user_id, l.title, l.body, l.data, l.channel,
    coalesce((select array_agg(t.token) from core.device_tokens t where t.user_id = l.user_id), '{}')
  from locked l
$$;

revoke all on function core.claim_notifications(int) from public, anon, authenticated;
grant execute on function core.claim_notifications(int) to service_role;

-- Order events -> who to tell.
create or replace function food.notify_order_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  o food.orders;
  owner uuid;
  data jsonb;
begin
  select * into o from food.orders where id = new.order_id;
  select owner_id into owner from food.stores where id = o.store_id;
  data := jsonb_build_object('type', 'order', 'order_id', o.id::text);

  -- Customer: every change made by someone else.
  if new.actor <> 'customer' then
    perform core.notify(o.customer_id, 'Order ' || o.code, case
      when new.note = 'rider assigned' then 'A rider is assigned to your order.'
      when new.to_status = 'accepted' then 'Your order was accepted.'
      when new.to_status = 'preparing' then 'The store is preparing your order.'
      when new.to_status = 'ready' then 'Your order is ready for pick-up.'
      when new.to_status = 'picked_up' then 'Your order is on the way.'
      when new.to_status = 'delivered' then 'Delivered. Thank you!'
      when new.to_status = 'declined' then 'The store could not take your order.'
      when new.to_status = 'cancelled' then 'Your order was cancelled.'
      else 'Your order was updated.'
    end, data);
  end if;

  -- Merchant: new orders are LOUD (alert channel), customer cancels too.
  if owner is not null and new.to_status in ('placed', 'awaiting_deposit') and new.actor = 'customer' then
    perform core.notify(owner, 'New order ' || o.code,
      case when new.to_status = 'awaiting_deposit' then 'Large order: waiting for the deposit.' else 'Open Byahe365 to accept.' end,
      data, 'alert');
  elsif owner is not null and new.to_status = 'cancelled' and new.actor in ('customer', 'system') then
    perform core.notify(owner, 'Order ' || o.code, 'The order was cancelled.', data);
  end if;

  -- Rider: told when the customer cancels their job.
  if o.rider_id is not null and new.to_status = 'cancelled' then
    perform core.notify(o.rider_id, 'Job ' || o.code, 'This job was cancelled.', data, 'alert');
  end if;

  -- Riders: a new job enters the pool (store accepted, or express placed).
  if o.rider_id is null and (
       (o.flow = 'store' and new.to_status = 'accepted')
    or (o.flow = 'express' and new.to_status = 'placed')) then
    insert into core.notification_outbox (user_id, title, body, data, channel)
    select p.id, 'New job', 'Pick up at ' || left(o.pickup_text, 60), data, 'alert'
    from core.profiles p
    where p.role = 'delivery_rider' and p.status = 'active'
      and not exists (select 1 from food.orders a where a.rider_id = p.id
        and a.status in ('accepted', 'preparing', 'ready', 'picked_up'))
    limit 300;
  end if;
  return new;
end;
$$;

create trigger order_events_notify
  after insert on food.order_events
  for each row execute function food.notify_order_event();

-- Chat: tell the other people on the order (not system lines).
create or replace function food.notify_chat_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  o food.orders;
  owner uuid;
  title text;
  data jsonb;
begin
  if new.kind = 'system' then
    return new;
  end if;
  select * into o from food.orders where id = new.order_id;
  select owner_id into owner from food.stores where id = o.store_id;
  data := jsonb_build_object('type', 'chat', 'order_id', o.id::text);
  title := case new.sender when 'merchant' then 'Message from the store'
    when 'rider' then 'Message from the rider' else 'Message from the customer' end;
  if new.sender_id is distinct from o.customer_id then
    perform core.notify(o.customer_id, title, left(coalesce(new.body, 'Photo'), 120), data);
  end if;
  if owner is not null and new.sender_id is distinct from owner and o.status not in ('picked_up', 'delivered') then
    perform core.notify(owner, title || ' (' || o.code || ')', left(coalesce(new.body, 'Photo'), 120), data,
      case when new.kind = 'deposit_proof' then 'alert' else 'default' end);
  end if;
  if o.rider_id is not null and new.sender_id is distinct from o.rider_id then
    perform core.notify(o.rider_id, title, left(coalesce(new.body, 'Photo'), 120), data);
  end if;
  return new;
end;
$$;

create trigger order_messages_notify
  after insert on food.order_messages
  for each row execute function food.notify_chat_message();

-- Purge sent rows after 7 days.
select cron.schedule('purge-notifications', '23 3 * * *',
  $$delete from core.notification_outbox where created_at < now() - interval '7 days'$$);

-- Cron -> notify-send every minute (needs pg_net + two Vault secrets; see DEPLOY.md).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_net')
     and exists (select 1 from pg_namespace where nspname = 'vault') then
    perform cron.schedule('notify-send', '* * * * *', $job$
      select net.http_post(
        url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/notify-send',
        headers := jsonb_build_object('Content-Type', 'application/json',
          'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret')),
        body := '{}'::jsonb,
        timeout_milliseconds := 20000)
    $job$);
  end if;
end;
$$;
