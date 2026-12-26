-- Phase 3b: order chat (D23), hand-off (D28), deposit proof (D27), reports and
-- blocks (store rule for user content). Calls come later (WebRTC, P4).
--
-- Who can write, while the order is active:
--   customer  always
--   merchant  store orders, until the rider picks up (FOH talks to the customer)
--   rider     after the grab, until delivered
-- After delivered / declined / cancelled the chat is read-only.

create table food.order_messages (
  id bigint generated always as identity primary key,
  order_id uuid not null references food.orders (id) on delete cascade,
  sender_id uuid references auth.users (id),
  sender food.actor_kind not null,
  kind text not null default 'text' check (kind in ('text', 'deposit_proof', 'system')),
  body text check (char_length(body) <= 1000),
  photo_path text,
  created_at timestamptz not null default now(),
  check (body is not null or photo_path is not null)
);

create index order_messages_order_idx on food.order_messages (order_id, id);
create index order_messages_sender_recent_idx on food.order_messages (sender_id, created_at desc);

alter table food.order_messages enable row level security;
create policy order_messages_parties_read on food.order_messages for select to authenticated
  using (food.can_see_order(order_id));
grant select on food.order_messages to authenticated;
grant all on food.order_messages to service_role;

-- Who may write now (null = nobody / read-only).
create or replace function food.chat_actor(p_user_id uuid, p_order food.orders)
returns food.actor_kind
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_order.status in ('delivered', 'declined', 'cancelled') then null
    when p_order.customer_id = p_user_id then 'customer'::food.actor_kind
    when p_order.rider_id = p_user_id then 'rider'::food.actor_kind
    when p_order.store_id is not null and p_order.status <> 'picked_up'
      and exists (
        select 1 from food.stores s join core.profiles p on p.id = s.owner_id
        where s.id = p_order.store_id and s.owner_id = p_user_id and p.status = 'active'
      ) then 'merchant'::food.actor_kind
    else null
  end
$$;

revoke all on function food.chat_actor(uuid, food.orders) from public, anon, authenticated;

create or replace function food.send_message(
  p_order_id uuid,
  p_body text,
  p_photo_path text default null,
  p_kind text default 'text'
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  o food.orders;
  who food.actor_kind;
  new_id bigint;
begin
  select * into o from food.orders where id = p_order_id;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  who := food.chat_actor(uid, o);
  if who is null then
    raise exception 'chat_closed' using errcode = '42501';
  end if;
  if p_kind not in ('text', 'deposit_proof') then
    raise exception 'bad_kind' using errcode = '22023';
  end if;
  if p_kind = 'deposit_proof' and (who <> 'customer' or o.status <> 'awaiting_deposit' or p_photo_path is null) then
    raise exception 'no_deposit_needed' using errcode = '42501';
  end if;
  -- Photos must be in this order's chat folder.
  if p_photo_path is not null and p_photo_path not like p_order_id::text || '/%' then
    raise exception 'bad_photo' using errcode = '22023';
  end if;
  if coalesce(char_length(trim(p_body)), 0) = 0 and p_photo_path is null then
    raise exception 'empty' using errcode = '22023';
  end if;
  -- Flood guard: 20 messages a minute per person.
  if (select count(*) from food.order_messages
      where sender_id = uid and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'slow_down' using errcode = '54000';
  end if;

  insert into food.order_messages (order_id, sender_id, sender, kind, body, photo_path)
  values (p_order_id, uid, who, p_kind, nullif(trim(p_body), ''), p_photo_path)
  returning id into new_id;
  return new_id;
end;
$$;

revoke all on function food.send_message(uuid, text, text, text) from public, anon;
grant execute on function food.send_message(uuid, text, text, text) to authenticated;

-- Chat photos (deposit proof): private bucket, path <order_id>/<name>.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat', 'chat', false, 3145728, array['image/webp', 'image/jpeg'])
on conflict (id) do nothing;

create or replace function food.order_of_path(p_name text)
returns uuid
language sql
immutable
as $$
  select case
    when (storage.foldername(p_name))[1] ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then ((storage.foldername(p_name))[1])::uuid
  end
$$;

create policy chat_parties_read on storage.objects for select to authenticated
  using (bucket_id = 'chat' and food.can_see_order(food.order_of_path(name)));
create policy chat_parties_insert on storage.objects for insert to authenticated
  with check (
    bucket_id = 'chat' and exists (
      select 1 from food.orders o
      where o.id = food.order_of_path(name) and food.chat_actor((select auth.uid()), o) is not null
    )
  );

-- Reports (customer, rider, merchant; during or after the order) and blocks.
create table food.message_reports (
  id bigint generated always as identity primary key,
  order_id uuid not null references food.orders (id) on delete cascade,
  message_id bigint references food.order_messages (id) on delete set null,
  reporter_id uuid not null references auth.users (id),
  reason text not null check (char_length(reason) between 3 and 500),
  status text not null default 'open' check (status in ('open', 'reviewed', 'closed')),
  created_at timestamptz not null default now()
);

alter table food.message_reports enable row level security;
create policy message_reports_own_read on food.message_reports for select to authenticated
  using (reporter_id = (select auth.uid()));
grant select on food.message_reports to authenticated;
grant all on food.message_reports to service_role;

create or replace function food.report_order_chat(p_order_id uuid, p_reason text, p_message_id bigint default null)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_id bigint;
begin
  if not food.can_see_order(p_order_id) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if p_message_id is not null and not exists (
    select 1 from food.order_messages where id = p_message_id and order_id = p_order_id
  ) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  insert into food.message_reports (order_id, message_id, reporter_id, reason)
  values (p_order_id, p_message_id, (select auth.uid()), trim(p_reason))
  returning id into new_id;
  return new_id;
end;
$$;

revoke all on function food.report_order_chat(uuid, text, bigint) from public, anon;
grant execute on function food.report_order_chat(uuid, text, bigint) to authenticated;

create table core.user_blocks (
  blocker_id uuid not null references auth.users (id) on delete cascade,
  blocked_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

alter table core.user_blocks enable row level security;
create policy user_blocks_own on core.user_blocks for all to authenticated
  using (blocker_id = (select auth.uid())) with check (blocker_id = (select auth.uid()));
grant select, insert, delete on core.user_blocks to authenticated;
grant all on core.user_blocks to service_role;

-- System messages: order status changes and deposit reminders.
create or replace function food.status_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  express boolean := (select flow = 'express' from food.orders where id = new.order_id);
  msg text;
begin
  msg := case
    when new.note = 'rider assigned' then 'A rider is assigned to this order.'
    when new.to_status = 'awaiting_deposit' then
      'Large order: please pay the deposit to the store and send a photo of the receipt here.'
    when new.to_status = 'placed' and express then 'Looking for a rider.'
    when new.to_status = 'placed' then 'Order sent to the store.'
    when new.to_status = 'accepted' then 'Order accepted.'
    when new.to_status = 'preparing' then 'The store is preparing your order.'
    when new.to_status = 'ready' then 'Ready for pick-up.'
    when new.to_status = 'picked_up' then 'Picked up. You now chat with the rider.'
    when new.to_status = 'delivered' then 'Delivered. This chat is now read-only.'
    when new.to_status = 'declined' then 'The store declined the order.'
    when new.to_status = 'cancelled' then 'The order was cancelled.'
  end;
  if msg is not null then
    insert into food.order_messages (order_id, sender, kind, body)
    values (new.order_id, 'system', 'system', msg);
  end if;
  return new;
end;
$$;

create trigger order_events_status_message
  after insert on food.order_events
  for each row execute function food.status_message();

-- Every 5 minutes, remind about an unpaid deposit (auto-cancel is at 30 min).
create or replace function food.remind_deposits()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  insert into food.order_messages (order_id, sender, kind, body)
  select o.id, 'system', 'system',
    'Reminder: the deposit is still needed. The order is cancelled 30 minutes after it was placed.'
  from food.orders o
  where o.status = 'awaiting_deposit'
    and o.placed_at < now() - interval '4 minutes'
    and not exists (
      select 1 from food.order_messages m
      where m.order_id = o.id and m.kind = 'system' and m.created_at > now() - interval '5 minutes'
    )
    and not exists (
      select 1 from food.order_messages m
      where m.order_id = o.id and m.kind = 'deposit_proof'
    );
  get diagnostics n = row_count;
  return n;
end;
$$;

revoke all on function food.remind_deposits() from public, anon, authenticated;
select cron.schedule('remind-deposits', '* * * * *', $$select food.remind_deposits()$$);

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table food.order_messages;
  end if;
end;
$$;
