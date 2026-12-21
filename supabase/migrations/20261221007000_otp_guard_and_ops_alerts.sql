-- Pre-pilot SMS OTP guards (plan: "SMS OTP (Semaphore)", Limits and Jobs).
--
-- 1. OTP ticket: before the app asks Supabase Auth for a code (sign-up,
--    resend, password reset), it calls the otp-ticket Edge Function. That
--    function checks Cloudflare Turnstile on web and limits per IP and per
--    device (10 per hour each), then writes a ticket. The Send SMS hook only
--    spends Semaphore credits when an unused ticket for the number exists.
--    (The Auth hook payload has no IP address, so the check must happen here.)
-- 2. Whole-app volume: alert at 500 codes per hour, hard stop at 1500 per hour
--    so a bot cannot drain the Semaphore balance.
-- 3. core.ops_alerts: alerts for staff (volume, low Semaphore credit). The
--    ops-watch Edge Function checks the Semaphore balance every hour.

create table core.otp_tickets (
  id bigint generated always as identity primary key,
  phone text not null check (phone ~ '^\+639[0-9]{9}$'),
  ip text not null check (char_length(ip) between 1 and 64),
  device text check (char_length(device) between 8 and 64),
  channel text not null check (channel in ('web', 'app')),
  created_at timestamptz not null default now(),
  used_at timestamptz
);

create index otp_tickets_phone_idx on core.otp_tickets (phone, created_at desc) where used_at is null;
create index otp_tickets_ip_idx on core.otp_tickets (ip, created_at desc);
create index otp_tickets_device_idx on core.otp_tickets (device, created_at desc) where device is not null;

alter table core.otp_tickets enable row level security;
grant select, insert, update, delete on core.otp_tickets to service_role;

create table core.ops_alerts (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('otp_volume', 'otp_global_stop', 'sms_credit_low', 'sms_provider_down')),
  detail jsonb not null default '{}',
  created_at timestamptz not null default now(),
  resolved_at timestamptz,
  resolved_by uuid references auth.users (id)
);

create index ops_alerts_open_idx on core.ops_alerts (kind, created_at desc) where resolved_at is null;

alter table core.ops_alerts enable row level security;
create policy ops_alerts_staff_read on core.ops_alerts for select to authenticated
  using (core.staff_level() >= 2);
grant select on core.ops_alerts to authenticated;
grant all on core.ops_alerts to service_role;

-- One open alert per kind per hour. Also pushes it to managers and up.
create or replace function core.ops_alert_raise(p_kind text, p_detail jsonb default '{}')
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  staff record;
begin
  perform pg_advisory_xact_lock(hashtext('ops_alert:' || p_kind));
  if exists (select 1 from core.ops_alerts where kind = p_kind and resolved_at is null
             and created_at > now() - interval '1 hour') then
    return false;
  end if;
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

create or replace function core.admin_resolve_alert(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  update core.ops_alerts set resolved_at = now(), resolved_by = (select auth.uid())
  where id = p_id and resolved_at is null;
  perform core.audit('ops_alert.resolve', 'ops_alert', p_id::text, '{}');
end;
$$;

revoke all on function core.admin_resolve_alert(bigint) from public, anon;
grant execute on function core.admin_resolve_alert(bigint) to authenticated;

-- Called by the otp-ticket Edge Function (service role) with the caller IP.
create or replace function core.otp_ticket_issue(p_phone text, p_ip text, p_device text, p_channel text,
  out ok boolean, out reason text)
language plpgsql
security definer
set search_path = ''
as $$
begin
  ok := false;
  if p_phone !~ '^\+639[0-9]{9}$' then
    reason := 'bad_phone';
    return;
  end if;
  perform pg_advisory_xact_lock(hashtext('otp_ip:' || p_ip));
  if (select count(*) from core.otp_tickets where ip = p_ip and created_at > now() - interval '1 hour') >= 10 then
    reason := 'ip_limit';
    return;
  end if;
  if p_device is not null and (select count(*) from core.otp_tickets
      where device = p_device and created_at > now() - interval '1 hour') >= 10 then
    reason := 'device_limit';
    return;
  end if;
  insert into core.otp_tickets (phone, ip, device, channel) values (p_phone, p_ip, p_device, p_channel);
  ok := true;
end;
$$;

revoke all on function core.otp_ticket_issue(text, text, text, text) from public, anon, authenticated;
grant execute on function core.otp_ticket_issue(text, text, text, text) to service_role;

-- Same contract as before (send_id or reason), with the ticket and whole-app
-- checks added before the per-number limits.
create or replace function core.otp_try_reserve(p_phone text, out send_id bigint, out reason text)
language plpgsql
set search_path = ''
as $$
declare
  ticket bigint;
  last_minute int;
  last_hour int;
  last_day int;
  app_hour int;
begin
  perform pg_advisory_xact_lock(hashtext('otp:' || p_phone));

  select id into ticket from core.otp_tickets
  where phone = p_phone and used_at is null and created_at > now() - interval '10 minutes'
  order by created_at desc limit 1
  for update skip locked;
  if ticket is null then
    reason := 'no_ticket';
    return;
  end if;

  select count(*) into app_hour from core.otp_sends where sent_at > now() - interval '1 hour';
  if app_hour >= 1500 then
    perform core.ops_alert_raise('otp_global_stop', jsonb_build_object('last_hour', app_hour));
    reason := 'global_limit';
    return;
  elsif app_hour >= 500 then
    perform core.ops_alert_raise('otp_volume', jsonb_build_object('last_hour', app_hour));
  end if;

  select
    count(*) filter (where sent_at > now() - interval '60 seconds'),
    count(*) filter (where sent_at > now() - interval '1 hour'),
    count(*)
  into last_minute, last_hour, last_day
  from core.otp_sends
  where phone = p_phone and sent_at > now() - interval '1 day';

  if last_minute >= 1 then
    reason := 'wait_60_seconds';
  elsif last_hour >= 5 then
    reason := 'hourly_limit';
  elsif last_day >= 10 then
    reason := 'daily_limit';
  else
    update core.otp_tickets set used_at = now() where id = ticket;
    insert into core.otp_sends (phone) values (p_phone) returning id into send_id;
  end if;
end;
$$;

revoke all on function core.otp_try_reserve(text) from public, anon, authenticated;
grant execute on function core.otp_try_reserve(text) to service_role;

create index otp_sends_sent_at_idx on core.otp_sends (sent_at desc);

select cron.schedule('purge-otp-tickets', '29 3 * * *',
  $$delete from core.otp_tickets where created_at < now() - interval '2 days'$$);

-- Cron -> ops-watch every hour (Semaphore balance). Same Vault secrets as notify-send.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_net')
     and exists (select 1 from pg_namespace where nspname = 'vault') then
    perform cron.schedule('ops-watch', '7 * * * *', $job$
      select net.http_post(
        url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/ops-watch',
        headers := jsonb_build_object('Content-Type', 'application/json',
          'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret')),
        body := '{}'::jsonb,
        timeout_milliseconds := 20000)
    $job$);
  end if;
end;
$$;
