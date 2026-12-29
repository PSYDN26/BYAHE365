-- B365-070 (Sherwin, 2026-12-29, D47): a merchant asks to move the store, staff approve.
-- * One open request per store: new barangay, street, pin and reason.
-- * The old address stays in use until staff (level 2+) approve.
-- * Approve needs: owner still an active merchant, new pin inside a service
--   area, and no open orders (an order keeps the pick-up point it was made with).
-- * A store that was never live is saved at once: the store review checks it.
-- * No direct table access; everything goes through the functions below.

create type food.store_move_status as enum ('pending', 'approved', 'rejected', 'cancelled');

create table food.store_moves (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references food.stores (id) on delete cascade,
  status food.store_move_status not null default 'pending',
  old_barangay_code text not null references core.psgc (code),
  old_street text not null,
  old_location extensions.geography(point, 4326) not null,
  new_barangay_code text not null references core.psgc (code),
  new_street text not null check (char_length(new_street) between 3 and 160),
  new_location extensions.geography(point, 4326) not null,
  reason text not null check (char_length(reason) between 3 and 300),
  review_note text check (char_length(review_note) <= 200),
  created_at timestamptz not null default now(),
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz
);
create unique index store_moves_one_pending_idx on food.store_moves (store_id) where status = 'pending';
create index store_moves_store_idx on food.store_moves (store_id, created_at desc);

alter table food.store_moves enable row level security;
revoke all on food.store_moves from anon, authenticated;
grant all on food.store_moves to service_role;

-- "Barangay, City" for a barangay code.
create or replace function food.place_text(p_barangay_code text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select b.name || coalesce(', ' || c.name, '')
  from core.psgc b left join core.psgc c on c.code = b.parent_code
  where b.code = p_barangay_code
$$;
revoke all on function food.place_text(text) from public, anon, authenticated;

-- Statuses of an order that is not finished yet.
create or replace function food.open_orders_of(p_store_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int from food.orders
  where store_id = p_store_id
    and status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up')
$$;
revoke all on function food.open_orders_of(uuid) from public, anon, authenticated;

-- Merchant: ask to move. Returns 'saved' (never-live store) or 'pending'.
create or replace function food.request_store_move(
  p_store_id uuid, p_barangay_code text, p_street text,
  p_lat double precision, p_lng double precision, p_reason text default null)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  s food.stores;
  pt extensions.geography;
  clean_street text := trim(coalesce(p_street, ''));
  clean_reason text := trim(coalesce(p_reason, ''));
begin
  select * into s from food.stores where id = p_store_id and owner_id = uid for update;
  if not found or s.erased_at is not null
     or coalesce(core.role_status(uid, 'merchant')::text, '') not in ('active', 'pending_review') then
    raise exception 'not_owner' using errcode = '42501';
  end if;
  if char_length(clean_street) not between 3 and 160
     or not exists (select 1 from core.psgc b where b.code = p_barangay_code) then
    raise exception 'bad_address' using errcode = '22023';
  end if;
  if p_lat is null or p_lng is null or p_lat not between 4 and 22 or p_lng not between 116 and 127 then
    raise exception 'bad_location' using errcode = '22023';
  end if;
  if core.service_area_at(p_lat, p_lng) is null then
    raise exception 'outside_service_area' using errcode = '22023';
  end if;
  pt := extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography;
  if s.barangay_code = p_barangay_code and s.street = clean_street
     and extensions.st_dwithin(s.location, pt, 1) then
    raise exception 'nothing_changed' using errcode = '22023';
  end if;

  if s.status in ('draft', 'pending_review') then
    update food.stores set barangay_code = p_barangay_code, street = clean_street, location = pt
    where id = s.id;
    perform core.audit('store.address_before_live', 'store', s.id::text,
      jsonb_build_object('moved_m', round(extensions.st_distance(s.location, pt))));
    return 'saved';
  end if;

  if char_length(clean_reason) not between 3 and 300 then
    raise exception 'reason_needed' using errcode = '22023';
  end if;
  if exists (select 1 from food.store_moves m where m.store_id = s.id and m.status = 'pending') then
    raise exception 'already_pending' using errcode = '22023';
  end if;
  insert into food.store_moves (store_id, old_barangay_code, old_street, old_location,
    new_barangay_code, new_street, new_location, reason)
  values (s.id, s.barangay_code, s.street, s.location, p_barangay_code, clean_street, pt, clean_reason);
  return 'pending';
end;
$$;
revoke all on function food.request_store_move(uuid, text, text, double precision, double precision, text) from public, anon;
grant execute on function food.request_store_move(uuid, text, text, double precision, double precision, text) to authenticated;

-- Merchant: take back an open request.
create or replace function food.cancel_store_move(p_move_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update food.store_moves m set status = 'cancelled'
  from food.stores s
  where m.id = p_move_id and m.status = 'pending'
    and s.id = m.store_id and s.owner_id = (select auth.uid());
  if not found then
    raise exception 'already_decided' using errcode = '22023';
  end if;
end;
$$;
revoke all on function food.cancel_store_move(uuid) from public, anon;
grant execute on function food.cancel_store_move(uuid) to authenticated;

-- Merchant: the store's address in full and the latest request, if any.
create or replace function food.my_store_address(p_store_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'barangay_code', s.barangay_code,
    'city_code', b.parent_code,
    'place', food.place_text(s.barangay_code),
    'street', s.street, 'lat', s.lat, 'lng', s.lng,
    'move', (select jsonb_build_object(
        'id', m.id, 'status', m.status, 'street', m.new_street,
        'place', food.place_text(m.new_barangay_code),
        'lat', extensions.st_y(m.new_location::extensions.geometry),
        'lng', extensions.st_x(m.new_location::extensions.geometry),
        'reason', m.reason, 'review_note', m.review_note, 'created_at', m.created_at)
      from food.store_moves m where m.store_id = s.id
      order by m.created_at desc limit 1))
  from food.stores s join core.psgc b on b.code = s.barangay_code
  where s.id = p_store_id and s.owner_id = (select auth.uid())
$$;
revoke all on function food.my_store_address(uuid) from public, anon;
grant execute on function food.my_store_address(uuid) to authenticated;

-- Staff: requests with both addresses. Requests of closing accounts are hidden.
create or replace function food.admin_store_moves(p_status food.store_move_status default 'pending')
returns table (
  id uuid, store_id uuid, store_name text, store_status food.store_status, accepting_orders boolean,
  status food.store_move_status, reason text, review_note text, created_at timestamptz, reviewed_at timestamptz,
  old_street text, old_place text, old_lat double precision, old_lng double precision,
  new_street text, new_place text, new_lat double precision, new_lng double precision,
  moved_m int, in_service_area boolean, open_orders int)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  return query
  select m.id, s.id, s.name, s.status, s.accepting_orders,
    m.status, m.reason, m.review_note, m.created_at, m.reviewed_at,
    m.old_street, food.place_text(m.old_barangay_code),
    extensions.st_y(m.old_location::extensions.geometry), extensions.st_x(m.old_location::extensions.geometry),
    m.new_street, food.place_text(m.new_barangay_code),
    extensions.st_y(m.new_location::extensions.geometry), extensions.st_x(m.new_location::extensions.geometry),
    round(extensions.st_distance(m.old_location, m.new_location))::int,
    core.service_area_at(extensions.st_y(m.new_location::extensions.geometry),
      extensions.st_x(m.new_location::extensions.geometry)) is not null,
    food.open_orders_of(s.id)
  from food.store_moves m
  join food.stores s on s.id = m.store_id
  where m.status = p_status
    and (p_status <> 'pending' or core.has_role(s.owner_id, 'merchant'))
  order by case when p_status = 'pending' then m.created_at end, m.reviewed_at desc nulls last
  limit 100;
end;
$$;
revoke all on function food.admin_store_moves(food.store_move_status) from public, anon;
grant execute on function food.admin_store_moves(food.store_move_status) to authenticated;

-- Staff: approve (moves the store) or reject (reason needed). Audited.
create or replace function food.admin_review_store_move(p_move_id uuid, p_approve boolean, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  m food.store_moves;
  s food.stores;
  note text := nullif(trim(coalesce(p_note, '')), '');
begin
  perform core.require_staff(2);
  if not p_approve and char_length(coalesce(note, '')) < 3 then
    raise exception 'note_needed' using errcode = '23514';
  end if;
  -- Store first (same lock order as request_store_move). FOR UPDATE also waits
  -- for orders being placed now, so the open-order count below sees them.
  select st.* into s from food.stores st
  where st.id = (select x.store_id from food.store_moves x where x.id = p_move_id) for update;
  select * into m from food.store_moves where id = p_move_id for update;
  if m.id is null or m.status <> 'pending' then
    raise exception 'already_decided' using errcode = '22023';
  end if;

  if p_approve then
    if not core.has_role(s.owner_id, 'merchant') then
      raise exception 'owner_not_active' using errcode = '23514';
    end if;
    if core.service_area_at(extensions.st_y(m.new_location::extensions.geometry),
         extensions.st_x(m.new_location::extensions.geometry)) is null then
      raise exception 'outside_service_area' using errcode = '22023';
    end if;
    if food.open_orders_of(s.id) > 0 then
      raise exception 'open_orders' using errcode = '22023';
    end if;
    update food.stores set barangay_code = m.new_barangay_code, street = m.new_street,
      location = m.new_location
    where id = s.id;
  end if;

  update food.store_moves
  set status = case when p_approve then 'approved'::food.store_move_status else 'rejected'::food.store_move_status end,
      review_note = left(note, 200), reviewed_by = (select auth.uid()), reviewed_at = now()
  where id = m.id;
  -- No addresses in the audit log: it outlives the store's own data.
  perform core.audit(case when p_approve then 'store_move.approve' else 'store_move.reject' end,
    'store', s.id::text, jsonb_build_object('move_id', m.id, 'note', note,
      'moved_m', round(extensions.st_distance(m.old_location, m.new_location))));
  perform core.notify(s.owner_id,
    case when p_approve then 'Your store address is updated' else 'Store move not approved' end,
    case when p_approve then 'Customers and riders now see ' || m.new_street || '. New orders use the new pin.'
         else 'Your old address stays. Reason: ' || left(note, 200) end,
    jsonb_build_object('type', 'store_move', 'store_id', s.id, 'to_app', 'web'));
end;
$$;
revoke all on function food.admin_review_store_move(uuid, boolean, text) from public, anon;
grant execute on function food.admin_review_store_move(uuid, boolean, text) to authenticated;

-- An order placed in the same moment as an approval must not keep the old
-- pick-up point: wait for the store row, then compare with the quote again.
create or replace function food.orders_store_moved_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  loc extensions.geography;
begin
  select location into loc from food.stores where id = new.store_id for key share;
  if exists (select 1 from food.store_moves m where m.store_id = new.store_id and m.status = 'approved')
     and extensions.st_dwithin(new.pickup, loc, 50) is not true then
    raise exception 'quote_mismatch' using errcode = '22023';
  end if;
  return new;
end;
$$;
revoke all on function food.orders_store_moved_guard() from public, anon, authenticated;
create trigger orders_store_moved_guard before insert on food.orders
  for each row when (new.store_id is not null) execute function food.orders_store_moved_guard();

-- Old and new addresses go when the closed store is erased (D44).
create or replace function food.erase_store_moves()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from food.store_moves where store_id = new.id;
  return null;
end;
$$;
revoke all on function food.erase_store_moves() from public, anon, authenticated;
create trigger stores_erase_moves after update of erased_at on food.stores
  for each row when (new.erased_at is not null and old.erased_at is null)
  execute function food.erase_store_moves();

-- Same as 20261225004000, plus store_moves_pending.
create or replace function core.admin_counts()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(1);
  return jsonb_build_object(
    'partners_pending', (select count(*) from core.account_roles
      where role in ('delivery_rider', 'merchant') and status = 'pending_review'),
    'kyc_pending', (select count(*) from core.kyc_documents where status = 'submitted'),
    'stores_pending', (select count(*) from food.stores where status = 'pending_review'),
    'store_moves_pending', (select count(*) from food.store_moves m join food.stores s on s.id = m.store_id
      where m.status = 'pending' and core.has_role(s.owner_id, 'merchant')),
    'reports_open', (select count(*) from food.message_reports where status = 'open'),
    'orders_active', (select count(*) from food.orders
      where status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up')),
    'orders_late', (select count(*) from food.admin_late_orders()),
    'support_open', (select count(*) from food.support_tickets where status = 'open'),
    'orders_today', (select count(*) from food.orders
      where placed_at >= date_trunc('day', now() at time zone 'Asia/Manila') at time zone 'Asia/Manila'),
    'delivered_today', (select count(*) from food.orders where status = 'delivered'
      and updated_at >= date_trunc('day', now() at time zone 'Asia/Manila') at time zone 'Asia/Manila')
  );
end;
$$;
