-- Account deletion that works for people who have orders (Dec 24).
--
-- Before: account-delete hard-deleted the auth user. Orders, stores, chat,
-- reports and rider locations point at auth.users WITHOUT cascade, so the
-- delete failed for anyone who had ever ordered, delivered or sold. Saved
-- addresses and ID photos were also left behind.
--
-- Now core.delete_account:
--   * refuses while the person has an open order (as customer, rider or store);
--   * removes personal data: name, number, addresses, device tokens, fee
--     quotes, saved roles; pauses their store; sets the rider offline;
--   * ID documents: customer-only accounts lose them now. Partners (rider or
--     merchant, ever) keep them 1 year (Privacy Policy section 5), marked with
--     purge_after for a later sweep;
--   * returns the storage paths of ID photos to remove now.
-- The Edge Function then removes those files and SOFT-deletes the auth user
-- (GoTrue keeps the row so order history stays valid; the number and email
-- are cleared and the person can no longer sign in).

alter table core.kyc_documents add column if not exists purge_after timestamptz;
comment on column core.kyc_documents.purge_after is
  'Set when the account is deleted: partner ID documents are kept until then (Privacy Policy section 5).';

drop function if exists core.delete_account(uuid);
create function core.delete_account(p_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  partner boolean;
  paths text[];
begin
  if exists (
    select 1 from food.orders o
    where o.status in ('awaiting_deposit', 'placed', 'accepted', 'preparing', 'ready', 'picked_up')
      and (o.customer_id = p_user_id or o.rider_id = p_user_id
           or o.store_id in (select s.id from food.stores s where s.owner_id = p_user_id))
  ) then
    return jsonb_build_object('ok', false, 'code', 'open_orders');
  end if;

  partner := exists (select 1 from core.account_roles r
                     where r.user_id = p_user_id and r.role in ('delivery_rider', 'merchant'))
          or exists (select 1 from core.profiles p
                     where p.id = p_user_id and p.role in ('delivery_rider', 'merchant'))
          or exists (select 1 from food.stores s where s.owner_id = p_user_id);

  if partner then
    update core.kyc_documents set purge_after = now() + interval '1 year'
    where user_id = p_user_id and purge_after is null;
    paths := '{}';
  else
    select coalesce(array_agg(d.storage_path), '{}') into paths
    from core.kyc_documents d where d.user_id = p_user_id;
    delete from core.kyc_documents where user_id = p_user_id;
  end if;

  delete from core.addresses where user_id = p_user_id;
  delete from core.device_tokens where user_id = p_user_id;
  delete from core.fee_quotes q where q.user_id = p_user_id
    and not exists (select 1 from food.orders o where o.quote_id = q.id);
  update food.rider_presence set online = false where rider_id = p_user_id;
  update food.stores set status = 'paused', accepting_orders = false where owner_id = p_user_id;
  delete from core.account_roles where user_id = p_user_id;
  update core.profiles
  set status = 'deleted', display_name = null, phone = null
  where id = p_user_id;

  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (p_user_id, 'account.delete', 'profile', p_user_id::text,
    jsonb_build_object('partner', partner, 'id_photos_removed', cardinality(paths)));

  return jsonb_build_object('ok', true, 'kyc_paths', to_jsonb(paths));
end;
$$;
revoke all on function core.delete_account(uuid) from public, anon, authenticated;
grant execute on function core.delete_account(uuid) to service_role;

-- A scheduled sweep (files first, then rows) past purge_after is still to
-- build: it needs the cron secret set up (AGENTS.md next steps).
