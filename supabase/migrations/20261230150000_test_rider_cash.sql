-- B365-094 QA of the rider cash limit (M-48) without 50 real orders (Sherwin,
-- 2026-12-30). STAGING only, like the wipe (core.wipe_allowed). It puts the QA
-- rider of core.setup_test_accounts PHP 1 under the limit, so the next real
-- cash delivery reaches it. Safe to press again, also after a remittance.
--
-- The amount goes in food.rider_cash_carry, which food.rider_cash_owed already
-- counts: no made-up orders or remittances, and the limit rules stay the same.
create function core.set_test_rider_cash(p_actor uuid)
returns jsonb language plpgsql set search_path = '' as $$
declare
  r uuid;
  lim int;
  was int;
begin
  if not core.wipe_allowed() then
    raise exception 'not_staging' using errcode = '42501';
  end if;
  if not exists (select 1 from core.profiles where id = p_actor and role = 'super_admin' and status = 'active') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  -- Only the saved QA rider, never another account.
  select u.id into r from auth.users u
  where u.phone = ltrim(core.qa_accounts_saved() ->> 'rider', '+') and core.has_role(u.id, 'delivery_rider');
  if r is null then
    raise exception 'no_test_rider' using errcode = 'P0002';
  end if;
  -- The same lock as food.admin_record_remittance.
  perform pg_advisory_xact_lock(hashtext('remit:' || r::text));
  select rider_cash_limit_centavos into lim from core.dispatch_settings;
  was := food.rider_cash_owed(r);
  insert into food.rider_cash_carry as c (rider_id, amount_centavos) values (r, lim - 100 - was)
  on conflict (rider_id) do update set amount_centavos = c.amount_centavos + excluded.amount_centavos;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (p_actor, 'staging.test_rider_cash', 'profile', r::text, jsonb_build_object('before', was, 'after', lim - 100));
  return jsonb_build_object('rider', (select display_name from core.profiles where id = r),
    'owed_centavos', food.rider_cash_owed(r), 'limit_centavos', lim);
end;
$$;

-- Only the owner calls this: the Edge Function's own connection.
revoke all on function core.set_test_rider_cash(uuid) from public, anon, authenticated, service_role;
