-- pgTAP: B365-029 people read only their own alerts; unread marking.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(7);

insert into auth.users (id, phone, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000f701', '639175590001', '{}'),
  ('00000000-0000-0000-0000-00000000f702', '639175590002', '{}');
insert into core.notification_outbox (user_id, title, body, data, last_error) values
  ('00000000-0000-0000-0000-00000000f701', 'Order accepted', 'Kusina accepted BY-1', '{"type":"order","order_id":"x"}', 'secret error'),
  ('00000000-0000-0000-0000-00000000f701', 'Rider on the way', 'Your rider picked up BY-1', '{}', null),
  ('00000000-0000-0000-0000-00000000f702', 'New job', 'Someone else', '{}', null);

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f701","role":"authenticated"}';
select is((select count(*)::int from core.notification_outbox), 2, 'a person sees only their own alerts');
select throws_ok($$select last_error from core.notification_outbox$$, '42501', null, 'send errors are not readable');
select is(core.unread_notifications(), 2, 'two unread');
select is(core.mark_notifications_read((select min(id) from core.notification_outbox)), 1, 'mark up to the first');
select is(core.unread_notifications(), 1, 'one unread left');
select is(core.mark_notifications_read(), 1, 'mark all');
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-00000000f702","role":"authenticated"}';
select is(core.unread_notifications(), 1, 'the other person is untouched');

select * from finish();
rollback;
