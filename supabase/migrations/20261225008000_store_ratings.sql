-- B365-036 Store ratings. A customer rates a delivered store order once
-- (1 to 5 stars, optional note), within 7 days (Claude's pick). The store's
-- rating_avg and rating_count are recomputed from the ratings. Notes are
-- private feedback: only the store owner and staff can read them; nothing
-- here is shown publicly except the average and the count.

create table food.store_ratings (
  order_id uuid primary key references food.orders (id) on delete cascade,
  store_id uuid not null references food.stores (id) on delete cascade,
  customer_id uuid not null references core.profiles (id),
  stars smallint not null check (stars between 1 and 5),
  note text check (note is null or char_length(note) <= 300),
  created_at timestamptz not null default now()
);
create index store_ratings_store_idx on food.store_ratings (store_id, created_at desc);
alter table food.store_ratings enable row level security;
create policy store_ratings_read on food.store_ratings for select to authenticated
  using (customer_id = (select auth.uid())
    or exists (select 1 from food.stores s where s.id = store_id and s.owner_id = (select auth.uid()))
    or core.staff_level() >= 1);
grant select on food.store_ratings to authenticated;
grant all on food.store_ratings to service_role;

create or replace function food.rate_order(p_order uuid, p_stars int, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  o food.orders;
  delivered_at timestamptz;
  s food.stores;
begin
  select * into o from food.orders where id = p_order;
  if not found or o.customer_id is distinct from auth.uid() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if o.store_id is null or o.status <> 'delivered' then
    raise exception 'cannot_rate' using errcode = '22023';
  end if;
  if p_stars is null or p_stars not between 1 and 5 then
    raise exception 'bad_stars' using errcode = '22023';
  end if;
  select max(at) into delivered_at from food.order_events where order_id = o.id and to_status = 'delivered';
  if coalesce(delivered_at, o.updated_at) < now() - interval '7 days' then
    raise exception 'too_late' using errcode = '22023';
  end if;
  begin
    insert into food.store_ratings (order_id, store_id, customer_id, stars, note)
    values (o.id, o.store_id, o.customer_id, p_stars, nullif(left(btrim(coalesce(p_note, '')), 300), ''));
  exception when unique_violation then
    raise exception 'already_rated' using errcode = '23505';
  end;
  update food.stores st set
    rating_count = x.n,
    rating_avg = round(x.avg, 1)
  from (select count(*)::int as n, avg(stars)::numeric as avg from food.store_ratings where store_id = o.store_id) x
  where st.id = o.store_id
  returning st.* into s;
  return jsonb_build_object('rating_avg', s.rating_avg, 'rating_count', s.rating_count);
end;
$$;
revoke all on function food.rate_order(uuid, int, text) from public, anon;
grant execute on function food.rate_order(uuid, int, text) to authenticated;
