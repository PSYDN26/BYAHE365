-- Fixes from the team's QA notes (Dec 28 to 30).

-- ------------------------------------------- B365-106: old alerts step aside
-- Each step of an order sends a new alert with the same data.collapse. The one
-- before it is out of date, so it stops counting as unread. The last step
-- (delivered, declined, cancelled) also closes the other alerts of that order;
-- chat messages stay unread.
create or replace function core.retire_old_alerts()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update core.notification_outbox n set read_at = now()
  where n.user_id = new.user_id and n.id < new.id and n.read_at is null
    and coalesce(n.data ->> 'to_app', '') = coalesce(new.data ->> 'to_app', '')
    and (n.data ->> 'collapse' = new.data ->> 'collapse'
      or (new.data ->> 'final' = 'true' and n.data ->> 'type' = 'order'
        and n.data ->> 'order_id' = new.data ->> 'order_id'));
  return null;
end;
$$;
revoke all on function core.retire_old_alerts() from public, anon, authenticated;
create trigger retire_old_alerts after insert on core.notification_outbox
  for each row when (new.data ? 'collapse') execute function core.retire_old_alerts();

-- The same for alerts sent before this change.
update core.notification_outbox n set read_at = now()
where n.read_at is null and exists (
  select 1 from core.notification_outbox w
  where w.user_id = n.user_id and w.id > n.id
    and coalesce(w.data ->> 'to_app', '') = coalesce(n.data ->> 'to_app', '')
    and (w.data ->> 'collapse' = n.data ->> 'collapse'
      or (w.data ->> 'final' = 'true' and n.data ->> 'type' = 'order'
        and w.data ->> 'order_id' = n.data ->> 'order_id')));

-- ---------------------------------- B365-107: say why a voucher gives nothing
-- A voucher that covers the items, but is not bigger than the store's own
-- discount, used to answer "does not cover the items in your cart".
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
    when 'voucher_not_better' then
      'The store discount on these items is already the same or bigger. Your voucher is not used, so you can keep it.'
    else 'This voucher cannot be used.' end
$$;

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
      refusal := case when exists (
        select 1 from food.promotion_items pi
        join jsonb_array_elements(coalesce(p_items, '[]')) e on (e ->> 'menu_item_id')::uuid = pi.item_id
        where pi.promotion_id = p_voucher) then 'voucher_not_better' else 'voucher_no_items' end;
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

-- --------------------------------- B365-111: who ordered, for the store's list
-- First name and the first letter of the last name only. The full name and the
-- phone number stay with Byahe365.
create or replace function food.short_name(p_name text)
returns text language sql immutable set search_path = '' as $$
  select case when array_length(w, 1) > 1 then w[1] || ' ' || upper(left(w[array_length(w, 1)], 1)) || '.' else w[1] end
  from (select regexp_split_to_array(nullif(btrim(p_name), ''), '\s+') as w) x
$$;
revoke all on function food.short_name(text) from public, anon, authenticated;

create or replace function food.store_customer_names(p_store uuid, p_from timestamptz, p_to timestamptz)
returns table (order_id uuid, customer_name text)
language sql stable security definer set search_path = '' as $$
  select o.id, food.short_name(p.display_name)
  from food.orders o join core.profiles p on p.id = o.customer_id
  where o.store_id = p_store and o.placed_at >= p_from and o.placed_at < p_to
    and exists (select 1 from food.stores s where s.id = p_store and s.owner_id = (select auth.uid()))
    and p.display_name is not null
  order by o.placed_at desc limit 500
$$;
revoke all on function food.store_customer_names(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function food.store_customer_names(uuid, timestamptz, timestamptz) to authenticated;
