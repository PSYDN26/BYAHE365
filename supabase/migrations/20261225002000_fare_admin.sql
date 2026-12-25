-- B365-028 Staff page to change delivery fares (D22 keeps the cheapest-route
-- distance; this only changes the prices). Every change makes a NEW version
-- for that service and turns the old one off, so quotes and orders already
-- made keep the fee and fare_version they were given. Executive level (3)+.

create policy fare_configs_staff_read on core.fare_configs for select to authenticated
  using (core.staff_level() >= 2);

create or replace function core.admin_set_fare(
  p_service core.service_kind,
  p_base_fee_centavos int,
  p_base_distance_m int,
  p_per_km_centavos int,
  p_size_addon_centavos jsonb,
  p_rider_share_bp int,
  p_max_distance_m int,
  p_reason text
)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := core.require_staff(3);
  old core.fare_configs%rowtype;
  next_version int;
  addon jsonb := coalesce(p_size_addon_centavos, '{"small":0,"medium":0,"large":0}'::jsonb);
begin
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  -- Sane limits so a typo cannot make a ₱5,000 delivery.
  if p_base_fee_centavos not between 0 and 50000
     or p_base_distance_m not between 0 and 10000
     or p_per_km_centavos not between 0 and 10000
     or p_rider_share_bp not between 5000 and 10000
     or p_max_distance_m not between 1000 and 60000
     or jsonb_typeof(addon) <> 'object'
     or exists (select 1 from jsonb_each(addon) e
                where e.key not in ('small', 'medium', 'large')
                   or jsonb_typeof(e.value) <> 'number'
                   or (e.value)::text::int not between 0 and 50000) then
    raise exception 'fare_out_of_range' using errcode = '22023';
  end if;

  select * into old from core.fare_configs where service = p_service and is_active;
  select coalesce(max(version), 0) + 1 into next_version from core.fare_configs where service = p_service;

  update core.fare_configs set is_active = false where service = p_service and is_active;
  insert into core.fare_configs (service, version, base_fee_centavos, base_distance_m, per_km_centavos,
    size_addon_centavos, rider_share_bp, max_distance_m, is_active)
  values (p_service, next_version, p_base_fee_centavos, p_base_distance_m, p_per_km_centavos,
    jsonb_build_object('small', coalesce((addon ->> 'small')::int, 0),
                       'medium', coalesce((addon ->> 'medium')::int, 0),
                       'large', coalesce((addon ->> 'large')::int, 0)),
    p_rider_share_bp, p_max_distance_m, true);

  perform core.audit('fare.set', 'fare_config', p_service::text || ':' || next_version,
    jsonb_build_object('reason', btrim(p_reason), 'from_version', old.version,
      'before', case when old.version is null then null else jsonb_build_object(
        'base_fee_centavos', old.base_fee_centavos, 'base_distance_m', old.base_distance_m,
        'per_km_centavos', old.per_km_centavos, 'size_addon_centavos', old.size_addon_centavos,
        'rider_share_bp', old.rider_share_bp, 'max_distance_m', old.max_distance_m) end,
      'after', jsonb_build_object(
        'base_fee_centavos', p_base_fee_centavos, 'base_distance_m', p_base_distance_m,
        'per_km_centavos', p_per_km_centavos, 'size_addon_centavos', addon,
        'rider_share_bp', p_rider_share_bp, 'max_distance_m', p_max_distance_m)));
  return next_version;
end;
$$;
revoke all on function core.admin_set_fare(core.service_kind, int, int, int, jsonb, int, int, text) from public, anon;
grant execute on function core.admin_set_fare(core.service_kind, int, int, int, jsonb, int, int, text) to authenticated;
