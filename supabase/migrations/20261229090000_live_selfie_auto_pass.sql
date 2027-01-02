-- B365-081 (Sherwin, 2026-12-29, D55): a normal live selfie, and cash on
-- delivery for customers without waiting for staff.
--
--  * The selfie has no ID in the hand. The phone guides the person (oval,
--    move closer, turn the head, soft color changes) and saves the pictures as
--    ONE file. The results are in the hints of the selfie, under 'live'.
--  * Customer: when the ID checks and the live steps all pass, cash orders turn
--    on at once, with a limit on the order value and on open orders. The papers
--    stay in Identity reviews. Staff approval removes the limit; sending a
--    paper back ends the pass.
--  * The phone reports these results, and a changed app can fake them. That is
--    why there is a limit, and why staff still look. Riders and stores always
--    wait for staff.
--  * Never by itself: a banned number, an ID that is on another account or on a
--    banned one, a person with a paper that staff sent back, a number that made
--    or deleted accounts again and again (a setting).
--  * Staff need the video call or meeting for riders and doubtful selfies only.

create or replace function kyc_private.notice_ok(v text)
returns boolean language sql immutable set search_path = '' as $$
  select v in ('kyc-v1', 'kyc-v2', 'kyc-v3')
$$;
alter table core.kyc_documents drop constraint kyc_documents_notice_version_check;
alter table core.kyc_documents add constraint kyc_documents_notice_version_check
  check (notice_version is null or notice_version in ('kyc-v1', 'kyc-v2', 'kyc-v3'));
drop policy kyc_owner_insert on core.kyc_documents;
create policy kyc_owner_insert on core.kyc_documents for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'submitted' and reviewer_id is null and reviewed_at is null
    and notice_version in ('kyc-v1', 'kyc-v2', 'kyc-v3')
    and storage_path like (user_id::text || '/' || doc_type::text || '-%')
    and doc_type = any (kyc_private.my_kyc_doc_types())
    and exists (select 1 from storage.objects o
      where o.bucket_id = 'kyc' and o.name = kyc_documents.storage_path));

-- ---------------------------------------------------------------- settings
create table core.kyc_auto_settings (
  id boolean primary key default true check (id),
  enabled boolean not null default true,
  -- Items and fees together, while staff did not check the ID yet.
  max_order_centavos int not null default 50000 check (max_order_centavos between 10000 and 1000000),
  max_open_orders smallint not null default 1 check (max_open_orders between 1 and 10),
  -- A number with a second account or a second account deletion waits for
  -- staff (core.number_events, B365-079).
  hold_repeat_numbers boolean not null default true,
  updated_at timestamptz not null default now()
);
insert into core.kyc_auto_settings default values;
alter table core.kyc_auto_settings enable row level security;
create policy kyc_auto_settings_read on core.kyc_auto_settings for select to authenticated using (true);
revoke all on core.kyc_auto_settings from public, anon, authenticated;
grant select on core.kyc_auto_settings to authenticated;
grant all on core.kyc_auto_settings to service_role;

-- Executives and up. Turning it off also stops the passes given before.
create function core.admin_save_kyc_auto(p_enabled boolean, p_max_order_centavos int, p_max_open_orders int,
  p_hold_repeat_numbers boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  before jsonb;
begin
  perform core.require_staff(3);
  if p_enabled is null or p_max_order_centavos is null or p_max_open_orders is null
     or p_hold_repeat_numbers is null
     or p_max_order_centavos not between 10000 and 1000000 or p_max_open_orders not between 1 and 10 then
    raise exception 'bad_settings' using errcode = '22023';
  end if;
  select to_jsonb(s) - 'id' - 'updated_at' into before from core.kyc_auto_settings s;
  update core.kyc_auto_settings set enabled = p_enabled, max_order_centavos = p_max_order_centavos,
    max_open_orders = p_max_open_orders, hold_repeat_numbers = p_hold_repeat_numbers, updated_at = now() where id;
  perform core.audit('kyc.auto_settings', 'kyc_auto_settings', 'singleton', jsonb_build_object('before', before,
    'after', jsonb_build_object('enabled', p_enabled, 'max_order_centavos', p_max_order_centavos,
      'max_open_orders', p_max_open_orders, 'hold_repeat_numbers', p_hold_repeat_numbers)));
end;
$$;
revoke all on function core.admin_save_kyc_auto(boolean, int, int, boolean) from public, anon;
grant execute on function core.admin_save_kyc_auto(boolean, int, int, boolean) to authenticated;

-- ---------------------------------------------------------------- the pass
create table kyc_private.auto_passes (
  user_id uuid primary key references auth.users (id) on delete cascade,
  id_doc uuid not null references core.kyc_documents (id) on delete cascade,
  selfie_doc uuid not null references core.kyc_documents (id) on delete cascade,
  passed_at timestamptz not null default now()
);
alter table kyc_private.auto_passes enable row level security;
revoke all on kyc_private.auto_passes from public, anon, authenticated;

-- Which live steps of this selfie were done.
create function kyc_private.live_step(p_doc uuid, p_step text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select c.hints -> 'live' -> p_step = 'true'::jsonb
    from kyc_private.doc_checks c where c.doc_id = p_doc), false)
$$;
revoke all on function kyc_private.live_step(uuid, text) from public, anon, authenticated;

-- An ID number that another account sent, or that belongs to a banned person.
create function kyc_private.id_is_clean(p_doc uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from kyc_private.doc_checks c
    where c.doc_id = p_doc and c.id_hash is not null
      and not exists (select 1 from kyc_private.doc_checks o where o.id_hash = c.id_hash and o.user_id <> c.user_id)
      and not exists (select 1 from core.banned_keys b where b.key_hash = c.id_hash and b.purge_after > now()))
$$;
revoke all on function kyc_private.id_is_clean(uuid) from public, anon, authenticated;

-- The same rule as the orange mark that staff see.
create function kyc_private.number_repeats(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select count(*) filter (where e.kind = 'made') >= 2
    or count(*) filter (where e.kind = 'deleted' and e.scope = 'account') >= 2
  from core.profiles p join core.number_events e on e.phone_hash = core.ban_key('phone', p.phone)
  where p.id = p_user
$$;
revoke all on function kyc_private.number_repeats(uuid) from public, anon, authenticated;

create function kyc_private.try_auto_pass(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  gov core.kyc_documents;
  selfie core.kyc_documents;
  g jsonb;
  s jsonb;
begin
  if not (select enabled from core.kyc_auto_settings) or not core.has_role(p_user, 'customer')
     or core.kyc_approved_for(p_user, 'customer') then
    return;
  end if;
  select * into gov from kyc_private.latest_evidence(p_user, 'customer') d where d.doc_type = 'government_id';
  select * into selfie from kyc_private.latest_evidence(p_user, 'customer') d where d.doc_type = 'selfie';
  -- The notice that explains the automatic pass must be the one they accepted.
  if gov.id is null or selfie.id is null
     or gov.status = 'rejected' or selfie.status = 'rejected'
     or gov.notice_version is distinct from 'kyc-v3' or selfie.notice_version is distinct from 'kyc-v3' then
    return;
  end if;
  -- Staff sent a paper back before, or a ban of any kind: a person looks first.
  if exists (select 1 from core.kyc_documents d where d.user_id = p_user and d.status = 'rejected')
     or exists (select 1 from core.profiles p cross join unnest(array['account', 'delivery_rider', 'merchant']) x(scope)
       where p.id = p_user and core.is_banned(p.id, p.phone, x.scope))
     or not kyc_private.id_is_clean(gov.id)
     or ((select hold_repeat_numbers from core.kyc_auto_settings) and kyc_private.number_repeats(p_user)) then
    return;
  end if;
  select c.hints into g from kyc_private.doc_checks c where c.doc_id = gov.id;
  select c.hints into s from kyc_private.doc_checks c where c.doc_id = selfie.id;
  if g @> '{"sharp":true,"bright":true,"face":true,"name":"match","adult":true}'
     -- An ID without an expiry date has no 'expired' result.
     and g -> 'expired' is distinct from 'true'::jsonb
     and s @> '{"face":true,"live":{"oval":true,"closer":true,"turn":true,"colors":true}}' then
    insert into kyc_private.auto_passes (user_id, id_doc, selfie_doc) values (p_user, gov.id, selfie.id)
    on conflict (user_id) do update set id_doc = excluded.id_doc, selfie_doc = excluded.selfie_doc, passed_at = now();
    perform core.audit('kyc.auto_pass', 'profile', p_user::text,
      jsonb_build_object('evidence', jsonb_build_array(gov.id, selfie.id)));
  end if;
end;
$$;
revoke all on function kyc_private.try_auto_pass(uuid) from public, anon, authenticated;

-- 'full' = staff approved. 'limited' = automatic pass that still holds.
create function core.cod_level(p_user uuid)
returns text language sql stable security definer set search_path = '' as $$
  select case
    when p_user is null or not core.has_role(p_user, 'customer') then 'none'
    when core.kyc_approved_for(p_user, 'customer') then 'full'
    when (select enabled from core.kyc_auto_settings)
      and exists (select 1 from kyc_private.auto_passes a
        where a.user_id = p_user and kyc_private.id_is_clean(a.id_doc)
          -- Still the newest papers, and none was sent back.
          and (select count(*) = 2 from kyc_private.latest_evidence(p_user, 'customer') d
            where d.id in (a.id_doc, a.selfie_doc) and d.status in ('submitted', 'approved')))
      and not exists (select 1 from core.profiles p where p.id = p_user and core.is_banned(p.id, p.phone, 'account'))
      then 'limited'
    else 'none' end
$$;
revoke all on function core.cod_level(uuid) from public, anon, authenticated;
grant execute on function core.cod_level(uuid) to service_role;

create or replace function kyc_private.my_cod_eligible()
returns boolean language sql stable security definer set search_path = '' as $$
  select core.cod_level((select auth.uid())) <> 'none'
$$;

create or replace function core.assert_cod_eligible(p_customer uuid)
returns void language plpgsql set search_path = '' as $$
begin
  if core.cod_level(p_customer) = 'none' then
    raise exception 'cod_kyc_required' using errcode = '42501';
  end if;
end
$$;

-- For the app: the level, and the limits while it is 'limited'.
create function core.my_cod_status()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('level', l.level)
    || case when l.level = 'limited' then jsonb_build_object('max_order_centavos', s.max_order_centavos,
      'max_open_orders', s.max_open_orders) else '{}'::jsonb end
  from (select core.cod_level((select auth.uid())) as level) l, core.kyc_auto_settings s
$$;
revoke all on function core.my_cod_status() from public, anon;
grant execute on function core.my_cod_status() to authenticated;

-- ---------------------------------------------------------------- video check
-- Selfies that a reviewer confirmed in a video call or in person.
create table kyc_private.live_checks (
  doc_id uuid primary key references core.kyc_documents (id) on delete cascade,
  checked_by uuid references auth.users (id) on delete set null,
  checked_at timestamptz not null default now()
);
alter table kyc_private.live_checks enable row level security;
revoke all on kyc_private.live_checks from public, anon, authenticated;
-- Until today every approved selfie needed this check.
insert into kyc_private.live_checks (doc_id, checked_by, checked_at)
select id, reviewer_id, reviewed_at from core.kyc_documents
where doc_type = 'selfie' and status = 'approved' and reviewer_id is not null and reviewed_at is not null;

-- rider: the person applies as a rider and nobody met them yet for this selfie.
-- doubtful: the new selfie has no complete live steps.
create function kyc_private.live_need(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'rider', not met and 'delivery_rider' in (select r.role from kyc_private.ready_roles(p_user) r(role)),
    'doubtful', not met and not (kyc_private.live_step(selfie, 'closer') and kyc_private.live_step(selfie, 'turn')))
  from (select l.selfie, exists (select 1 from kyc_private.live_checks c where c.doc_id = l.selfie) as met
    from (select (select d.id from kyc_private.latest_evidence(p_user, 'customer') d where d.doc_type = 'selfie') as selfie) l) x
$$;
revoke all on function kyc_private.live_need(uuid) from public, anon, authenticated;

-- As in 20261222013000, then tries the automatic pass.
create or replace function core.kyc_save_checks(p_doc uuid, p_hints jsonb, p_id_number text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := (select auth.uid());
  clean text := kyc_private.clean_id_number(p_id_number);
begin
  if me is null then raise exception 'not_signed_in' using errcode = '42501'; end if;
  if p_hints is null or jsonb_typeof(p_hints) <> 'object' or pg_column_size(p_hints) > 2048 then
    raise exception 'bad_hints' using errcode = '22023';
  end if;
  if not exists (select 1 from core.kyc_documents d
                 where d.id = p_doc and d.user_id = me and d.status = 'submitted') then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  insert into kyc_private.doc_checks (doc_id, user_id, hints, id_hash, id_last4, id_source)
  values (p_doc, me, p_hints - 'id_last4' - 'id_source' - 'duplicates',
    case when clean is not null then kyc_private.id_hash(clean) end,
    case when clean is not null then right(clean, 4) end,
    case when clean is not null then 'phone' end)
  on conflict (doc_id) do update set
    hints = excluded.hints,
    -- A number typed by staff wins over the phone's reading.
    id_hash = case when kyc_private.doc_checks.id_source = 'staff'
      then kyc_private.doc_checks.id_hash else excluded.id_hash end,
    id_last4 = case when kyc_private.doc_checks.id_source = 'staff'
      then kyc_private.doc_checks.id_last4 else excluded.id_last4 end,
    id_source = case when kyc_private.doc_checks.id_source = 'staff'
      then 'staff' else excluded.id_source end,
    updated_at = now()
  where kyc_private.doc_checks.doc_id = excluded.doc_id;
  perform kyc_private.try_auto_pass(me);
end $$;

-- ---------------------------------------------------------------- staff review
-- As in 20261229070000, plus what the video check is needed for.
create or replace function kyc_private.review_queue()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  result jsonb;
begin
  if not core.is_kyc_reviewer() then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(q) - 'since' order by q.since, q.user_id), '[]'::jsonb) into result from (
    select p.id as user_id, p.public_id, c.since, c.documents,
      (select jsonb_agg(r.role order by r.role) from kyc_private.ready_roles(p.id) r(role)) as roles,
      kyc_private.live_need(p.id) as live,
      exists (select 1 from kyc_private.auto_passes a where a.user_id = p.id) as auto_passed,
      (select jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path)
       from kyc_private.compare_document(p.id) d limit 1) as compare
    from core.profiles p
    cross join lateral (
      select min(d.created_at) as since,
        jsonb_agg(jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path,
          'checks', kyc_private.doc_hints(d.id)) order by d.doc_type) as documents
      from kyc_private.case_documents(p.id) d) c
    where p.status = 'active' and c.documents is not null
      and exists (select 1 from core.kyc_documents k where k.user_id = p.id and k.status = 'submitted')
    order by c.since, p.id
    limit 30) q;
  return result;
end
$$;

create or replace function kyc_private.review_person(p_user uuid, p_documents uuid[], p_send_back jsonb,
  p_document_checked boolean, p_face_checked boolean, p_live_checked boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  back jsonb := coalesce(p_send_back, '{}'::jsonb);
  latest uuid[];
  approved uuid[];
  ready core.app_role[];
  activated core.app_role[];
  needs_face boolean;
  needs_live boolean := false;
  live jsonb := kyc_private.live_need(p_user);
  selfie uuid;
begin
  if not core.is_kyc_reviewer() or p_user = (select auth.uid()) then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  perform 1 from core.profiles where id = p_user and status = 'active' for update;
  if not found then
    raise exception 'kyc_case_unavailable' using errcode = '42501';
  end if;
  perform 1 from core.account_roles where user_id = p_user for update;
  select array_agg(r.role order by r.role) into ready from kyc_private.ready_roles(p_user) r(role);
  select array_agg(d.id order by d.id) into latest from kyc_private.case_documents(p_user) d;
  if latest is null
     or latest is distinct from (select array_agg(x order by x) from unnest(p_documents) x) then
    raise exception 'kyc_case_changed' using errcode = '40001';
  end if;
  if jsonb_typeof(back) <> 'object'
     or exists (select 1 from jsonb_object_keys(back) k where k <> all (latest::text[])) then
    raise exception 'kyc_case_changed' using errcode = '40001';
  end if;
  if exists (select 1 from jsonb_each_text(back) e where nullif(btrim(e.value), '') is null) then
    raise exception 'kyc_reason_required' using errcode = '23514';
  end if;
  select array_agg(x order by x) into approved from unnest(latest) x where not back ? x::text;

  if approved is not null then
    -- Compare the face as soon as this review leaves both ID and selfie approved.
    needs_face := exists (select 1 from core.kyc_documents d
        where d.id = any (approved) and d.doc_type in ('government_id', 'selfie'))
      and (select count(*) = 2 from kyc_private.latest_evidence(p_user, 'customer') l
        where l.id = any (approved)
          or (l.status = 'approved' and kyc_private.notice_ok(l.notice_version)));
    -- The video call or meeting: riders always (one time per selfie), others
    -- when the live steps of the new selfie are not complete. Not while the
    -- selfie itself goes back.
    select l.id into selfie from kyc_private.latest_evidence(p_user, 'customer') l
    where l.doc_type = 'selfie' and not back ? l.id::text;
    needs_live := selfie is not null
      and ((live ->> 'rider')::boolean or (needs_face and (live ->> 'doubtful')::boolean));
    if p_document_checked is distinct from true
       or (needs_face and p_face_checked is distinct from true)
       or (needs_live and p_live_checked is distinct from true) then
      raise exception 'kyc_checks_required' using errcode = '23514';
    end if;
    if exists (select 1 from core.kyc_documents d where d.id = any (approved)
       and not exists (select 1 from storage.objects o where o.bucket_id = 'kyc' and o.name = d.storage_path)) then
      raise exception 'kyc_evidence_missing' using errcode = '23514';
    end if;
  end if;

  update core.kyc_documents d
  set status = case when back ? d.id::text then 'rejected' else 'approved' end::core.kyc_status,
      reviewer_id = (select auth.uid()), reviewed_at = now(),
      review_note = left(btrim(back ->> d.id::text), 300)
  where d.id = any (latest);
  if needs_live then
    insert into kyc_private.live_checks (doc_id, checked_by) values (selfie, (select auth.uid()))
    on conflict (doc_id) do nothing;
  end if;

  with a as (
    update core.account_roles r set status = 'active'
    where r.user_id = p_user and r.role = any (ready) and r.status = 'pending_review'
      and core.kyc_approved_for(p_user, r.role)
    returning r.role)
  select array_agg(a.role order by a.role) into activated from a;

  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values ((select auth.uid()), case when back = '{}'::jsonb then 'kyc.approve' else 'kyc.reject' end,
    'profile', p_user::text,
    jsonb_build_object('roles', ready, 'activated', coalesce(activated, '{}'), 'evidence', latest,
      'sent_back', (select coalesce(jsonb_agg(k), '[]'::jsonb) from jsonb_object_keys(back) k),
      'document_checked', p_document_checked, 'face_checked', p_face_checked, 'live_checked', p_live_checked));
end
$$;

-- ---------------------------------------------------------------- orders
create function food.order_value(p_order food.orders)
returns int language sql immutable set search_path = '' as $$
  select coalesce(p_order.items_total_centavos, 0) + p_order.delivery_fee_centavos
    + p_order.booking_fee_centavos + p_order.convenience_fee_centavos
$$;
revoke all on function food.order_value(food.orders) from public, anon, authenticated;

-- Same as 20261229050000, plus the limits of the automatic pass.
create or replace function food.place_order(p_user_id uuid, p_key uuid, p_request_hash text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $$
declare
  idem core.idempotency_result;
  q core.fee_quotes;
  s food.stores;
  a record;
  o food.orders;
  items_total int := 0;
  line record;
  deposit int := 0;
  first_status food.order_status := 'placed';
  result jsonb;
  item_count int;
  voucher uuid := nullif(p_payload ->> 'voucher_id', '')::uuid;
  refusal text;
  d record;
  list_total int := 0;
  voucher_hit boolean := false;
  unit int;
  -- The customer collects it at the store (B365-073).
  collect boolean := coalesce(p_payload ->> 'fulfilment', 'delivery') = 'pickup';
  pay_store text := coalesce(nullif(p_payload ->> 'pay_store', ''), 'rider');
  -- 'limited' = passed the automatic check, staff did not look yet (B365-081).
  cod text;
  cap core.kyc_auto_settings;
begin
  idem := core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
  if idem.outcome = 'replay' then
    return food.result(idem.http_status, idem.response);
  elsif idem.outcome = 'in_progress' then
    return food.result(409, jsonb_build_object('code', 'in_progress', 'message', 'Your order is still being placed.'));
  elsif idem.outcome = 'mismatch' then
    return food.result(422, jsonb_build_object('code', 'key_reused', 'message', 'Please try again.'));
  end if;

  if coalesce(p_payload ->> 'fulfilment', 'delivery') not in ('delivery', 'pickup')
     or (collect and p_payload ->> 'store_id' is null) then
    result := jsonb_build_object('code', 'bad_request', 'message', 'Please try again.');
    perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
    return food.result(400, result);
  end if;

  if pay_store not in ('rider', 'customer') then
    perform core.idempotency_finish(p_user_id, p_key, 422::smallint,
      jsonb_build_object('code', 'bad_pay_store', 'message', 'Choose who pays the store.'));
    return food.result(422, jsonb_build_object('code', 'bad_pay_store', 'message', 'Choose who pays the store.'));
  end if;

  -- The person must be an active customer.
  if not core.has_role(p_user_id, 'customer') then
    result := jsonb_build_object('code', 'not_customer', 'message', 'Only customer accounts can order.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  -- Cash on delivery is the only payment (D6). It needs approved KYC
  -- (Free KYC and COD eligibility). Never trust a client flag for this.
  cod := core.cod_level(p_user_id);
  if cod = 'none' then
    result := jsonb_build_object('code', 'cod_kyc_required',
      'message', 'Verify your ID to use cash on delivery.');
    perform core.idempotency_finish(p_user_id, p_key, 403::smallint, result);
    return food.result(403, result);
  end if;

  if cod = 'limited' then
    select * into cap from core.kyc_auto_settings;
    -- One order at a time per person here, so two taps can't pass the limit.
    perform pg_advisory_xact_lock(hashtextextended('cod_limited:' || p_user_id, 0));
    if (select count(*) from food.orders x where x.customer_id = p_user_id
        and x.status not in ('delivered', 'declined', 'cancelled')) >= cap.max_open_orders then
      result := jsonb_build_object('code', 'cod_limit_open', 'message',
        'You can have ' || cap.max_open_orders || ' open order' || case when cap.max_open_orders = 1 then '' else 's' end
        || ' until our staff check your ID.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
  end if;

  -- A pick-up has no trip, so no quote.
  if not collect then
    select * into q from core.fee_quotes
    where id = (p_payload ->> 'quote_id')::uuid and user_id = p_user_id
    for update;
    if not found or q.expires_at <= now() or exists (select 1 from food.orders where quote_id = q.id) then
      -- Say WHICH check failed, so a loop can be traced (Sherwin, Dec 22).
      result := jsonb_build_object('code', 'quote_expired',
        'reason', case when q.id is null then 'quote_not_found'
                       when q.expires_at <= now() then 'quote_too_old'
                       else 'quote_used' end,
        'message', 'The delivery fee changed. Please check the new fee.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
  end if;

  if q.service = 'express' then
    if coalesce(p_payload ->> 'recipient_phone', '') !~ '^\+639[0-9]{9}$'
       or (coalesce(p_payload ->> 'sender_phone', '') <> '' and p_payload ->> 'sender_phone' !~ '^\+639[0-9]{9}$')
       or coalesce(p_payload ->> 'payer', '') not in ('sender', 'recipient')
       or char_length(coalesce(p_payload ->> 'dropoff_text', '')) < 3
       or char_length(coalesce(p_payload ->> 'pickup_text', '')) < 3 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please complete the parcel details.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    insert into food.orders (
      service, status, customer_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
      cash_due_centavos, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note,
      parcel_size, parcel_description, payer, recipient_name, recipient_phone,
      sender_name, sender_phone
    ) values (
      'express', 'placed', p_user_id, q.id, q.fee_centavos, q.rider_pay_centavos,
      -- Cash collected by the rider: from the sender at pickup or the recipient at drop-off.
      q.fee_centavos,
      p_payload ->> 'pickup_text', q.pickup, p_payload ->> 'dropoff_text', q.dropoff,
      nullif(p_payload ->> 'dropoff_landmark', ''), nullif(p_payload ->> 'note', ''),
      q.parcel_size, nullif(p_payload ->> 'parcel_description', ''),
      (p_payload ->> 'payer')::food.express_payer, nullif(p_payload ->> 'recipient_name', ''),
      p_payload ->> 'recipient_phone',
      nullif(left(btrim(p_payload ->> 'sender_name'), 80), ''), nullif(p_payload ->> 'sender_phone', '')
    ) returning * into o;
  else
    select * into s from food.stores where id = (p_payload ->> 'store_id')::uuid;
    if not found or not food.store_is_open(s.id) then
      result := jsonb_build_object('code', 'store_closed', 'message', 'This store is closed right now.');
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    if not collect and (s.kind = 'pasalubong') <> (q.service = 'pasalubong') then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Please try again.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    if not collect then
      select ad.*, b.name as brgy, c.name as city into a
      from core.addresses ad
      join core.psgc b on b.code = ad.barangay_code
      left join core.psgc c on c.code = b.parent_code
      where ad.id = (p_payload ->> 'address_id')::uuid and ad.user_id = p_user_id and ad.location is not null;

      -- The quote must be for THIS store and THIS address (within 50 m).
      if not found
         or extensions.st_dwithin(q.pickup, s.location, 50) is not true
         or extensions.st_dwithin(q.dropoff, a.location, 50) is not true then
        result := jsonb_build_object('code', 'quote_mismatch',
          'reason', case when a.id is null then 'address_not_found'
                         when extensions.st_dwithin(q.pickup, s.location, 50) is not true then 'store_moved'
                         else 'address_moved' end,
          'pickup_off_m', round(extensions.st_distance(q.pickup, s.location)),
          'dropoff_off_m', case when a.id is not null then round(extensions.st_distance(q.dropoff, a.location)) end,
          'message', 'The delivery fee changed. Please check the new fee.');
        perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
        return food.result(409, result);
      end if;
    end if;

    select count(*) into item_count from jsonb_array_elements(coalesce(p_payload -> 'items', '[]'::jsonb));
    if item_count = 0 or item_count > 50 then
      result := jsonb_build_object('code', 'bad_request', 'message', 'Your cart is empty.');
      perform core.idempotency_finish(p_user_id, p_key, 400::smallint, result);
      return food.result(400, result);
    end if;

    -- Voucher (B365-050): must be claimed, live and within its rules.
    if voucher is not null then
      refusal := food.voucher_refusal(p_user_id, voucher, s.id, true);
      if refusal is not null then
        result := jsonb_build_object('code', refusal, 'message', food.voucher_message(refusal));
        perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
        return food.result(409, result);
      end if;
    end if;

    if collect then
      insert into food.orders (
        service, status, customer_id, store_id, fulfilment, fees_collected_by,
        booking_fee_centavos, convenience_fee_centavos,
        delivery_fee_centavos, rider_pay_centavos, cash_due_centavos, if_missing,
        pickup_text, pickup, dropoff_text, dropoff, note
      ) select
        case when s.kind = 'pasalubong' then 'pasalubong' else 'food' end::core.service_kind, 'placed', p_user_id, s.id,
        'pickup', 'store', ds.pickup_booking_fee_centavos, ds.pickup_convenience_fee_centavos,
        0, 0, 0, coalesce((p_payload ->> 'if_missing')::food.if_missing, 'remove'),
        s.name || ', ' || s.street, s.location, s.name || ', ' || s.street, s.location,
        nullif(p_payload ->> 'note', '')
      from core.dispatch_settings ds returning * into o;
    else
      insert into food.orders (
        service, status, customer_id, store_id, quote_id, delivery_fee_centavos, rider_pay_centavos,
        cash_due_centavos, if_missing, pickup_text, pickup, dropoff_text, dropoff, dropoff_landmark, note
      ) values (
        q.service, 'placed', p_user_id, s.id, q.id, q.fee_centavos, q.rider_pay_centavos,
        0, coalesce((p_payload ->> 'if_missing')::food.if_missing, 'remove'),
        s.name || ', ' || s.street, q.pickup,
        a.street || ', ' || a.brgy || coalesce(', ' || a.city, ''), q.dropoff, a.landmark,
        nullif(p_payload ->> 'note', '')
      ) returning * into o;
    end if;

    -- Prices come from the menu, never from the app.
    for line in
      select m.id, m.name, m.price_centavos, m.is_available, (e ->> 'qty')::int as qty
      from jsonb_array_elements(p_payload -> 'items') e
      left join food.menu_items m on m.id = (e ->> 'menu_item_id')::uuid and m.store_id = s.id
    loop
      if line.id is null or not line.is_available or line.qty is null or line.qty < 1 or line.qty > 50 then
        raise exception 'item_unavailable' using errcode = 'P0001';
      end if;
      -- Biggest discount that applies (auto or the voucher), no stacking.
      select * into d from food.item_discount(line.id, s.id, voucher);
      unit := food.discounted(line.price_centavos, d.percent);
      voucher_hit := voucher_hit or coalesce(d.is_voucher, false);
      insert into food.order_items (order_id, menu_item_id, name, unit_price_centavos, qty,
        list_price_centavos, discount_percent, promotion_id)
      values (o.id, line.id, line.name, unit, line.qty, line.price_centavos, coalesce(d.percent, 0), d.promotion_id);
      items_total := items_total + unit * line.qty;
      list_total := list_total + line.price_centavos * line.qty;
    end loop;

    if voucher is not null then
      if not voucher_hit then
        raise exception 'voucher_no_items' using errcode = 'P0001';
      elsif coalesce((select min_spend_centavos from food.promotions where id = voucher), 0) > list_total then
        raise exception 'voucher_min_spend' using errcode = 'P0001';
      end if;
      insert into food.voucher_uses (order_id, promotion_id, user_id) values (o.id, voucher, p_user_id);
    end if;

    -- Large-order deposit (D27): based on the (discounted) items total.
    if s.deposit_threshold_centavos is not null and items_total >= s.deposit_threshold_centavos then
      deposit := case s.deposit_kind
        when 'percent' then (items_total * s.deposit_value + 99) / 100
        else least(s.deposit_value, items_total) end;
      first_status := 'awaiting_deposit';
    end if;
    -- B365-051: the customer may pay the store directly (outside the app,
    -- e.g. GCash) for the whole items total; it works like a full deposit.
    -- A pick-up is always paid at the counter.
    if pay_store = 'customer' and not collect and items_total > 0 then
      deposit := items_total;
      first_status := 'awaiting_deposit';
    end if;

    update food.orders set
      items_total_centavos = items_total,
      discount_centavos = list_total - items_total,
      voucher_id = case when voucher_hit then voucher end,
      deposit_centavos = deposit,
      store_paid_by = case when collect then null when deposit >= items_total then 'customer' else 'rider' end,
      cash_due_centavos = items_total + delivery_fee_centavos + booking_fee_centavos + convenience_fee_centavos - deposit,
      status = first_status
    where id = o.id
    returning * into o;
  end if;

  if cod = 'limited' and food.order_value(o) > cap.max_order_centavos then
    raise exception 'cod_limit_value' using errcode = 'P0001';
  end if;

  insert into food.order_events (order_id, from_status, to_status, actor_id, actor)
  values (o.id, null, o.status, p_user_id, 'customer');

  result := jsonb_build_object('order_id', o.id, 'code', o.code, 'status', o.status,
    'cash_due_centavos', o.cash_due_centavos, 'deposit_centavos', o.deposit_centavos,
    'discount_centavos', o.discount_centavos);
  perform core.idempotency_finish(p_user_id, p_key, 201::smallint, result);
  return food.result(201, result);
exception
  when raise_exception then
    if sqlerrm in ('voucher_no_items', 'voucher_min_spend') then
      result := jsonb_build_object('code', sqlerrm, 'message', food.voucher_message(sqlerrm));
      perform core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    if sqlerrm = 'cod_limit_value' then
      result := jsonb_build_object('code', sqlerrm, 'message', 'Your orders can be up to ₱'
        || trim(to_char(cap.max_order_centavos / 100, '999,999')) || ' in total until our staff check your ID.');
      perform core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    if sqlerrm = 'item_unavailable' then
      -- The whole transaction (order rows) rolls back; record the answer in a new key row.
      result := jsonb_build_object('code', 'item_unavailable', 'message', 'An item in your cart is no longer available.');
      perform core.idempotency_begin(p_user_id, p_key, 'orders.place', p_request_hash);
      perform core.idempotency_finish(p_user_id, p_key, 409::smallint, result);
      return food.result(409, result);
    end if;
    raise;
end;
$$;

-- Same as 20261229006000: new items must stay within the same limit.
create or replace function food.item_change_lines(p_order food.orders, p_items jsonb)
returns table (menu_item_id uuid, name text, qty int, list_price int, unit_price int, percent int, promotion_id uuid)
language plpgsql stable security definer set search_path = '' as $$
declare
  n int;
begin
  select count(*) into n from jsonb_array_elements(p_items);
  if n + (select count(*) from food.order_items i where i.order_id = p_order.id and i.is_available) > 50 then
    raise exception 'too_many_items' using errcode = '22023';
  end if;
  return query
  select m.id, m.name, e.qty, m.price_centavos, food.discounted(m.price_centavos, d.percent),
    coalesce(d.percent, 0)::int, d.promotion_id
  from (select (x ->> 'menu_item_id')::uuid as id, sum((x ->> 'qty')::int)::int as qty
        from jsonb_array_elements(p_items) x group by 1) e
  join food.menu_items m on m.id = e.id and m.store_id = p_order.store_id and m.is_available
  left join lateral food.item_discount(m.id, p_order.store_id, p_order.voucher_id) d on true
  where e.qty between 1 and 50
    and not exists (select 1 from food.order_items i
      where i.order_id = p_order.id and i.menu_item_id = m.id and not i.is_available);
  if (select count(distinct x ->> 'menu_item_id') from jsonb_array_elements(p_items) x)
     <> (select count(*) from (
       select (x ->> 'menu_item_id')::uuid as id, sum((x ->> 'qty')::int) as qty
       from jsonb_array_elements(p_items) x group by 1) e
       join food.menu_items m on m.id = e.id and m.store_id = p_order.store_id and m.is_available
       where e.qty between 1 and 50
         and not exists (select 1 from food.order_items i
           where i.order_id = p_order.id and i.menu_item_id = m.id and not i.is_available)) then
    raise exception 'item_unavailable' using errcode = '22023';
  end if;
  if core.cod_level(p_order.customer_id) = 'limited' and food.order_value(p_order) + (
       select coalesce(sum(food.discounted(m.price_centavos, d.percent) * (x ->> 'qty')::int), 0)
       from jsonb_array_elements(p_items) x
       join food.menu_items m on m.id = (x ->> 'menu_item_id')::uuid
       left join lateral food.item_discount(m.id, p_order.store_id, p_order.voucher_id) d on true)
     > (select max_order_centavos from core.kyc_auto_settings) then
    raise exception 'cod_limit_value' using errcode = '22023';
  end if;
end;
$$;

create or replace function food.item_change_error(p_code text)
returns jsonb language sql immutable set search_path = '' as $$
  select case p_code
    when 'item_unavailable' then food.result(409, jsonb_build_object('code', p_code,
      'message', 'One of the new items is not available. Please choose another.'))
    when 'too_many_items' then food.result(422, jsonb_build_object('code', p_code,
      'message', 'An order can have up to 50 different items.'))
    when 'cod_limit_value' then food.result(409, jsonb_build_object('code', p_code,
      'message', 'This goes over your order limit until our staff check your ID. Please choose a cheaper item.'))
    else food.result(400, jsonb_build_object('code', 'bad_request', 'message', 'Please try again.')) end
$$;

