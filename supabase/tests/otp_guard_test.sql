-- pgTAP: OTP tickets (IP/device limits), whole-app volume alert and stop, ops alerts.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(22);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f7', '639175557001', '{}');
update core.profiles set role = 'admin_manager' where id = '00000000-0000-0000-0000-0000000000f7';

-- No ticket: no credit is spent.
select is((core.otp_try_reserve('+639171112222')).reason, 'no_ticket', 'hook refuses without a ticket');

select ok((core.otp_ticket_issue('+639171112222', '198.51.100.1', 'device-aaaa', 'web')).ok, 'ticket issued');
select ok((core.otp_try_reserve('+639171112222')).send_id is not null, 'ticket lets one SMS go');
select is((select count(*)::int from core.otp_tickets where used_at is not null), 1, 'ticket is used once');
update core.otp_sends set sent_at = sent_at - interval '2 minutes';
select is((core.otp_try_reserve('+639171112222')).reason, 'no_ticket', 'a used ticket cannot be reused');

-- Per IP: 10 per hour.
select core.otp_ticket_issue('+6391711100' || lpad(g::text, 2, '0'), '198.51.100.2', null, 'app') from generate_series(1, 10) g;
select is((core.otp_ticket_issue('+639171110099', '198.51.100.2', null, 'app')).reason, 'ip_limit', '11th code from one IP refused');
-- Per device: 10 per hour, even from many IPs.
select core.otp_ticket_issue('+6391712200' || lpad(g::text, 2, '0'), '198.51.101.' || g, 'device-bbbb', 'app') from generate_series(1, 10) g;
select is((core.otp_ticket_issue('+639171220099', '198.51.101.99', 'device-bbbb', 'app')).reason, 'device_limit', '11th code from one device refused');
select is((core.otp_ticket_issue('09171112222', '198.51.100.3', null, 'app')).reason, 'bad_phone', 'only +639 numbers');

-- Whole app: 500 per hour raises one alert, 1500 stops sending.
insert into core.otp_sends (phone, sent_at) select '+639179990000', now() - interval '5 minutes' from generate_series(1, 500);
select core.otp_ticket_issue('+639171113333', '198.51.100.4', null, 'app');
select ok((core.otp_try_reserve('+639171113333')).send_id is not null, 'still sends at 500 per hour');
select is((select count(*)::int from core.ops_alerts where kind = 'otp_volume'), 1, 'volume alert raised');
select is((select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000000f7'), 1, 'manager gets a push');
insert into core.otp_sends (phone, sent_at) select '+639179990000', now() - interval '5 minutes' from generate_series(1, 1000);
select core.otp_ticket_issue('+639171114444', '198.51.100.5', null, 'app');
select is((core.otp_try_reserve('+639171114444')).reason, 'global_limit', 'hard stop at 1500 per hour');
select is(core.ops_alert_raise('otp_global_stop'), false, 'one open alert per kind per hour');

-- Low Semaphore credit: told once, not every hour (B365-058).
delete from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000000f7';
select is(core.ops_alert_raise('sms_credit_low', '{"balance": 988}'), true, 'low credit is told');
update core.ops_alerts set created_at = now() - interval '2 hours' where kind = 'sms_credit_low';
select is(core.ops_alert_raise('sms_credit_low', '{"balance": 986}'), false, 'not again two hours later');
update core.ops_alerts set resolved_at = now() where kind = 'sms_credit_low';
select is(core.ops_alert_raise('sms_credit_low', '{"balance": 984}'), false, 'resolving it does not bring it back');
select is(core.ops_alert_raise('sms_credit_low', '{"balance": 494}'), true, 'told again at half the balance');
select is(core.ops_alert_raise('sms_credit_low', '{"balance": 490}'), false, 'then quiet again');
update core.ops_alerts set created_at = created_at - interval '8 days' where kind = 'sms_credit_low';
select is(core.ops_alert_raise('sms_credit_low', '{"balance": 480}'), true, 'reminder after 7 days');
select is((select count(*)::int from core.notification_outbox where user_id = '00000000-0000-0000-0000-0000000000f7'), 3, 'one push per alert told');
select is((select count(*)::int from core.ops_alerts where kind = 'sms_credit_low' and resolved_at is null), 1, 'one open card on the dashboard');
update core.ops_alerts set created_at = now() - interval '2 hours' where kind = 'otp_global_stop';
select is(core.ops_alert_raise('otp_global_stop'), true, 'urgent alerts still repeat after an hour');

select * from finish();
rollback;
