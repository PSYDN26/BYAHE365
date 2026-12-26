-- D27: merchant deposit QR (GCash/Maya/bank QR picture + account name).
-- * The merchant uploads it; staff (level 2+) approve or reject it.
-- * A new picture or a new account name goes back to "pending".
-- * Customers see it only when approved, and only for their own order that
--   is waiting for a deposit at that store. Private bucket, signed URLs.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('deposit-qr', 'deposit-qr', false, 2097152, array['image/webp', 'image/jpeg'])
on conflict (id) do nothing;

create type food.qr_status as enum ('pending', 'approved', 'rejected');

create table food.deposit_qrs (
  store_id uuid primary key references food.stores (id) on delete cascade,
  photo_path text not null,
  account_name text not null check (char_length(account_name) between 2 and 80),
  status food.qr_status not null default 'pending',
  review_note text check (char_length(review_note) <= 200),
  submitted_at timestamptz not null default now(),
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz
);

alter table food.deposit_qrs enable row level security;
-- Owner reads own row; staff read all. Writes only through the functions.
create policy deposit_qrs_owner_read on food.deposit_qrs for select to authenticated
  using (food.owns_store(store_id));
create policy deposit_qrs_staff_read on food.deposit_qrs for select to authenticated
  using (core.staff_level() >= 2);
grant select on food.deposit_qrs to authenticated;
grant all on food.deposit_qrs to service_role;

-- Path rule: <store_id>/qr-<anything>.(webp|jpg)
create or replace function food.store_of_qr_path(p_name text)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select case
    when p_name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/qr-[A-Za-z0-9_-]{1,64}\.(webp|jpg)$'
      then split_part(p_name, '/', 1)::uuid
  end
$$;

grant execute on function food.store_of_qr_path(text) to authenticated, service_role;

-- Who may read a QR picture.
create or replace function food.can_read_deposit_qr(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select food.owns_store(q.store_id)
      or core.staff_level() >= 2
      or (q.status = 'approved' and exists (
        select 1 from food.orders o
        where o.store_id = q.store_id
          and o.customer_id = (select auth.uid())
          and o.status = 'awaiting_deposit'))
    from food.deposit_qrs q
    where q.store_id = food.store_of_qr_path(p_name) and q.photo_path = p_name
  ), false)
$$;

-- Must be executable by every signed-in user: Postgres checks all storage
-- policies, and a missing grant breaks uploads to every bucket (BUG-001).
revoke all on function food.can_read_deposit_qr(text) from public, anon;
grant execute on function food.can_read_deposit_qr(text) to authenticated;

create or replace function food.can_upload_deposit_qr(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(food.owns_store(food.store_of_qr_path(p_name)), false)
$$;

revoke all on function food.can_upload_deposit_qr(text) from public, anon;
grant execute on function food.can_upload_deposit_qr(text) to authenticated;

create policy deposit_qr_owner_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'deposit-qr' and food.can_upload_deposit_qr(name));
create policy deposit_qr_read on storage.objects for select to authenticated
  using (bucket_id = 'deposit-qr' and (food.can_upload_deposit_qr(name) or food.can_read_deposit_qr(name)));

-- Merchant: set or replace the QR. Always goes back to pending.
create or replace function food.submit_deposit_qr(p_store_id uuid, p_photo_path text, p_account_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  clean text := trim(coalesce(p_account_name, ''));
begin
  if not food.owns_store(p_store_id) then
    raise exception 'not_owner' using errcode = '42501';
  end if;
  if food.store_of_qr_path(p_photo_path) is distinct from p_store_id
     or not exists (select 1 from storage.objects where bucket_id = 'deposit-qr' and name = p_photo_path) then
    raise exception 'bad_photo' using errcode = '22023';
  end if;
  if length(clean) not between 2 and 80 then
    raise exception 'bad_name' using errcode = '22023';
  end if;
  insert into food.deposit_qrs (store_id, photo_path, account_name)
  values (p_store_id, p_photo_path, clean)
  on conflict (store_id) do update
    set photo_path = excluded.photo_path, account_name = excluded.account_name,
        status = 'pending', review_note = null, submitted_at = now(),
        reviewed_by = null, reviewed_at = null;
end;
$$;

revoke all on function food.submit_deposit_qr(uuid, text, text) from public, anon;
grant execute on function food.submit_deposit_qr(uuid, text, text) to authenticated;

-- Staff: approve or reject (a reason is needed to reject). Audited.
create or replace function food.admin_review_deposit_qr(p_store_id uuid, p_approve boolean, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_staff(2);
  if not p_approve and length(trim(coalesce(p_note, ''))) < 3 then
    raise exception 'note_needed' using errcode = '23514';
  end if;
  update food.deposit_qrs
  set status = case when p_approve then 'approved'::food.qr_status else 'rejected'::food.qr_status end,
      review_note = nullif(trim(coalesce(p_note, '')), ''),
      reviewed_by = (select auth.uid()), reviewed_at = now()
  where store_id = p_store_id;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  perform core.audit(case when p_approve then 'deposit_qr.approve' else 'deposit_qr.reject' end,
    'store', p_store_id::text, jsonb_build_object('note', p_note));
end;
$$;

revoke all on function food.admin_review_deposit_qr(uuid, boolean, text) from public, anon;
grant execute on function food.admin_review_deposit_qr(uuid, boolean, text) to authenticated;

-- Customer: the approved QR for my order that waits for a deposit.
create or replace function food.deposit_qr_for_order(p_order_id uuid)
returns table (account_name text, photo_path text)
language sql
stable
security definer
set search_path = ''
as $$
  select q.account_name, q.photo_path
  from food.orders o
  join food.deposit_qrs q on q.store_id = o.store_id and q.status = 'approved'
  where o.id = p_order_id
    and o.customer_id = (select auth.uid())
    and o.status = 'awaiting_deposit'
$$;

revoke all on function food.deposit_qr_for_order(uuid) from public, anon;
grant execute on function food.deposit_qr_for_order(uuid) to authenticated;
