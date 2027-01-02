-- B365-032 Merchant modes (D30): one account, each device picks POS,
-- front-of-house (FOH) or one-phone mode, and only one device holds each
-- mode. Modes are work layouts, not a security line: the merchant account
-- still decides what can be done, so a device id is only a label here.

create table food.store_devices (
  store_id uuid not null references food.stores (id) on delete cascade,
  mode text not null check (mode in ('pos', 'foh', 'one_phone')),
  device_id uuid not null,
  label text not null check (char_length(label) between 1 and 40),
  claimed_at timestamptz not null default now(),
  seen_at timestamptz not null default now(),
  primary key (store_id, mode),
  unique (store_id, device_id)
);
alter table food.store_devices enable row level security;
create policy store_devices_owner_read on food.store_devices for select to authenticated
  using (exists (select 1 from food.stores s where s.id = store_id and s.owner_id = (select auth.uid())));
grant select on food.store_devices to authenticated;
grant all on food.store_devices to service_role;

create or replace function food.my_store_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from food.stores where owner_id = auth.uid() order by created_at limit 1
$$;
revoke all on function food.my_store_id() from public, anon, authenticated;

-- Claim a mode for this device. When another device holds it, answer with
-- who holds it unless p_take_over is true (the merchant chose to move it).
create or replace function food.claim_store_mode(p_mode text, p_device uuid, p_label text, p_take_over boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s uuid := food.my_store_id();
  held food.store_devices;
  moved boolean := false;
  lbl text := left(coalesce(nullif(btrim(p_label), ''), 'This device'), 40);
begin
  if s is null then
    raise exception 'no_store' using errcode = '22023';
  end if;
  if p_mode is null or p_mode not in ('pos', 'foh', 'one_phone') or p_device is null then
    raise exception 'bad_mode' using errcode = '22023';
  end if;
  select * into held from food.store_devices where store_id = s and mode = p_mode for update;
  if found and held.device_id <> p_device and not coalesce(p_take_over, false) then
    return jsonb_build_object('ok', false, 'code', 'mode_taken', 'label', held.label, 'seen_at', held.seen_at);
  end if;
  moved := found and held.device_id <> p_device;
  delete from food.store_devices where store_id = s and (device_id = p_device or mode = p_mode);
  begin
    insert into food.store_devices (store_id, mode, device_id, label) values (s, p_mode, p_device, lbl);
  exception when unique_violation then
    -- Another device claimed it at the same moment.
    return jsonb_build_object('ok', false, 'code', 'mode_taken', 'label', 'another device', 'seen_at', now());
  end;
  if moved then
    perform core.audit('store.mode_take_over', 'store', s::text,
      jsonb_build_object('mode', p_mode, 'from', held.label, 'to', lbl));
  end if;
  return jsonb_build_object('ok', true, 'mode', p_mode);
end;
$$;
revoke all on function food.claim_store_mode(text, uuid, text, boolean) from public, anon;
grant execute on function food.claim_store_mode(text, uuid, text, boolean) to authenticated;

-- Called every minute: the mode this device still holds, or null when
-- another device took it over (or it was released).
create or replace function food.store_mode_heartbeat(p_device uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
  m text;
begin
  update food.store_devices set seen_at = now()
  where store_id = food.my_store_id() and device_id = p_device
  returning mode into m;
  return m;
end;
$$;
revoke all on function food.store_mode_heartbeat(uuid) from public, anon;
grant execute on function food.store_mode_heartbeat(uuid) to authenticated;

create or replace function food.release_store_mode(p_device uuid)
returns void language sql security definer set search_path = '' as $$
  delete from food.store_devices where store_id = food.my_store_id() and device_id = p_device
$$;
revoke all on function food.release_store_mode(uuid) from public, anon;
grant execute on function food.release_store_mode(uuid) to authenticated;
