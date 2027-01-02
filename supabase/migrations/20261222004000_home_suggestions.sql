-- D21: automatic "Featured food" on the customer home.
-- Admin picks Manual (core.home_featured, as before) or Automatic (score).
-- score = sum(weight x factor) / sum(weights of factors that have data).
-- Factors (0 to 1):
--   orders     = this customer's delivered orders at the store / their most at one store
--   recommend  = no data source yet in the MVP, so it is left out of the sum
--   distance   = 1 - 0.9 x km / farthest km among candidates. RANKING ONLY:
--                straight-line km from the customer's point. Fees always use
--                road routes (D22); this number is never shown as a distance.
--   reviews    = Bayesian rating ((avg x n + 4.0 x 20) / (n + 20) - 3) / 2
-- Closed stores are skipped. Each row also returns up to 2 short reasons.

create table core.home_settings (
  id boolean primary key default true check (id),
  featured_mode text not null default 'manual' check (featured_mode in ('manual', 'auto')),
  featured_count smallint not null default 5 check (featured_count between 3 and 5),
  w_orders smallint not null default 35 check (w_orders between 0 and 100),
  w_recommend smallint not null default 20 check (w_recommend between 0 and 100),
  w_distance smallint not null default 25 check (w_distance between 0 and 100),
  w_reviews smallint not null default 20 check (w_reviews between 0 and 100),
  updated_at timestamptz not null default now(),
  check (w_orders + w_recommend + w_distance + w_reviews > 0)
);
insert into core.home_settings default values;

alter table core.home_settings enable row level security;
create policy home_settings_public_read on core.home_settings for select to anon, authenticated using (true);
grant select on core.home_settings to anon, authenticated;
grant all on core.home_settings to service_role;
-- Writes only through core.admin_save_home_settings (validated + audited).

create or replace function core.admin_save_home_settings(
  p_mode text,
  p_count smallint,
  p_w_orders smallint,
  p_w_recommend smallint,
  p_w_distance smallint,
  p_w_reviews smallint
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  if p_mode not in ('manual', 'auto') or p_count not between 3 and 5
     or least(p_w_orders, p_w_recommend, p_w_distance, p_w_reviews) < 0
     or greatest(p_w_orders, p_w_recommend, p_w_distance, p_w_reviews) > 100
     or p_w_orders + p_w_recommend + p_w_distance + p_w_reviews = 0 then
    raise exception 'bad_settings' using errcode = '22023';
  end if;
  update core.home_settings set
    featured_mode = p_mode, featured_count = p_count,
    w_orders = p_w_orders, w_recommend = p_w_recommend,
    w_distance = p_w_distance, w_reviews = p_w_reviews,
    updated_at = now();
  perform core.audit('home.settings', 'home_settings', 'singleton',
    jsonb_build_object('mode', p_mode, 'count', p_count,
      'weights', jsonb_build_array(p_w_orders, p_w_recommend, p_w_distance, p_w_reviews)));
end;
$$;

revoke all on function core.admin_save_home_settings(text, smallint, smallint, smallint, smallint, smallint) from public, anon;
grant execute on function core.admin_save_home_settings(text, smallint, smallint, smallint, smallint, smallint) to authenticated;

-- Per-customer suggestions. p_lat/p_lng = the delivery point the app uses
-- (default address or GPS); null = no distance factor. Guests get no order
-- factor. Works in Manual mode too (returns the admin's picks, in order).
create or replace function food.home_suggestions(
  p_kind food.store_kind default 'restaurant',
  p_lat double precision default null,
  p_lng double precision default null
)
returns table (store_id uuid, score numeric, reasons text[])
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  cfg core.home_settings;
  uid uuid := (select auth.uid());
  here extensions.geography;
begin
  select * into cfg from core.home_settings where id;
  if cfg.featured_mode = 'manual' then
    return query
      select f.store_id, null::numeric, array[]::text[]
      from core.home_featured f
      join food.stores s on s.id = f.store_id
      where s.status = 'live' and s.kind = p_kind
      order by f.sort, f.created_at
      limit cfg.featured_count;
    return;
  end if;

  if p_lat between 4 and 22 and p_lng between 116 and 127 then
    here := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  end if;

  return query
  with cand as (
    select s.id, s.rating_avg, s.rating_count,
      case when here is null then null else extensions.st_distance(s.location, here) / 1000.0 end as km,
      (select count(*) from food.orders o
        where uid is not null and o.customer_id = uid and o.store_id = s.id and o.status = 'delivered') as mine
    from food.stores s
    where s.status = 'live' and s.kind = p_kind and food.store_is_open(s.id)
  ),
  norm as (
    select c.*,
      max(c.mine) over () as max_mine,
      max(c.km) over () as max_km
    from cand c
  ),
  f as (
    select n.id, n.mine, n.km, n.rating_avg, n.rating_count,
      case when uid is null or n.max_mine = 0 then null else n.mine::numeric / n.max_mine end as f_orders,
      case when n.km is null or coalesce(n.max_km, 0) = 0 then null
           else 1 - 0.9 * n.km / n.max_km end as f_distance,
      ((coalesce(n.rating_avg, 4.0) * n.rating_count + 4.0 * 20) / (n.rating_count + 20) - 3) / 2 as f_reviews
    from norm n
  ),
  scored as (
    select f.*,
      (coalesce(cfg.w_orders * f.f_orders, 0)
        + coalesce(cfg.w_distance * f.f_distance, 0)
        + cfg.w_reviews * greatest(least(f.f_reviews, 1), 0))
      / nullif(
          (case when f.f_orders is null then 0 else cfg.w_orders end)
        + (case when f.f_distance is null then 0 else cfg.w_distance end)
        + cfg.w_reviews, 0) as s
    from f
  )
  select sc.id,
    round(coalesce(sc.s, 0)::numeric, 4),
    (array_remove(array[
        case when sc.mine > 0 then 'You ordered ' || sc.mine || 'x' end,
        case when sc.km is not null and sc.km < 3 then 'Near you' end,
        case when sc.rating_count >= 5 and sc.rating_avg >= 4.5 then 'Rated ' || sc.rating_avg end
      ], null))[1:2]
  from scored sc
  order by sc.s desc nulls last, sc.rating_count desc, sc.id
  limit cfg.featured_count;
end;
$$;

revoke all on function food.home_suggestions(food.store_kind, double precision, double precision) from public;
grant execute on function food.home_suggestions(food.store_kind, double precision, double precision) to anon, authenticated;
