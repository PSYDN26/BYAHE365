-- B365-054: one number can be a customer and a rider. Each alert now goes to
-- the app it is for, so "Your order is ready" no longer shows in the Rider app
-- of the person who ordered.
-- data.to_app = 'customer' | 'partner'. Not set (stores, staff) = every app.
-- data.job = 'new' marks a job that is still free to take, so the Rider app
-- opens the Jobs tab: a rider cannot open an order before taking it.
create or replace function core.tag_notification_app()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  o food.orders;
begin
  if new.data ? 'to_app' then
    return new;
  end if;
  if new.data ->> 'type' = 'cash' then
    new.data := new.data || '{"to_app":"partner"}';
    return new;
  end if;
  if new.data ->> 'order_id' is null
     or new.data ->> 'order_id' !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then
    return new;
  end if;
  select * into o from food.orders where id = (new.data ->> 'order_id')::uuid;
  if not found then
    return new;
  end if;
  -- A rider never has their own order, so customer and rider cannot be the
  -- same person here.
  if new.user_id = o.customer_id then
    new.data := new.data || '{"to_app":"customer"}';
  elsif new.user_id = o.rider_id then
    new.data := new.data || '{"to_app":"partner"}';
  elsif exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = new.user_id) then
    null; -- the store owner: every app, as before
  elsif core.has_role(new.user_id, 'delivery_rider') then
    new.data := new.data || case when o.rider_id is null
      then '{"to_app":"partner","job":"new"}'::jsonb
      else '{"to_app":"partner"}'::jsonb end;
  end if;
  return new;
end;
$$;
revoke all on function core.tag_notification_app() from public, anon, authenticated;

create trigger notification_outbox_app
  before insert on core.notification_outbox
  for each row execute function core.tag_notification_app();

-- The sender uses only the devices of that app.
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
    coalesce((select array_agg(t.token) from core.device_tokens t
              where t.user_id = l.user_id
                and (l.data ->> 'to_app' is null or t.app = l.data ->> 'to_app')), '{}')
  from locked l
$$;
revoke all on function core.claim_notifications(int) from public, anon, authenticated;
grant execute on function core.claim_notifications(int) to service_role;

-- The in-app list, its badge and "mark as read" work per app too. Apps from
-- before this change send no p_app and still get everything.
drop function core.mark_notifications_read(bigint);
create function core.mark_notifications_read(p_up_to bigint default null, p_app text default null)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  if (select auth.uid()) is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  update core.notification_outbox set read_at = now()
  where user_id = (select auth.uid()) and read_at is null
    and (p_up_to is null or id <= p_up_to)
    and (p_app is null or coalesce(data ->> 'to_app', p_app) = p_app);
  get diagnostics n = row_count;
  return n;
end;
$$;
revoke all on function core.mark_notifications_read(bigint, text) from public, anon;
grant execute on function core.mark_notifications_read(bigint, text) to authenticated;

drop function core.unread_notifications();
create function core.unread_notifications(p_app text default null)
returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from core.notification_outbox
  where user_id = (select auth.uid()) and read_at is null
    and created_at > now() - interval '30 days'
    and (p_app is null or coalesce(data ->> 'to_app', p_app) = p_app)
$$;
revoke all on function core.unread_notifications(text) from public, anon;
grant execute on function core.unread_notifications(text) to authenticated;

-- B365-055: the app asks this when it opens. It now answers "did the rider
-- leave the switch on?" (last 12 hours), not "was there a location in the last
-- 10 minutes?", so a closed app comes back online by itself. Who gets jobs
-- does not change: rider_pool and service_status still need a fresh location.
create or replace function food.rider_is_online()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select r.online and r.seen_at > now() - interval '12 hours'
    from food.rider_presence r where r.rider_id = (select auth.uid())
  ), false)
$$;
