-- B365-058: the low Semaphore credit alert came every hour (13 in 21 hours on
-- staging), also right after staff resolved it, because only OPEN alerts from
-- the last hour stopped a new one and ops-watch checks every hour.
--
-- 1. Low credit is told once, then again only when the balance is half (or less)
--    of the last one told, or after 7 days. Resolving it does not bring it back.
-- 2. A new alert closes older open ones of its kind, so the dashboard shows one
--    card per problem. The other kinds keep their one-per-hour rule: they mean
--    codes are not arriving or somebody is abusing them.

create or replace function core.ops_alert_raise(p_kind text, p_detail jsonb default '{}')
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  staff record;
  told_balance numeric;
begin
  perform pg_advisory_xact_lock(hashtext('ops_alert:' || p_kind));
  if p_kind = 'sms_credit_low' then
    select (detail ->> 'balance')::numeric into told_balance from core.ops_alerts
    where kind = p_kind and created_at > now() - interval '7 days'
    order by created_at desc, id desc limit 1;
    if found and coalesce((p_detail ->> 'balance')::numeric > told_balance / 2, true) then
      return false;
    end if;
  elsif exists (select 1 from core.ops_alerts where kind = p_kind and resolved_at is null
             and created_at > now() - interval '1 hour') then
    return false;
  end if;
  -- resolved_by stays empty: replaced by the newer alert, not by a person.
  update core.ops_alerts set resolved_at = now() where kind = p_kind and resolved_at is null;
  insert into core.ops_alerts (kind, detail) values (p_kind, coalesce(p_detail, '{}'));
  for staff in select id from core.profiles
               where role in ('admin_manager', 'admin_executive', 'super_admin') and status = 'active' loop
    perform core.notify(staff.id, 'Byahe365 system alert',
      case p_kind
        when 'otp_volume' then 'Many SMS codes in the last hour. Check for abuse.'
        when 'otp_global_stop' then 'SMS codes are paused: hourly safety limit reached.'
        when 'sms_credit_low' then 'Semaphore credit is low. Please top up.'
        else 'SMS provider problem. Codes may not arrive.' end,
      jsonb_build_object('type', 'ops_alert', 'kind', p_kind), 'alert');
  end loop;
  return true;
end;
$$;

revoke all on function core.ops_alert_raise(text, jsonb) from public, anon, authenticated;
grant execute on function core.ops_alert_raise(text, jsonb) to service_role;
