-- B365-029 In-app notification list (D7). The push queue already holds every
-- alert per person; people can now read their own past alerts, and unread
-- ones are marked. Only display columns are readable (not send attempts or
-- errors). Kept 30 days instead of 7 so the list is useful.

alter table core.notification_outbox add column read_at timestamptz;
create index notification_outbox_user_idx on core.notification_outbox (user_id, id desc);

create policy notification_outbox_own_read on core.notification_outbox for select to authenticated
  using (user_id = (select auth.uid()));
grant select (id, user_id, title, body, data, channel, created_at, read_at)
  on core.notification_outbox to authenticated;

-- Marks the caller's alerts as read: all of them, or up to p_up_to (an id).
create or replace function core.mark_notifications_read(p_up_to bigint default null)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  if (select auth.uid()) is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  update core.notification_outbox set read_at = now()
  where user_id = (select auth.uid()) and read_at is null
    and (p_up_to is null or id <= p_up_to);
  get diagnostics n = row_count;
  return n;
end;
$$;
revoke all on function core.mark_notifications_read(bigint) from public, anon;
grant execute on function core.mark_notifications_read(bigint) to authenticated;

create or replace function core.unread_notifications()
returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from core.notification_outbox
  where user_id = (select auth.uid()) and read_at is null
    and created_at > now() - interval '30 days'
$$;
revoke all on function core.unread_notifications() from public, anon;
grant execute on function core.unread_notifications() to authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('purge-notifications', '23 3 * * *',
      $c$delete from core.notification_outbox where created_at < now() - interval '30 days'$c$);
  end if;
end;
$$;
