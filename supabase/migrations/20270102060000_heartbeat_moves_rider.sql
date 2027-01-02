-- B365-117 (Sherwin, 2027-01-02): the rider moved 1 km and the icon stayed.
-- The delivery updates of the rider app had stopped, while the online signal
-- (every minute while the app is on screen) still brought fresh positions.
-- The online signal now also moves the rider on the maps of the jobs the rider
-- has, when the delivery updates are quiet for 15 seconds or more.

create or replace function food.rider_heartbeat(p_lat double precision, p_lng double precision)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  spot extensions.geography;
begin
  if uid is null or not core.has_role(uid, 'delivery_rider') then
    raise exception 'not_rider' using errcode = '42501';
  end if;
  if p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    raise exception 'bad_location' using errcode = '22023';
  end if;
  spot := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  insert into food.rider_presence as r (rider_id, position, online, seen_at)
  values (uid, spot, true, now())
  on conflict (rider_id) do update set position = excluded.position, online = true, seen_at = now();

  insert into food.rider_locations as l (order_id, rider_id, position, updated_at)
  select o.id, uid, spot, now() from food.orders o
  where o.rider_id = uid and food.is_tracking_status(o.status)
  on conflict (order_id) do update
    set position = excluded.position, accuracy_m = null, heading = null,
        updated_at = excluded.updated_at, rider_id = excluded.rider_id
    where l.updated_at < now() - interval '15 seconds';
end;
$$;
