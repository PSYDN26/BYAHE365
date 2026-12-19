-- M1 step 5: SMS OTP limits (cost and abuse guard for the Semaphore hook).
-- Limits from "SMS OTP (Semaphore)": same number 1 per 60 s, 5 per hour,
-- 10 per day. The sms-send hook calls core.otp_try_reserve() before it
-- spends Semaphore credits.

create table core.otp_sends (
  id bigint generated always as identity primary key,
  phone text not null check (phone ~ '^\+639[0-9]{9}$'),
  sent_at timestamptz not null default now(),
  provider_message_id text,
  ok boolean
);

create index otp_sends_phone_sent_at_idx on core.otp_sends (phone, sent_at desc);

alter table core.otp_sends enable row level security;
grant select, insert, update on core.otp_sends to service_role;

-- Returns the new row id when a send is allowed, or NULL with a reason.
create or replace function core.otp_try_reserve(p_phone text, out send_id bigint, out reason text)
language plpgsql
set search_path = ''
as $$
declare
  last_minute int;
  last_hour int;
  last_day int;
begin
  -- One sender at a time per number, so two fast taps cannot both pass.
  perform pg_advisory_xact_lock(hashtext('otp:' || p_phone));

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
    insert into core.otp_sends (phone) values (p_phone) returning id into send_id;
  end if;
end;
$$;

revoke all on function core.otp_try_reserve(text) from public, anon, authenticated;
grant execute on function core.otp_try_reserve(text) to service_role;

select cron.schedule(
  'purge-otp-sends',
  '23 3 * * *',
  $$delete from core.otp_sends where sent_at < now() - interval '30 days'$$
);
