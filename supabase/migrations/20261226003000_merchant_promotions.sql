-- B365-050 (F-18, D39) MERCHANT PROMOTIONS.
-- A store gives a percentage off chosen items, automatically or with a
-- voucher the customer claims first. The merchant absorbs the discount: it is
-- taken from the base price and lowers only the items total (delivery fee and
-- rider pay do not change). No stacking: one voucher per order, and each item
-- gets only its biggest discount. Every price is worked out here, never in
-- the app. Dates are Manila calendar days, both ends included.

create table food.promotions (
  id uuid primary key default gen_random_uuid(),
  store_id uuid not null references food.stores (id) on delete cascade,
  kind text not null check (kind in ('auto', 'voucher')),
  title text not null check (char_length(title) between 1 and 60),
  code text check (code ~ '^[A-Z0-9]{4,20}$'),
  percent smallint not null check (percent between 1 and 90),
  starts_on date not null,
  ends_on date not null,
  status text not null default 'active' check (status in ('active', 'paused', 'ended')),
  -- Voucher rules (null = no limit). Ignored for auto promotions.
  uses_per_customer smallint check (uses_per_customer between 1 and 100),
  total_uses int check (total_uses between 1 and 1000000),
  claim_limit int check (claim_limit between 1 and 1000000),
  min_spend_centavos int check (min_spend_centavos between 0 and 10000000),
  is_public boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_on >= starts_on),
  check ((kind = 'voucher') = (code is not null))
);
create unique index promotions_store_code_key on food.promotions (store_id, code) where code is not null;
create index promotions_store_idx on food.promotions (store_id, status, ends_on);
create trigger promotions_set_updated_at before update on food.promotions
  for each row execute function core.set_updated_at();

create table food.promotion_items (
  promotion_id uuid not null references food.promotions (id) on delete cascade,
  item_id uuid not null references food.menu_items (id) on delete cascade,
  primary key (promotion_id, item_id)
);
create index promotion_items_item_idx on food.promotion_items (item_id);

create table food.voucher_claims (
  promotion_id uuid not null references food.promotions (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  claimed_at timestamptz not null default now(),
  primary key (promotion_id, user_id)
);

-- One row per order that used a voucher. A use counts unless the order was
-- declined or cancelled (then it is given back).
create table food.voucher_uses (
  order_id uuid primary key references food.orders (id) on delete cascade,
  promotion_id uuid not null references food.promotions (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  used_at timestamptz not null default now()
);
create index voucher_uses_promo_idx on food.voucher_uses (promotion_id, user_id);

alter table food.order_items
  add column list_price_centavos int check (list_price_centavos >= 0),
  add column discount_percent smallint not null default 0 check (discount_percent between 0 and 90),
  add column promotion_id uuid references food.promotions (id) on delete set null;
alter table food.orders
  add column discount_centavos int not null default 0 check (discount_centavos >= 0),
  add column voucher_id uuid references food.promotions (id) on delete set null;

-- Only the functions below touch these tables.
alter table food.promotions enable row level security;
alter table food.promotion_items enable row level security;
alter table food.voucher_claims enable row level security;
alter table food.voucher_uses enable row level security;
revoke all on food.promotions, food.promotion_items, food.voucher_claims, food.voucher_uses
  from public, anon, authenticated;

create or replace function food.manila_today()
returns date language sql stable set search_path = '' as $$
  select (now() at time zone 'Asia/Manila')::date
$$;

create or replace function food.promotion_live(p food.promotions)
returns boolean language sql stable set search_path = '' as $$
  select p.status = 'active' and food.manila_today() between p.starts_on and p.ends_on
$$;

-- Uses that still count (order not declined or cancelled).
create or replace function food.voucher_used(p_promo uuid, p_user uuid default null)
returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from food.voucher_uses u join food.orders o on o.id = u.order_id
  where u.promotion_id = p_promo and (p_user is null or u.user_id = p_user)
    and o.status not in ('declined', 'cancelled')
$$;

-- The biggest discount for one item right now: live auto promotions of the
-- store plus the chosen voucher. Ties go to the auto promotion, so a voucher
-- is only counted as used when it really gave a better price.
create or replace function food.item_discount(p_item uuid, p_store uuid, p_voucher uuid)
returns table (percent smallint, promotion_id uuid, is_voucher boolean)
language sql stable security definer set search_path = '' as $$
  select p.percent, p.id, p.kind = 'voucher'
  from food.promotions p
  join food.promotion_items pi on pi.promotion_id = p.id and pi.item_id = p_item
  where p.store_id = p_store and food.promotion_live(p)
    and (p.kind = 'auto' or p.id = p_voucher)
  order by p.percent desc, (p.kind = 'auto') desc
  limit 1
$$;

create or replace function food.discounted(p_price int, p_percent int)
returns int language sql immutable set search_path = '' as $$
  -- The discount is rounded down, so the store never gives more than it set.
  select p_price - (p_price * coalesce(p_percent, 0)) / 100
$$;

-- Can this customer use this voucher now? Answers null or the refusal code.
-- Locks the promotion row so total_uses cannot be passed by two orders at once.
create or replace function food.voucher_refusal(p_user uuid, p_voucher uuid, p_store uuid, p_lock boolean default false)
returns text language plpgsql security definer set search_path = '' as $$
declare
  p food.promotions;
begin
  if p_lock then
    select * into p from food.promotions where id = p_voucher for update;
  else
    select * into p from food.promotions where id = p_voucher;
  end if;
  if not found or p.kind <> 'voucher' or p.store_id <> p_store then return 'voucher_not_found'; end if;
  if not food.promotion_live(p) then return 'voucher_not_live'; end if;
  if not exists (select 1 from food.voucher_claims c where c.promotion_id = p.id and c.user_id = p_user) then
    return 'voucher_not_claimed';
  end if;
  if p.uses_per_customer is not null and food.voucher_used(p.id, p_user) >= p.uses_per_customer then
    return 'voucher_used_up';
  end if;
  if p.total_uses is not null and food.voucher_used(p.id) >= p.total_uses then
    return 'voucher_sold_out';
  end if;
  return null;
end;
$$;

create or replace function food.voucher_message(p_code text)
returns text language sql immutable set search_path = '' as $$
  select case p_code
    when 'voucher_not_found' then 'This voucher is not for this store.'
    when 'voucher_not_live' then 'This voucher is not active right now.'
    when 'voucher_not_claimed' then 'Claim the voucher first.'
    when 'voucher_used_up' then 'You have already used this voucher.'
    when 'voucher_sold_out' then 'This voucher has run out.'
    when 'voucher_min_spend' then 'Add more items to use this voucher.'
    when 'voucher_no_items' then 'This voucher does not cover the items in your cart.'
    else 'This voucher cannot be used.' end
$$;

-- ---------------------------------------------------------------- customer
-- What the store page shows: live auto promotions and public vouchers.
-- Secret voucher codes are never listed.
create or replace function food.store_promotions(p_store uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'kind', p.kind, 'title', p.title, 'percent', p.percent, 'ends_on', p.ends_on,
      'min_spend_centavos', p.min_spend_centavos,
      'item_ids', (select coalesce(jsonb_agg(pi.item_id), '[]') from food.promotion_items pi where pi.promotion_id = p.id),
      'claimed', auth.uid() is not null and exists (select 1 from food.voucher_claims c
        where c.promotion_id = p.id and c.user_id = auth.uid()))
    order by p.percent desc), '[]')
  from food.promotions p
  join food.stores s on s.id = p.store_id and s.status = 'live'
  where p.store_id = p_store and food.promotion_live(p) and (p.kind = 'auto' or p.is_public)
$$;
grant execute on function food.store_promotions(uuid) to anon, authenticated;

-- Claim a voucher: by its id (shown on the store page) or by typing its code.
create or replace function food.claim_voucher(p_store uuid, p_code text default null, p_voucher uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  p food.promotions;
  code_in text := upper(btrim(coalesce(p_code, '')));
begin
  if me is null or not core.has_role(me, 'customer') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_voucher is not null then
    select * into p from food.promotions where id = p_voucher and store_id = p_store and kind = 'voucher' and is_public
    for update;
  else
    select * into p from food.promotions where store_id = p_store and kind = 'voucher' and code = code_in
    for update;
  end if;
  if not found or not food.promotion_live(p) then
    raise exception 'voucher_not_found' using errcode = '22023';
  end if;
  if exists (select 1 from food.stores s where s.id = p.store_id and s.owner_id = me) then
    raise exception 'own_store' using errcode = '22023';
  end if;
  if exists (select 1 from food.voucher_claims where promotion_id = p.id and user_id = me) then
    return jsonb_build_object('id', p.id, 'title', p.title, 'percent', p.percent, 'already', true);
  end if;
  if p.claim_limit is not null and (select count(*) from food.voucher_claims where promotion_id = p.id) >= p.claim_limit then
    raise exception 'voucher_sold_out' using errcode = '22023';
  end if;
  insert into food.voucher_claims (promotion_id, user_id) values (p.id, me);
  return jsonb_build_object('id', p.id, 'title', p.title, 'percent', p.percent, 'already', false);
end;
$$;
revoke all on function food.claim_voucher(uuid, text, uuid) from public, anon;
grant execute on function food.claim_voucher(uuid, text, uuid) to authenticated;

-- The customer's claimed vouchers for a store, with uses left.
create or replace function food.my_vouchers(p_store uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'title', p.title, 'percent', p.percent, 'ends_on', p.ends_on,
      'min_spend_centavos', p.min_spend_centavos,
      'item_ids', (select coalesce(jsonb_agg(pi.item_id), '[]') from food.promotion_items pi where pi.promotion_id = p.id),
      'uses_left', case when p.uses_per_customer is null then null
                        else greatest(p.uses_per_customer - food.voucher_used(p.id, auth.uid()), 0) end,
      'usable', food.voucher_refusal(auth.uid(), p.id, p_store) is null,
      'reason', food.voucher_refusal(auth.uid(), p.id, p_store))
    order by p.percent desc), '[]')
  from food.voucher_claims c join food.promotions p on p.id = c.promotion_id
  where c.user_id = auth.uid() and p.store_id = p_store and p.status <> 'ended'
$$;
revoke all on function food.my_vouchers(uuid) from public, anon;
grant execute on function food.my_vouchers(uuid) to authenticated;

-- Price a cart the same way place_order does (preview for checkout).
-- p_items: [{menu_item_id, qty}]. Items that are not on the menu are left out.
create or replace function food.price_cart(p_store uuid, p_items jsonb, p_voucher uuid default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  line record;
  d record;
  lines jsonb := '[]';
  list_total int := 0;
  total int := 0;
  voucher_hit boolean := false;
  refusal text;
begin
  if p_voucher is not null then
    refusal := food.voucher_refusal(auth.uid(), p_voucher, p_store);
  end if;
  for line in
    select m.id, m.price_centavos, greatest(least(coalesce((e ->> 'qty')::int, 1), 50), 1) as qty
    from jsonb_array_elements(coalesce(p_items, '[]')) e
    join food.menu_items m on m.id = (e ->> 'menu_item_id')::uuid and m.store_id = p_store
  loop
    select * into d from food.item_discount(line.id, p_store, case when refusal is null then p_voucher end);
    voucher_hit := voucher_hit or coalesce(d.is_voucher, false);
    lines := lines || jsonb_build_object('menu_item_id', line.id, 'qty', line.qty,
      'list_price_centavos', line.price_centavos, 'percent', coalesce(d.percent, 0),
      'unit_price_centavos', food.discounted(line.price_centavos, d.percent));
    list_total := list_total + line.price_centavos * line.qty;
    total := total + food.discounted(line.price_centavos, d.percent) * line.qty;
  end loop;
  if p_voucher is not null and refusal is null then
    if not voucher_hit then
      refusal := 'voucher_no_items';
    elsif coalesce((select min_spend_centavos from food.promotions where id = p_voucher), 0) > list_total then
      refusal := 'voucher_min_spend';
    end if;
    if refusal is not null then
      -- Price again without the voucher.
      return food.price_cart(p_store, p_items, null)
        || jsonb_build_object('voucher_refused', refusal, 'voucher_message', food.voucher_message(refusal));
    end if;
  end if;
  return jsonb_build_object('lines', lines, 'list_total_centavos', list_total, 'items_total_centavos', total,
    'discount_centavos', list_total - total, 'voucher_applied', voucher_hit,
    'voucher_refused', refusal, 'voucher_message', case when refusal is not null then food.voucher_message(refusal) end);
end;
$$;
grant execute on function food.price_cart(uuid, jsonb, uuid) to anon, authenticated;

-- ---------------------------------------------------------------- merchant
create or replace function food.promotion_row(p food.promotions)
returns jsonb language sql stable security definer set search_path = '' as $$
  select to_jsonb(p) || jsonb_build_object(
    'live', food.promotion_live(p),
    'item_ids', (select coalesce(jsonb_agg(pi.item_id), '[]') from food.promotion_items pi where pi.promotion_id = p.id),
    'claims', (select count(*) from food.voucher_claims c where c.promotion_id = p.id),
    'uses', food.voucher_used(p.id))
$$;
revoke all on function food.promotion_row(food.promotions) from public, anon, authenticated;

create or replace function food.my_promotions()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(food.promotion_row(p) order by (p.status = 'ended'), p.starts_on desc, p.created_at desc), '[]')
  from food.promotions p where p.store_id = food.my_store_id()
$$;
revoke all on function food.my_promotions() from public, anon;
grant execute on function food.my_promotions() to authenticated;

-- Add (no id) or change (id) a promotion of the merchant's own store.
-- Kind and code are fixed once made; an ended promotion cannot change.
create or replace function food.save_promotion(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  s uuid := food.my_store_id();
  me uuid := auth.uid();
  cur food.promotions;
  pr food.promotions;
  items uuid[];
  k text := p ->> 'kind';
  c text := nullif(upper(btrim(coalesce(p ->> 'code', ''))), '');
  pct int := (p ->> 'percent')::int;
  d1 date := (p ->> 'starts_on')::date;
  d2 date := (p ->> 'ends_on')::date;
  t text := btrim(coalesce(p ->> 'title', ''));
begin
  if s is null or not core.has_role(me, 'merchant') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select array_agg(distinct x::uuid) into items from jsonb_array_elements_text(coalesce(p -> 'item_ids', '[]')) x;
  if items is null or cardinality(items) = 0 then
    raise exception 'no_items' using errcode = '22023';
  end if;
  if cardinality(items) > 500 or exists (select 1 from unnest(items) i
      where not exists (select 1 from food.menu_items m where m.id = i and m.store_id = s)) then
    raise exception 'bad_items' using errcode = '22023';
  end if;
  if pct is null or pct < 1 or pct > 90 then raise exception 'bad_percent' using errcode = '22023'; end if;
  if d1 is null or d2 is null or d2 < d1 then raise exception 'bad_dates' using errcode = '22023'; end if;
  if char_length(t) < 1 or char_length(t) > 60 then raise exception 'bad_title' using errcode = '22023'; end if;

  if p ? 'id' and nullif(p ->> 'id', '') is not null then
    select * into cur from food.promotions where id = (p ->> 'id')::uuid and store_id = s for update;
    if not found then raise exception 'not_found' using errcode = '22023'; end if;
    if cur.status = 'ended' then raise exception 'ended' using errcode = '22023'; end if;
    if d2 < food.manila_today() then raise exception 'bad_dates' using errcode = '22023'; end if;
    update food.promotions set
      title = t, percent = pct, starts_on = d1, ends_on = d2,
      uses_per_customer = nullif(p ->> 'uses_per_customer', '')::smallint,
      total_uses = nullif(p ->> 'total_uses', '')::int,
      claim_limit = nullif(p ->> 'claim_limit', '')::int,
      min_spend_centavos = nullif(p ->> 'min_spend_centavos', '')::int,
      is_public = coalesce((p ->> 'is_public')::boolean, cur.is_public)
    where id = cur.id returning * into pr;
    delete from food.promotion_items where promotion_id = pr.id and item_id <> all (items);
  else
    if k is null or k not in ('auto', 'voucher') then raise exception 'bad_kind' using errcode = '22023'; end if;
    if k = 'voucher' and (c is null or c !~ '^[A-Z0-9]{4,20}$') then
      raise exception 'bad_code' using errcode = '22023';
    end if;
    if d2 < food.manila_today() then raise exception 'bad_dates' using errcode = '22023'; end if;
    begin
      insert into food.promotions (store_id, kind, title, code, percent, starts_on, ends_on,
        uses_per_customer, total_uses, claim_limit, min_spend_centavos, is_public)
      values (s, k, t, case when k = 'voucher' then c end, pct, d1, d2,
        case when k = 'voucher' then coalesce(nullif(p ->> 'uses_per_customer', '')::smallint, 1) end,
        case when k = 'voucher' then nullif(p ->> 'total_uses', '')::int end,
        case when k = 'voucher' then nullif(p ->> 'claim_limit', '')::int end,
        case when k = 'voucher' then nullif(p ->> 'min_spend_centavos', '')::int end,
        coalesce((p ->> 'is_public')::boolean, true))
      returning * into pr;
    exception when unique_violation then
      raise exception 'code_taken' using errcode = '22023';
    end;
  end if;
  insert into food.promotion_items (promotion_id, item_id)
  select pr.id, i from unnest(items) i on conflict do nothing;
  return food.promotion_row(pr);
end;
$$;
revoke all on function food.save_promotion(jsonb) from public, anon;
grant execute on function food.save_promotion(jsonb) to authenticated;

-- Pause, resume or end. The owner, or staff (manager and up, audited).
create or replace function food.set_promotion_status(p_id uuid, p_status text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  pr food.promotions;
  staff boolean := false;
begin
  if p_status not in ('active', 'paused', 'ended') then raise exception 'bad_status' using errcode = '22023'; end if;
  select * into pr from food.promotions where id = p_id for update;
  if not found then raise exception 'not_found' using errcode = '22023'; end if;
  if pr.store_id is distinct from food.my_store_id() then
    perform core.require_staff(2);
    staff := true;
  end if;
  if pr.status = 'ended' then raise exception 'ended' using errcode = '22023'; end if;
  update food.promotions set status = p_status where id = p_id returning * into pr;
  if staff then
    perform core.audit('promotion.status', 'promotion', p_id::text, jsonb_build_object('status', p_status));
  end if;
  return food.promotion_row(pr);
end;
$$;
revoke all on function food.set_promotion_status(uuid, text) from public, anon;
grant execute on function food.set_promotion_status(uuid, text) to authenticated;

-- Staff list (CSR and up): every promotion, newest first.
create or replace function food.admin_promotions()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform core.require_staff(1);
  return (select coalesce(jsonb_agg(food.promotion_row(p) || jsonb_build_object('store_name', s.name)
      order by p.created_at desc), '[]')
    from food.promotions p join food.stores s on s.id = p.store_id
    where p.status <> 'ended' or p.ends_on > food.manila_today() - 30);
end;
$$;
revoke all on function food.admin_promotions() from public, anon;
grant execute on function food.admin_promotions() to authenticated;

-- ---------------------------------------------------------------- orders
-- place_order (from 20261222014000) now prices items with promotions.
create or replace function food.place_order(p_user_id uuid, p_key uuid, p_request_hash text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  idem core.idempotency_result;
  q core.fee_quotes;
  s food.stores;
  a record;
  o food.orders;
  items_total int := 0;
  line record;
  deposit int := 0;
  first_status food.order_status := 'placed';
  result jsonb;
  item_count int;
  voucher uuid := nullif(p_payload ->> 'voucher_id', '')::uuid;
  refusal text;
  d record;
  list_total int := 0;
  voucher_hit boolean := false;
  unit int;
begin
  idem := core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome = 'in_progress' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Your order is still being placed.'));
  elsif idem.outcome = 'mismatch' then
    return food.result(422, jsonb_build_object('code', 'key_reused', 'message', 'Please try again.'));
  end if;

  -- The person must be an active customer.
  if not core.has_role(p_user_id, 'customer') then
    result := jsonb_build_object('code', 'not_customer', 'message', 'Only customer accounts can order.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  -- Cash on delivery is the only payment (D6). It needs approved KYC
  -- (Free KYC and COD eligibility). Never trust a client flag for this.
  if not core.kyc_approved_for(p_user_id) then
    result := jsonb_build_object('code', 'cod_kyc_required',
      'message', 'Verify your ID to use cash on delivery.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  select * into q from core.fee_quotes
  where id = (p_payload ->> 'quote_id')::uuid and user_id = p_user_id
  for update;
  if not found or q.expires_at <= now() or exists (select 1 from food.orders where quote_id = q.id) then
    -- Say WHICH check failed, so a loop can be traced (Sherwin, Dec 22).
    result := jsonb_build_object('code', 'quote_expired',
      'reason', case when q.id is null then 'quote_not_found'
                     when q.expires_at <= now() then 'quote_too_old'
                     else 'quote_used' end,
      'message', 'The delivery fee changed. Please check the new fee.');
    perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
    return food.result(409, result);
  end if;

  if q.service = 'express' then
    if coalesce(p_payload ->> 'recipient_phone', '') !~ '^\+639[0-9]{9}$'
       or coalesce(p_payload ->> 'payer', '') not in ('sender', 'recipient')
       or char_length(coalesce(p_payload ->> 'dropoff_text', '')) < 3
       or char_length(coalesce(p_payload ->> 'pickup_text', '')) < 3 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please complete the parcel details.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    insert into food.orders (
      service, status, customer_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
      cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note,
      parcel_size, parcel_description, payer, recipient_name, recipient_phone
    ) values (
      'express', 'placed', p_user_id, q.id, q.fee_centavos, q.rider_pay_centavos,
      -- Cash collected by the rider: from the sender at pickup or the recipient at drop-off.
      q.fee_centavos,
      p_payload ->> 'pickup_text', q.pickup, p_payload ->> 'dropoff_text', q.dropoff,
      nullif(p_payload ->> 'dropoff_landmark', ''), nullif(p_payload ->> 'note', ''),
      q.parcel_size, nullif(p_payload ->> 'parcel_description', ''),
      (p_payload ->> 'payer')::food.express_payer, nullif(p_payload ->> 'recipient_name', ''),
      p_payload ->> 'recipient_phone'
    ) returning * into o;
  else
    select * into s from food.stores where id = (p_payload ->> 'store_id')::uuid;
    if not found or not food.store_is_open(s.id) then
      result := jsonb_build_object('code', 'store_closed', 'message', 'This store is closed right now.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    if (s.kind = 'pasalubong') <> (q.service = 'pasalubong') then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please try again.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    select ad.*, b.name as brgy, c.name as city into a
    from core.addresses ad
    join core.psgc b on b.code = ad.barangay_code
    left join core.psgc c on c.code = b.parent_code
    where ad.id = (p_payload ->> 'address_id')::uuid and ad.user_id = p_user_id and ad.location is not null;

    -- The quote must be for THIS store and THIS address (within 50 m).
    if not found
       or extensions.st_dwithin(q.pickup, s.location, 50) is not true
       or extensions.st_dwithin(q.dropoff, a.location, 50) is not true then
      result := jsonb_build_object('code', 'quote_mismatch',
        'reason', case when a.id is null then 'address_not_found'
                       when extensions.st_dwithin(q.pickup, s.location, 50) is not true then 'store_moved'
                       else 'address_moved' end,
        'pickup_off_m', round(extensions.st_distance(q.pickup, s.location)),
        'dropoff_off_m', case when a.id is not null then round(extensions.st_distance(q.dropoff, a.location)) end,
        'message', 'The delivery fee changed. Please check the new fee.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;

    select count(*) into item_count from jsonb_array_elements(coalesce(p_payload -> 'items', '[]'::jsonb));
    if item_count = 0 or item_count > 50 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Your cart is empty.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    -- Voucher (B365-050): must be claimed, live and within its rules.
    if voucher is not null then
      refusal := food.voucher_refusal(p_user_id, voucher, s.id, true);
      if refusal is not null then
        result := jsonb_build_object('code', refusal, 'message', food.voucher_message(refusal));
        perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
        return food.result(409, result);
      end if;
    end if;

    insert into food.orders (
      service, status, customer_id, store_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
      cash_due_centavos, if_missing, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note
    ) values (
      q.service, 'placed', p_user_id, s.id, q.id, q.fee_centavos, q.rider_pay_centavos,
      0, coalesce((p_payload ->> 'if_missing')::food.if_missing, 'remove'),
      s.name || ', ' || s.street, q.pickup,
      a.street || ', ' || a.brgy || coalesce(', ' || a.city, ''), q.dropoff, a.landmark,
      nullif(p_payload ->> 'note', '')
    ) returning * into o;

    -- Prices come from the menu, never from the app.
    for line in
      select m.id, m.name, m.price_centavos, m.is_available, (e ->> 'qty')::int as qty
      from jsonb_array_elements(p_payload -> 'items') e
      left join food.menu_items m on m.id = (e ->> 'menu_item_id')::uuid and m.store_id = s.id
    loop
      if line.id is null or not line.is_available or line.qty is null or line.qty < 1 or line.qty > 50 then
        raise exception 'item_unavailable' using errcode = 'P0001';
      end if;
      -- Biggest discount that applies (auto or the voucher), no stacking.
      select * into d from food.item_discount(line.id, s.id, voucher);
      unit := food.discounted(line.price_centavos, d.percent);
      voucher_hit := voucher_hit or coalesce(d.is_voucher, false);
      insert into food.order_items (order_id, menu_item_id, name, unit_price_centavos, qty,
        list_price_centavos, discount_percent, promotion_id)
      values (o.id, line.id, line.name, unit, line.qty, line.price_centavos, coalesce(d.percent, 0), d.promotion_id);
      items_total := items_total + unit * line.qty;
      list_total := list_total + line.price_centavos * line.qty;
    end loop;

    if voucher is not null then
      if not voucher_hit then
        raise exception 'voucher_no_items' using errcode = 'P0001';
      elsif coalesce((select min_spend_centavos from food.promotions where id = voucher), 0) > list_total then
        raise exception 'voucher_min_spend' using errcode = 'P0001';
      end if;
      insert into food.voucher_uses (order_id, promotion_id, user_id) values (o.id, voucher, p_user_id);
    end if;

    -- Large-order deposit (D27): based on the (discounted) items total.
    if s.deposit_threshold_centavos is not null and items_total >= s.deposit_threshold_centavos then
      deposit := case s.deposit_kind
        when 'percent' then (items_total * s.deposit_value + 99) / 100
        else least(s.deposit_value, items_total) end;
      first_status := 'awaiting_deposit';
    end if;

    update food.orders set
      items_total_centavos = items_total,
      discount_centavos = list_total - items_total,
      voucher_id = case when voucher_hit then voucher end,
      deposit_centavos = deposit,
      cash_due_centavos = items_total + delivery_fee_centavos - deposit,
      status = first_status
    where id = o.id
    returning * into o;
  end if;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor)
  values (o.id, null, o.status, p_user_id, 'customer');

  result := jsonb_build_object('order_id', o.id, 'code', o.code, 'status', o.status,
    'cash_due_centavos', o.cash_due_centavos, 'deposit_centavos', o.deposit_centavos,
    'discount_centavos', o.discount_centavos);
  perform core.idempotency_finish(p_user_id, p_key, 201::smallint, result);
  return food.result(201, result);
exception
  when raise_exception then
    if sqlerrm in ('voucher_no_items', 'voucher_min_spend') then
      result := jsonb_build_object('code', sqlerrm, 'message', food.voucher_message(sqlerrm));
      perform core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    if sqlerrm = 'item_unavailable' then
      -- The whole transaction (order rows) rolls back; record the answer in a new key row.
      result := jsonb_build_object('code', 'item_unavailable', 'message', 'An item in your cart is no longer available.');
      perform core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    raise;
end;
$$;
