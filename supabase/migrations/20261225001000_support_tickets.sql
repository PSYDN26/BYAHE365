-- B365-027 Customer support tickets (D29). A customer files a ticket, usually
-- from an order (for example a store cancelled after a deposit); a CSR answers
-- and closes it. Writes only through the functions below; reads by row security.

create table food.support_tickets (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users (id),
  order_id uuid references food.orders (id),
  topic text not null check (topic in ('deposit_refund', 'missing_items', 'late', 'rider', 'store', 'payment', 'other')),
  status text not null default 'open' check (status in ('open', 'answered', 'closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  closed_by uuid references auth.users (id),
  closed_at timestamptz
);
create index support_tickets_customer_idx on food.support_tickets (customer_id, created_at desc);
create index support_tickets_queue_idx on food.support_tickets (status, updated_at) where status <> 'closed';
-- One open ticket per order: more messages go into the same ticket.
create unique index support_tickets_one_per_order on food.support_tickets (order_id) where status <> 'closed';

create table food.support_messages (
  id bigint generated always as identity primary key,
  ticket_id uuid not null references food.support_tickets (id) on delete cascade,
  author_id uuid references auth.users (id),
  from_staff boolean not null,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index support_messages_ticket_idx on food.support_messages (ticket_id, id);

alter table food.support_tickets enable row level security;
alter table food.support_messages enable row level security;
create policy support_tickets_read on food.support_tickets for select to authenticated
  using (customer_id = (select auth.uid()) or core.staff_level() >= 1);
create policy support_messages_read on food.support_messages for select to authenticated
  using (exists (select 1 from food.support_tickets t where t.id = ticket_id
    and (t.customer_id = (select auth.uid()) or core.staff_level() >= 1)));
grant select on food.support_tickets, food.support_messages to authenticated;
grant all on food.support_tickets, food.support_messages to service_role;

create or replace function food.open_support_ticket(p_order_id uuid, p_topic text, p_message text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  t_id uuid;
begin
  if me is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  if p_order_id is not null and not exists (
       select 1 from food.orders where id = p_order_id and customer_id = me) then
    raise exception 'not_your_order' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(p_message, ''))) not between 1 and 1000 then
    raise exception 'bad_message' using errcode = '22023';
  end if;
  -- An open ticket for this order already exists: add the message to it.
  if p_order_id is not null then
    select id into t_id from food.support_tickets
    where order_id = p_order_id and status <> 'closed';
  end if;
  if t_id is null then
    if (select count(*) from food.support_tickets where customer_id = me and status <> 'closed') >= 5 then
      raise exception 'too_many_open' using errcode = '54000',
        hint = 'You have 5 open tickets. Wait for an answer first.';
    end if;
    insert into food.support_tickets (customer_id, order_id, topic)
    values (me, p_order_id, p_topic) returning id into t_id;
  else
    update food.support_tickets set status = 'open', updated_at = now() where id = t_id;
  end if;
  insert into food.support_messages (ticket_id, author_id, from_staff, body)
  values (t_id, me, false, btrim(p_message));
  return t_id;
end;
$$;
revoke all on function food.open_support_ticket(uuid, text, text) from public, anon;
grant execute on function food.open_support_ticket(uuid, text, text) to authenticated;

create or replace function food.reply_support_ticket(p_ticket uuid, p_body text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  t record;
  staff boolean := core.staff_level() >= 1;
begin
  select * into t from food.support_tickets where id = p_ticket;
  if not found or (t.customer_id <> me and not staff) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if t.status = 'closed' then
    raise exception 'ticket_closed' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_body, ''))) not between 1 and 1000 then
    raise exception 'bad_message' using errcode = '22023';
  end if;
  insert into food.support_messages (ticket_id, author_id, from_staff, body)
  values (p_ticket, me, staff and t.customer_id <> me, btrim(p_body));
  update food.support_tickets
  set status = case when staff and t.customer_id <> me then 'answered' else 'open' end, updated_at = now()
  where id = p_ticket;
  if staff and t.customer_id <> me then
    insert into core.notification_outbox (user_id, title, body, data)
    values (t.customer_id, 'Byahe365 support answered', left(btrim(p_body), 140),
      jsonb_build_object('type', 'support', 'ticket_id', p_ticket::text));
    perform core.audit('support.reply', 'support_ticket', p_ticket::text, '{}'::jsonb);
  end if;
end;
$$;
revoke all on function food.reply_support_ticket(uuid, text) from public, anon;
grant execute on function food.reply_support_ticket(uuid, text) to authenticated;

create or replace function food.close_support_ticket(p_ticket uuid, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := core.require_staff(1);
  t record;
begin
  select * into t from food.support_tickets where id = p_ticket;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if t.status = 'closed' then
    return;
  end if;
  if nullif(btrim(coalesce(p_note, '')), '') is not null then
    insert into food.support_messages (ticket_id, author_id, from_staff, body)
    values (p_ticket, me, true, left(btrim(p_note), 1000));
  end if;
  update food.support_tickets set status = 'closed', closed_by = me, closed_at = now(), updated_at = now()
  where id = p_ticket;
  insert into core.notification_outbox (user_id, title, body, data)
  values (t.customer_id, 'Support ticket closed',
    coalesce(left(nullif(btrim(p_note), ''), 140), 'Your ticket is closed. Open a new one if you still need help.'),
    jsonb_build_object('type', 'support', 'ticket_id', p_ticket::text));
  perform core.audit('support.close', 'support_ticket', p_ticket::text, jsonb_build_object('note', p_note));
end;
$$;
revoke all on function food.close_support_ticket(uuid, text) from public, anon;
grant execute on function food.close_support_ticket(uuid, text) to authenticated;

-- Dashboard count.
create or replace function food.support_open_count()
returns int language sql stable security definer set search_path = '' as $$
  select case when core.staff_level() >= 1
    then (select count(*)::int from food.support_tickets where status = 'open') else 0 end
$$;
revoke all on function food.support_open_count() from public, anon;
grant execute on function food.support_open_count() to authenticated;
