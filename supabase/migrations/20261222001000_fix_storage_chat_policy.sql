-- BUG-001 / BUG-002: every upload to Storage failed with
-- "permission denied for function chat_actor".
-- Postgres checks all INSERT policies on storage.objects, and the chat
-- policy called food.chat_actor(), which authenticated users may not run.
-- So KYC, store photo and chat uploads were all refused.
-- Fix: one SECURITY DEFINER check that users may call, used by the policy.
-- food.chat_actor stays private.

create or replace function food.can_upload_chat_photo(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select food.chat_actor((select auth.uid()), o) is not null
    from food.orders o
    where o.id = food.order_of_path(p_name)
  ), false)
$$;

revoke all on function food.can_upload_chat_photo(text) from public, anon;
grant execute on function food.can_upload_chat_photo(text) to authenticated;

drop policy chat_parties_insert on storage.objects;
create policy chat_parties_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'chat' and food.can_upload_chat_photo(name));
