-- B365-117 (Sherwin, 2027-01-02): the rider icon was lost from the order map.
-- The map hid the rider when the last position was older than 10 minutes. Now
-- the last position stays until the job ends, and the line under the map tells
-- how old it is. Who can see it, and its deletion when the order ends or the
-- rider changes, stay the same.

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
     and l.rider_id = o.rider_id;
end;
$$;
