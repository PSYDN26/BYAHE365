-- B365-057 Staff were offered a rider who placed the order (or owns its store);
-- food.admin_assign_rider then always refused. Same as 20261225004000, without
-- those riders.
create or replace function food.admin_rider_choices(p_order uuid)
returns table (rider_id uuid, name text, public_id text, online boolean, km numeric)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  o food.orders;
  pick extensions.geography;
begin
  perform core.require_staff(1);
  select * into o from food.orders where id = p_order;
  select coalesce((select s.location from food.stores s where s.id = o.store_id), o.pickup) into pick;
  return query
  select r.user_id, p.display_name, p.public_id,
    coalesce(rp.online and rp.seen_at > now() - interval '10 minutes', false),
    case when rp.position is null or pick is null then null
         else round((extensions.st_distance(rp.position, pick) / 1000)::numeric, 1) end
  from core.account_roles r
  join core.profiles p on p.id = r.user_id
  left join food.rider_presence rp on rp.rider_id = r.user_id
  where r.role = 'delivery_rider' and r.status = 'active' and p.status <> 'deleted'
    and r.user_id is distinct from o.customer_id
    and not exists (select 1 from food.stores s where s.id = o.store_id and s.owner_id = r.user_id)
    and not exists (select 1 from food.orders x where x.rider_id = r.user_id and x.id <> p_order
                    and x.status in ('accepted', 'preparing', 'ready', 'picked_up'))
  order by 4 desc, 5 nulls last, 2
  limit 50;
end;
$$;
revoke all on function food.admin_rider_choices(uuid) from public, anon;
grant execute on function food.admin_rider_choices(uuid) to authenticated;
