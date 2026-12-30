-- B365-082 (Sherwin, 2026-12-30, D56): KYC first, with a face match score.
--
--  1. Every user sends an ID and a live selfie. The Edge Function
--     kyc-face-check compares the two faces on the SERVER (a changed app can't
--     send its own score) and reads the screen colors on the face and eyes.
--  2. Three results, with cut-offs that the super admin can change:
--       score from face_pass and everything else fine  -> passes by itself
--       between, or anything doubtful                  -> staff decide
--       score under face_reject, or no face in a photo -> sent back, try again.
--     After max_face_tries in 24 hours nothing is sent back by itself any more:
--     staff decide, so the system can't lock a real person out.
--  3. Only after that, riders and stores send their other papers. A person
--     checks those, always.
--
-- Only the numbers are kept. The description of a face (128 numbers) is made
-- for one comparison and never stored.

create or replace function kyc_private.notice_ok(v text)
returns boolean language sql immutable set search_path = '' as $$
  select v in ('kyc-v1', 'kyc-v2', 'kyc-v3', 'kyc-v4')
$$;
alter table core.kyc_documents drop constraint kyc_documents_notice_version_check;
alter table core.kyc_documents add constraint kyc_documents_notice_version_check
  check (notice_version is null or notice_version in ('kyc-v1', 'kyc-v2', 'kyc-v3', 'kyc-v4'));
drop policy kyc_owner_insert on core.kyc_documents;
create policy kyc_owner_insert on core.kyc_documents for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'submitted' and reviewer_id is null and reviewed_at is null
    and notice_version in ('kyc-v1', 'kyc-v2', 'kyc-v3', 'kyc-v4')
    and storage_path like (user_id::text || '/' || doc_type::text || '-%')
    and doc_type = any (kyc_private.my_kyc_doc_types())
    and exists (select 1 from storage.objects o
      where o.bucket_id = 'kyc' and o.name = kyc_documents.storage_path));

-- The model files of the face match. Only the Edge Function reads them.
insert into storage.buckets (id, name, public, file_size_limit)
values ('kyc-engine', 'kyc-engine', false, 20971520) on conflict (id) do nothing;

-- ---------------------------------------------------------------- settings
alter table core.kyc_auto_settings
  add column face_pass numeric(3, 2) not null default 0.50 check (face_pass between 0.36 and 0.90),
  add column face_reject numeric(3, 2) not null default 0.25 check (face_reject between 0 and 0.36),
  add column max_face_tries smallint not null default 3 check (max_face_tries between 1 and 10),
  -- Also ask for the color in the eyes. Off until it is tuned on real phones.
  add column need_eyes boolean not null default false;

drop function core.admin_save_kyc_auto(boolean, int, int, boolean);
create function core.admin_save_kyc_auto(p_enabled boolean, p_max_order_centavos int, p_max_open_orders int,
  p_hold_repeat_numbers boolean, p_face_pass numeric, p_face_reject numeric, p_max_face_tries int, p_need_eyes boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  before jsonb;
  after jsonb;
begin
  perform core.require_staff(3);
  if p_enabled is null or p_max_order_centavos is null or p_max_open_orders is null or p_hold_repeat_numbers is null
     or p_face_pass is null or p_face_reject is null or p_max_face_tries is null or p_need_eyes is null
     or p_max_order_centavos not between 10000 and 1000000 or p_max_open_orders not between 1 and 10
     or p_face_pass not between 0.36 and 0.90 or p_face_reject not between 0 and 0.36
     or p_max_face_tries not between 1 and 10 then
    raise exception 'bad_settings' using errcode = '22023';
  end if;
  select to_jsonb(s) - 'id' - 'updated_at' into before from core.kyc_auto_settings s;
  update core.kyc_auto_settings s set enabled = p_enabled, max_order_centavos = p_max_order_centavos,
    max_open_orders = p_max_open_orders, hold_repeat_numbers = p_hold_repeat_numbers, face_pass = p_face_pass,
    face_reject = p_face_reject, max_face_tries = p_max_face_tries, need_eyes = p_need_eyes, updated_at = now()
  where id returning to_jsonb(s) - 'id' - 'updated_at' into after;
  perform core.audit('kyc.auto_settings', 'kyc_auto_settings', 'singleton',
    jsonb_build_object('before', before, 'after', after));
end;
$$;
revoke all on function core.admin_save_kyc_auto(boolean, int, int, boolean, numeric, numeric, int, boolean) from public, anon;
grant execute on function core.admin_save_kyc_auto(boolean, int, int, boolean, numeric, numeric, int, boolean) to authenticated;

-- ---------------------------------------------------------------- results
create table kyc_private.face_checks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  id_doc uuid not null references core.kyc_documents (id) on delete cascade,
  selfie_doc uuid not null references core.kyc_documents (id) on delete cascade,
  result text not null check (result in ('pass', 'staff', 'reject')),
  -- Why staff must look, or why it was sent back.
  reasons text[] not null default '{}',
  score real,
  -- Numbers only: likeness, colors, which faces were found, engine version.
  detail jsonb not null,
  created_at timestamptz not null default clock_timestamp(),
  unique (id_doc, selfie_doc)
);
create index face_checks_user_idx on kyc_private.face_checks (user_id, created_at desc);
create index face_checks_selfie_idx on kyc_private.face_checks (selfie_doc);
alter table kyc_private.face_checks enable row level security;
revoke all on kyc_private.face_checks from public, anon, authenticated;

-- ID and selfie passed the automatic check, and nothing changed since.
create function kyc_private.auto_passed(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select (select enabled from core.kyc_auto_settings)
    and exists (select 1 from kyc_private.auto_passes a
      where a.user_id = p_user and kyc_private.id_is_clean(a.id_doc)
        -- Still the newest papers, and none was sent back.
        and (select count(*) = 2 from kyc_private.latest_evidence(p_user, 'customer') d
          where d.id in (a.id_doc, a.selfie_doc) and d.status in ('submitted', 'approved')))
    and not exists (select 1 from core.profiles p where p.id = p_user and core.is_banned(p.id, p.phone, 'account'))
$$;
revoke all on function kyc_private.auto_passed(uuid) from public, anon, authenticated;

-- Gate 1: the person is known, by staff or by the automatic check.
create function kyc_private.identity_ok(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select core.kyc_approved_for(p_user, 'customer') or kyc_private.auto_passed(p_user)
$$;
revoke all on function kyc_private.identity_ok(uuid) from public, anon, authenticated;

create or replace function core.cod_level(p_user uuid)
returns text language sql stable security definer set search_path = '' as $$
  select case
    when p_user is null or not core.has_role(p_user, 'customer') then 'none'
    when core.kyc_approved_for(p_user, 'customer') then 'full'
    when kyc_private.auto_passed(p_user) then 'limited'
    else 'none' end
$$;

-- As in 20261229070000, but the papers of a role open after gate 1.
create or replace function kyc_private.my_kyc_doc_types()
returns core.kyc_doc_type[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct t), array[]::core.kyc_doc_type[])
  from core.account_roles r
  join core.profiles p on p.id = r.user_id and p.status = 'active'
  cross join lateral unnest(core.kyc_required_documents(r.role)) t
  where r.user_id = (select auth.uid())
    and ((r.role = 'customer' and r.status = 'active')
      or (r.role in ('delivery_rider', 'merchant') and (r.status = 'pending_review'
        or (r.status = 'active' and not exists (
          select 1 from kyc_private.latest_evidence(r.user_id, r.role) d
          where d.doc_type = t and d.status = 'approved')))))
    and (t in ('government_id', 'selfie') or r.status = 'active' or kyc_private.identity_ok(r.user_id))
$$;

-- Where the person is in gate 1, for the app:
--   todo      send the ID or the selfie (again)
--   checking  both are sent, the face check did not run yet
--   staff     our staff look at it
--   passed    the automatic check is enough to go on
--   approved  staff approved it
create function core.my_identity()
returns jsonb language sql stable security definer set search_path = '' as $$
  with me as (select (select auth.uid()) as id),
  d as (select l.* from me, kyc_private.latest_evidence(me.id, 'customer') l)
  select jsonb_build_object('state', case
    when me.id is null then 'todo'
    when core.kyc_approved_for(me.id, 'customer') then 'approved'
    when kyc_private.auto_passed(me.id) then 'passed'
    when (select count(*) from d where d.status in ('submitted', 'approved')) < 2 then 'todo'
    when exists (select 1 from kyc_private.face_checks c
      where c.id_doc in (select d.id from d) and c.selfie_doc in (select d.id from d)) then 'staff'
    when exists (select 1 from d where d.notice_version = 'kyc-v4') then 'checking'
    else 'staff' end)
  from me
$$;
revoke all on function core.my_identity() from public, anon;
grant execute on function core.my_identity() to authenticated;

-- ---------------------------------------------------------------- the check
-- What the Edge Function must compare for this person, or null.
create function core.kyc_face_task(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id_doc', g.id, 'id_path', g.storage_path, 'selfie_doc', s.id, 'selfie_path', s.storage_path)
  from kyc_private.latest_evidence(p_user, 'customer') g, kyc_private.latest_evidence(p_user, 'customer') s
  where g.doc_type = 'government_id' and s.doc_type = 'selfie'
    and g.status in ('submitted', 'approved') and s.status in ('submitted', 'approved')
    and 'submitted' in (g.status, s.status)
    -- The newest paper came with the notice that explains the face match.
    and case when g.created_at > s.created_at then g.notice_version else s.notice_version end = 'kyc-v4'
    and not exists (select 1 from kyc_private.face_checks c where c.id_doc = g.id and c.selfie_doc = s.id)
    -- Each check costs computing time: 10 a day is far more than people need.
    and (select count(*) from kyc_private.face_checks c
      where c.user_id = p_user and c.created_at > now() - interval '24 hours') < 10
$$;
revoke all on function core.kyc_face_task(uuid) from public, anon, authenticated;
grant execute on function core.kyc_face_task(uuid) to service_role;

-- Everything that stops an automatic pass. Empty = nothing.
create function kyc_private.staff_reasons(p_user uuid, p_id uuid, p_selfie uuid, p_check jsonb)
returns text[] language plpgsql stable security definer set search_path = '' as $$
declare
  cfg core.kyc_auto_settings;
  g jsonb;
  s jsonb;
  out text[] := '{}';
begin
  select * into cfg from core.kyc_auto_settings;
  select c.hints into g from kyc_private.doc_checks c where c.doc_id = p_id;
  select c.hints into s from kyc_private.doc_checks c where c.doc_id = p_selfie;
  if not cfg.enabled then out := out || 'off'::text; end if;
  if coalesce((p_check ->> 'score')::numeric, 0) < cfg.face_pass then out := out || 'score'::text; end if;
  -- The faces inside the live selfie must be one person too.
  if coalesce((p_check ->> 'same')::numeric, 0) < 0.4 then out := out || 'same'::text; end if;
  if (s @> '{"live":{"oval":true,"closer":true,"turn":true}}') is not true
     or (p_check ->> 'turned')::boolean is false then out := out || 'steps'::text; end if;
  if (p_check ->> 'face_follows')::boolean is not true
     or (cfg.need_eyes and (p_check ->> 'eyes_follow')::boolean is not true) then out := out || 'colors'::text; end if;
  if (g @> '{"sharp":true,"bright":true}') is not true then out := out || 'photo'::text; end if;
  if (g @> '{"name":"match"}') is not true then out := out || 'name'::text; end if;
  if (g @> '{"adult":true}') is not true then out := out || 'age'::text; end if;
  -- An ID without an expiry date has no 'expired' result.
  if g @> '{"expired":true}' then out := out || 'expired'::text; end if;
  if not kyc_private.id_is_clean(p_id) then out := out || 'id_number'::text; end if;
  -- Staff sent a paper back before, or a ban of any kind: a person looks first.
  if exists (select 1 from core.kyc_documents d
    where d.user_id = p_user and d.status = 'rejected' and d.reviewer_id is not null) then
    out := out || 'sent_back'::text;
  end if;
  if exists (select 1 from core.profiles p cross join unnest(array['account', 'delivery_rider', 'merchant']) x(scope)
    where p.id = p_user and core.is_banned(p.id, p.phone, x.scope)) then
    out := out || 'ban'::text;
  end if;
  if cfg.hold_repeat_numbers and kyc_private.number_repeats(p_user) then out := out || 'number'::text; end if;
  return out;
end;
$$;
revoke all on function kyc_private.staff_reasons(uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- Decides. Called only by kyc-face-check with the service role.
create function core.kyc_save_face_check(p_user uuid, p_id_doc uuid, p_selfie_doc uuid, p_check jsonb)
returns text language plpgsql security definer set search_path = '' as $$
declare
  cfg core.kyc_auto_settings;
  old text;
  v_score numeric := (p_check ->> 'score')::numeric;
  why text[] := '{}';
  res text;
begin
  -- One at a time per person.
  perform 1 from core.profiles where id = p_user and status = 'active' for update;
  if not found then return 'staff'; end if;
  select c.result into old from kyc_private.face_checks c where c.id_doc = p_id_doc and c.selfie_doc = p_selfie_doc;
  if old is not null then return old; end if;
  -- Still the newest papers, and staff did not send one back meanwhile.
  if (select count(*) from kyc_private.latest_evidence(p_user, 'customer') d
      where (d.id = p_id_doc and d.doc_type = 'government_id' or d.id = p_selfie_doc and d.doc_type = 'selfie')
        and d.status in ('submitted', 'approved')) <> 2 then
    return 'changed';
  end if;
  select * into cfg from core.kyc_auto_settings;

  if (p_check ->> 'id_face')::boolean is not true then why := why || 'no_face_id'::text; end if;
  if (p_check ->> 'selfie_face')::boolean is not true then why := why || 'no_face_selfie'::text; end if;
  if why = '{}' and (v_score is null or v_score < cfg.face_reject) then why := array['mismatch']; end if;

  if why <> '{}' then
    if not cfg.enabled then
      why := why || 'off'::text;
      res := 'staff';
    elsif (select count(*) from kyc_private.face_checks c where c.user_id = p_user and c.result = 'reject'
        and c.created_at > now() - interval '24 hours') >= cfg.max_face_tries then
      why := why || 'tries'::text;
      res := 'staff';
    else
      res := 'reject';
    end if;
  else
    why := kyc_private.staff_reasons(p_user, p_id_doc, p_selfie_doc, p_check);
    res := case when why = '{}' then 'pass' else 'staff' end;
  end if;

  insert into kyc_private.face_checks (user_id, id_doc, selfie_doc, result, reasons, score, detail)
  values (p_user, p_id_doc, p_selfie_doc, res, why, v_score, p_check);

  if res = 'pass' then
    insert into kyc_private.auto_passes (user_id, id_doc, selfie_doc) values (p_user, p_id_doc, p_selfie_doc)
    on conflict (user_id) do update set id_doc = excluded.id_doc, selfie_doc = excluded.selfie_doc, passed_at = now();
  elsif res = 'reject' then
    -- Only new papers go back; a paper that staff approved stays approved.
    -- reviewer_id stays empty: the system did it, not a person.
    update core.kyc_documents d set status = 'rejected', reviewed_at = now(),
      review_note = case
        when 'mismatch' = any (why) and d.id = p_id_doc then 'The face on this ID and in your selfie look different. Send a clear photo of your own ID.'
        when 'mismatch' = any (why) then 'The face in your selfie and on your ID look different. Take it again in good light, without a cap, mask or glasses.'
        when d.id = p_id_doc then 'We could not see a face on this photo. Send the side of your ID with your picture, close and clear.'
        else 'We could not see your face well. Take the live selfie again in good light, alone in the picture.' end
    where d.status = 'submitted' and (
      (d.id = p_id_doc and ('mismatch' = any (why) or 'no_face_id' = any (why)))
      or (d.id = p_selfie_doc and ('mismatch' = any (why) or 'no_face_selfie' = any (why))));
  end if;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (null, 'kyc.face_check', 'profile', p_user::text,
    jsonb_build_object('result', res, 'reasons', why, 'score', v_score, 'evidence', jsonb_build_array(p_id_doc, p_selfie_doc)));
  return res;
end;
$$;
revoke all on function core.kyc_save_face_check(uuid, uuid, uuid, jsonb) from public, anon, authenticated;
grant execute on function core.kyc_save_face_check(uuid, uuid, uuid, jsonb) to service_role;

-- The phone's own checks alone never pass anyone again.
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
end $$;
drop function kyc_private.try_auto_pass(uuid);

-- ---------------------------------------------------------------- staff review
-- Every paper of the role is sent or approved.
create function kyc_private.role_complete(p_user uuid, p_role core.app_role)
returns boolean language sql stable set search_path = '' as $$
  select count(*) = cardinality(core.kyc_required_documents(p_role))
  from kyc_private.latest_evidence(p_user, p_role) d
  where d.status in ('submitted', 'approved') and kyc_private.notice_ok(d.notice_version)
$$;
revoke all on function kyc_private.role_complete(uuid, core.app_role) from public, anon, authenticated;

-- As in 20261229070000, plus gate 1 of a new rider or store: the ID and selfie
-- alone, when the automatic check left them to staff.
create or replace function kyc_private.ready_roles(p_user uuid)
returns setof core.app_role
language sql stable set search_path = '' as $$
  select r.role
  from core.account_roles r
  join core.profiles p on p.id = r.user_id and p.status = 'active'
  where r.user_id = p_user
    and ((r.role = 'customer' and r.status = 'active')
      or (r.role in ('delivery_rider', 'merchant') and r.status in ('pending_review', 'active')))
    and exists (select 1 from kyc_private.latest_evidence(p_user, r.role) d
      where d.status = 'submitted' and kyc_private.notice_ok(d.notice_version))
    and (kyc_private.role_complete(p_user, r.role)
      or (r.role <> 'customer' and r.status = 'pending_review'
        and kyc_private.role_complete(p_user, 'customer')
        and exists (select 1 from kyc_private.latest_evidence(p_user, 'customer') d where d.status = 'submitted')
        and not kyc_private.auto_passed(p_user)
        -- With a customer role the person is in the list already.
        and not exists (select 1 from core.account_roles c
          where c.user_id = p_user and c.role = 'customer' and c.status = 'active')))
$$;

create or replace function kyc_private.case_documents(p_user uuid)
returns setof core.kyc_documents
language sql stable set search_path = '' as $$
  select distinct on (d.id) d.*
  from kyc_private.ready_roles(p_user) r(role)
  cross join lateral kyc_private.latest_evidence(p_user, r.role) d
  where d.status = 'submitted' and kyc_private.notice_ok(d.notice_version)
    and (d.doc_type in ('government_id', 'selfie') or kyc_private.role_complete(p_user, r.role))
  order by d.id
$$;

-- rider: only when the rider papers are complete, not already at gate 1.
create or replace function kyc_private.live_need(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'rider', not met and 'delivery_rider' in (select r.role from kyc_private.ready_roles(p_user) r(role))
      and kyc_private.role_complete(p_user, 'delivery_rider'),
    'doubtful', not met and not (kyc_private.live_step(selfie, 'closer') and kyc_private.live_step(selfie, 'turn')))
  from (select l.selfie, exists (select 1 from kyc_private.live_checks c where c.doc_id = l.selfie) as met
    from (select (select d.id from kyc_private.latest_evidence(p_user, 'customer') d where d.doc_type = 'selfie') as selfie) l) x
$$;

-- As in 20261229090000, plus the face check. People who wait for staff come
-- first, then those who passed by themselves.
create or replace function kyc_private.review_queue()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  result jsonb;
begin
  if not core.is_kyc_reviewer() then
    raise exception 'kyc_reviewer_required' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(q) - 'since' - 'later' order by q.later, q.since, q.user_id), '[]'::jsonb) into result from (
    select p.id as user_id, p.public_id, c.since, c.documents, r.roles,
      kyc_private.live_need(p.id) as live,
      a.passed as auto_passed,
      a.passed and r.roles = '["customer"]'::jsonb as later,
      (select jsonb_build_object('result', f.result, 'reasons', f.reasons, 'score', round(f.score::numeric, 2),
          'face_follows', f.detail -> 'face_follows', 'eyes_follow', f.detail -> 'eyes_follow',
          'color_face', f.detail -> 'color_face', 'color_eyes', f.detail -> 'color_eyes')
       from kyc_private.face_checks f
       where f.id_doc = (select l.id from kyc_private.latest_evidence(p.id, 'customer') l where l.doc_type = 'government_id')
         and f.selfie_doc = (select l.id from kyc_private.latest_evidence(p.id, 'customer') l where l.doc_type = 'selfie')) as face,
      (select jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path)
       from kyc_private.compare_document(p.id) d limit 1) as compare
    from core.profiles p
    cross join lateral (
      select min(d.created_at) as since,
        jsonb_agg(jsonb_build_object('id', d.id, 'type', d.doc_type, 'path', d.storage_path,
          'checks', kyc_private.doc_hints(d.id)) order by d.doc_type) as documents
      from kyc_private.case_documents(p.id) d) c
    cross join lateral (select kyc_private.auto_passed(p.id) as passed) a
    cross join lateral (select jsonb_agg(x.role order by x.role) as roles from kyc_private.ready_roles(p.id) x(role)) r
    where p.status = 'active' and c.documents is not null
      and exists (select 1 from core.kyc_documents k where k.user_id = p.id and k.status = 'submitted')
    order by later, c.since, p.id
    limit 30) q;
  return result;
end
$$;
