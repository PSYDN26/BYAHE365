-- Rider live location on the order map.
-- * The assigned rider sends one position every few seconds while the job is
--   active (foreground only; no background tracking in the MVP).
-- * Only the latest point per order is kept. It is deleted when the order ends.
-- * The customer, the store and the rider of THAT order can read it, only while
--   the order is active. Nobody can read the table directly.

create table food.rider_locations (
  order_id uuid primary key references food.orders (id) on delete cascade,
  rider_id uuid not null references auth.users (id),
  position extensions.geography(point, 4326) not null,
  accuracy_m real check (accuracy_m is null or accuracy_m >= 0),
  heading real check (heading is null or (heading >= 0 and heading < 360)),
  updated_at timestamptz not null default now()
);

alter table food.rider_locations enable row level security;
-- No policies: read and write only through the functions below.
revoke all on food.rider_locations from anon, authenticated;
grant all on food.rider_locations to service_role;

-- Statuses in which a rider is on the job.
create or replace function food.is_tracking_status(p food.order_status)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p in ('accepted', 'preparing', 'ready', 'picked_up')
$$;

-- Rider: send my position for my active order. Returns false when the ping is
-- ignored because it came too soon (under 4 s after the last one).
create or replace function food.rider_ping(
  p_order_id uuid,
  p_lat double precision,
  p_lng double precision,
  p_accuracy_m real default null,
  p_heading real default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  o food.orders;
  saved int;
begin
  select * into o from food.orders where id = p_order_id;
  if not found or o.rider_id is distinct from uid then
    raise exception 'not_your_job' using errcode = '42501';
  end if;
  if not food.is_tracking_status(o.status) then
    raise exception 'job_not_active' using errcode = '23514';
  end if;
  if p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    raise exception 'bad_location' using errcode = '22023';
  end if;

  insert into food.rider_locations as l (order_id, rider_id, position, accuracy_m, heading, updated_at)
  values (p_order_id, uid,
    extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography,
    p_accuracy_m, case when p_heading >= 0 and p_heading < 360 then p_heading end, now())
  on conflict (order_id) do update
    set position = excluded.position, accuracy_m = excluded.accuracy_m,
        heading = excluded.heading, updated_at = excluded.updated_at, rider_id = excluded.rider_id
    where l.updated_at < now() - interval '4 seconds';
  get diagnostics saved = row_count;
  return saved > 0;
end;
$$;

revoke all on function food.rider_ping(uuid, double precision, double precision, real, real) from public, anon;
grant execute on function food.rider_ping(uuid, double precision, double precision, real, real) to authenticated;

-- Map data for one order: pick-up, drop-off and (while active) the rider.
-- Only the customer, the store owner or the assigned rider of the order.
create or replace function food.order_tracking(p_order_id uuid)
returns table (
  status food.order_status,
  pickup_lat double precision,
  pickup_lng double precision,
  dropoff_lat double precision,
  dropoff_lng double precision,
  rider_lat double precision,
  rider_lng double precision,
  rider_accuracy_m real,
  rider_heading real,
  rider_updated_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  o food.orders;
begin
  select * into o from food.orders where id = p_order_id;
  if not found or not (
    o.customer_id = uid
    or o.rider_id = uid
    or exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = uid)
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  return query
    select o.status,
      extensions.st_y(o.pickup::extensions.geometry), extensions.st_x(o.pickup::extensions.geometry),
      extensions.st_y(o.dropoff::extensions.geometry), extensions.st_x(o.dropoff::extensions.geometry),
      extensions.st_y(l.position::extensions.geometry), extensions.st_x(l.position::extensions.geometry),
      l.accuracy_m, l.heading, l.updated_at
    from (select 1) one
    left join food.rider_locations l
      on l.order_id = o.id
     and food.is_tracking_status(o.status)
     and l.rider_id = o.rider_id
     and l.updated_at > now() - interval '10 minutes';
end;
$$;

revoke all on function food.order_tracking(uuid) from public, anon;
grant execute on function food.order_tracking(uuid) to authenticated;

-- Forget the position as soon as the order ends or the rider changes.
create or replace function food.clear_rider_location()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not food.is_tracking_status(new.status) or new.rider_id is distinct from old.rider_id then
    delete from food.rider_locations where order_id = new.id;
  end if;
  return new;
end;
$$;

revoke all on function food.clear_rider_location() from public, anon, authenticated;

create trigger orders_clear_rider_location
  after update of status, rider_id on food.orders
  for each row
  when (old.status is distinct from new.status or old.rider_id is distinct from new.rider_id)
  execute function food.clear_rider_location();

-- Safety net: drop any position older than a day.
select cron.schedule('purge-rider-locations', '17 * * * *',
  $$delete from food.rider_locations where updated_at < now() - interval '1 day'$$);
