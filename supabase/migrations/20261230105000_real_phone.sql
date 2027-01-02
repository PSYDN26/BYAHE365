-- B365-089 Real phone check, B365-090 staff see only what matters (Sherwin,
-- 2026-12-30, D59: "only critical things shall be check by admin").
--
--  1. The app asks Google (Play Integrity) or Apple (App Attest) to sign that
--     this is a real phone with our app. kyc-face-check reads the answer and
--     puts it in the check as "device". For now it is only shown to staff.
--     core.kyc_auto_settings.need_phone = true makes it a must for a pass.
--  2. What the person can mend alone goes back at once with what to do: a
--     blurry or dark ID photo, an expired ID, a live step that was not seen.
--     After max_face_tries in a day staff decide, as before.
--  3. Notice kyc-v5 tells people about the phone check. kyc-v4 stays good.

create or replace function kyc_private.notice_ok(v text)
returns boolean language sql immutable set search_path = '' as $$
  select v in ('kyc-v1', 'kyc-v2', 'kyc-v3', 'kyc-v4', 'kyc-v5')
$$;
alter table core.kyc_documents drop constraint kyc_documents_notice_version_check;
alter table core.kyc_documents add constraint kyc_documents_notice_version_check
  check (notice_version is null or notice_version in ('kyc-v1', 'kyc-v2', 'kyc-v3', 'kyc-v4', 'kyc-v5'));
drop policy kyc_owner_insert on core.kyc_documents;
create policy kyc_owner_insert on core.kyc_documents for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'submitted' and reviewer_id is null and reviewed_at is null
    and notice_version in ('kyc-v1', 'kyc-v2', 'kyc-v3', 'kyc-v4', 'kyc-v5')
    and storage_path like (user_id::text || '/' || doc_type::text || '-%')
    and doc_type = any (kyc_private.my_kyc_doc_types())
    and exists (select 1 from storage.objects o
      where o.bucket_id = 'kyc' and o.name = kyc_documents.storage_path));

-- Notices that explain the face match.
create function kyc_private.face_notice(v text)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(v in ('kyc-v4', 'kyc-v5'), false)
$$;
revoke all on function kyc_private.face_notice(text) from public, anon, authenticated;

drop trigger kyc_return_old_selfie on core.kyc_documents;
create trigger kyc_return_old_selfie after insert on core.kyc_documents
  for each row when (new.doc_type = 'selfie'
    and (new.notice_version is null or new.notice_version not in ('kyc-v4', 'kyc-v5')))
  execute function kyc_private.return_old_selfie();

create or replace function core.my_identity()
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
    when exists (select 1 from d where kyc_private.face_notice(d.notice_version)) then 'checking'
    else 'staff' end)
  from me
$$;

create or replace function core.kyc_face_task(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id_doc', g.id, 'id_path', g.storage_path, 'selfie_doc', s.id, 'selfie_path', s.storage_path)
  from kyc_private.latest_evidence(p_user, 'customer') g, kyc_private.latest_evidence(p_user, 'customer') s
  where g.doc_type = 'government_id' and s.doc_type = 'selfie'
    and g.status in ('submitted', 'approved') and s.status in ('submitted', 'approved')
    and 'submitted' in (g.status, s.status)
    -- The newest paper came with the notice that explains the face match.
    and kyc_private.face_notice(case when g.created_at > s.created_at then g.notice_version else s.notice_version end)
    and not exists (select 1 from kyc_private.face_checks c where c.id_doc = g.id and c.selfie_doc = s.id)
    -- Each check costs computing time: 10 a day is far more than people need.
    and (select count(*) from kyc_private.face_checks c
      where c.user_id = p_user and c.created_at > now() - interval '24 hours') < 10
$$;

-- ---------------------------------------------------------------- settings
alter table core.kyc_auto_settings add column need_phone boolean not null default false;

drop function core.admin_save_kyc_auto(boolean, int, int, boolean, numeric, numeric, int, boolean);
create function core.admin_save_kyc_auto(p_enabled boolean, p_max_order_centavos int, p_max_open_orders int,
  p_hold_repeat_numbers boolean, p_face_pass numeric, p_face_reject numeric, p_max_face_tries int, p_need_eyes boolean,
  p_need_phone boolean default null)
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
    face_reject = p_face_reject, max_face_tries = p_max_face_tries, need_eyes = p_need_eyes,
    need_phone = coalesce(p_need_phone, need_phone), updated_at = now()
  where id returning to_jsonb(s) - 'id' - 'updated_at' into after;
  perform core.audit('kyc.auto_settings', 'kyc_auto_settings', 'singleton',
    jsonb_build_object('before', before, 'after', after));
end;
$$;
revoke all on function core.admin_save_kyc_auto(boolean, int, int, boolean, numeric, numeric, int, boolean, boolean) from public, anon;
grant execute on function core.admin_save_kyc_auto(boolean, int, int, boolean, numeric, numeric, int, boolean, boolean) to authenticated;

-- ---------------------------------------------------------------- the phone
-- ok         a real phone with our app
-- not_real   an emulator, or a phone that was changed (rooted)
-- other_app  a real phone, but the app is not ours
-- app_unknown  a real phone, the app could not be checked
-- web        a browser has no such check
-- old_app    the app did not ask
-- no_answer  Google or Apple did not answer
create function kyc_private.phone_state(p_check jsonb)
returns text language sql immutable set search_path = '' as $$
  select case
    when d ->> 'real' = 'true' and d ->> 'app' in ('store', 'ours', 'test') then 'ok'
    when d ->> 'real' = 'false' then 'not_real'
    when d ->> 'app' = 'other' then 'other_app'
    when d ->> 'real' = 'true' then 'app_unknown'
    when d ->> 'os' = 'web' then 'web'
    when coalesce(d ->> 'os', 'none') = 'none' then 'old_app'
    else 'no_answer' end
  from (select p_check -> 'device' as d) x
$$;
revoke all on function kyc_private.phone_state(jsonb) from public, anon, authenticated;

create or replace function kyc_private.staff_reasons(p_user uuid, p_id uuid, p_selfie uuid, p_check jsonb)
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
  if kyc_private.asked_staff(p_selfie) then out := out || 'asked_staff'::text;
  elsif (p_check ->> 'face_follows')::boolean is not true
     or (cfg.need_eyes and (p_check ->> 'eyes_follow')::boolean is not true) then out := out || 'colors'::text; end if;
  if (g @> '{"sharp":true,"bright":true}') is not true then out := out || 'photo'::text; end if;
  if (g @> '{"name":"match"}') is not true then out := out || 'name'::text; end if;
  if (g @> '{"adult":true}') is not true then out := out || 'age'::text; end if;
  -- An ID without an expiry date has no 'expired' result.
  if g @> '{"expired":true}' then out := out || 'expired'::text; end if;
  if kyc_private.id_number_state(p_id) <> 'read' then
    out := out || ('id_' || kyc_private.id_number_state(p_id));
  end if;
  -- Staff sent a paper back as suspicious, or gave no reason code: a person looks
  -- first. After a photo problem or a wrong paper the new one is checked as usual.
  if exists (select 1 from core.kyc_documents d
    where d.user_id = p_user and d.status = 'rejected' and d.reviewer_id is not null
      and not exists (select 1 from kyc_private.send_backs b
        where b.doc_id = d.id and b.code in ('photo', 'wrong_paper'))) then
    out := out || 'sent_back'::text;
  end if;
  if kyc_private.failed_tries(p_user) >= cfg.max_face_tries then out := out || 'tries'::text; end if;
  -- A ban of any kind.
  if exists (select 1 from core.profiles p cross join unnest(array['account', 'delivery_rider', 'merchant']) x(scope)
    where p.id = p_user and core.is_banned(p.id, p.phone, x.scope)) then
    out := out || 'ban'::text;
  end if;
  if cfg.hold_repeat_numbers and kyc_private.number_repeats(p_user) then out := out || 'number'::text; end if;
  if cfg.need_phone and kyc_private.phone_state(p_check) <> 'ok' then out := out || 'phone'::text; end if;
  return out;
end;
$$;

-- ---------------------------------------------------------------- mend it alone
-- What the person can do again without staff. Empty = nothing, or something
-- that a person of our staff must see. A check that did not run (null) is not a
-- fault of the photo. Only new papers count: an approved one is not sent back.
create function kyc_private.can_mend(p_id uuid, p_selfie uuid, p_check jsonb, p_why text[])
returns text[] language sql stable security definer set search_path = '' as $$
  select case when p_why && array['off', 'asked_staff', 'same', 'id_used', 'id_banned', 'sent_back', 'tries', 'ban', 'number', 'phone']
    then '{}'::text[] else array_remove(array[
      case when g @> '{"expired":true}' then 'expired' end,
      case when g ->> 'sharp' = 'false' or g ->> 'bright' = 'false' then 'photo' end,
      case when s is not null and ('false' in (s #>> '{live,oval}', s #>> '{live,closer}', s #>> '{live,turn}')
        or p_check ->> 'turned' = 'false') then 'steps' end], null) end
  from (select
    (select c.hints from kyc_private.doc_checks c join core.kyc_documents d on d.id = c.doc_id
      where c.doc_id = p_id and d.status = 'submitted') as g,
    (select c.hints from kyc_private.doc_checks c join core.kyc_documents d on d.id = c.doc_id
      where c.doc_id = p_selfie and d.status = 'submitted') as s) x
$$;
revoke all on function kyc_private.can_mend(uuid, uuid, jsonb, text[]) from public, anon, authenticated;

create or replace function core.kyc_save_face_check(p_user uuid, p_id_doc uuid, p_selfie_doc uuid, p_check jsonb)
returns text language plpgsql security definer set search_path = '' as $$
declare
  cfg core.kyc_auto_settings;
  old text;
  v_score numeric := (p_check ->> 'score')::numeric;
  why text[] := '{}';
  again text[];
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
  -- The color test is a must (D58). Not seen: only the selfie goes back. Who
  -- can not do it asks for staff, and staff must see that person live.
  if why = '{}' and cfg.enabled and not kyc_private.colors_seen(p_check) and not kyc_private.asked_staff(p_selfie_doc) then
    why := array['no_colors'];
  end if;

  if why <> '{}' then
    if not cfg.enabled then
      why := why || 'off'::text;
      res := 'staff';
    elsif kyc_private.failed_tries(p_user) >= cfg.max_face_tries then
      why := why || 'tries'::text;
      res := 'staff';
    else
      res := 'reject';
    end if;
  else
    why := kyc_private.staff_reasons(p_user, p_id_doc, p_selfie_doc, p_check);
    res := case when why = '{}' then 'pass' else 'staff' end;
    -- The person can mend it alone: no need for staff (D59).
    if res = 'staff' then
      again := kyc_private.can_mend(p_id_doc, p_selfie_doc, p_check, why);
      if again <> '{}' then
        why := again;
        res := 'reject';
      end if;
    end if;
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
        when 'no_colors' = any (why) then 'The light of your screen did not show on your face. Take the live selfie again indoors, away from sunlight, with a bright screen, and do the color step.'
        when d.id = p_id_doc and 'expired' = any (why) then 'This ID looks expired. Send an ID that is still valid.'
        when d.id = p_id_doc and 'photo' = any (why) then 'The photo of your ID is blurry, or too dark or bright. Take it again in good light: hold still, and no flash or shine on the card.'
        when d.id = p_selfie_doc and 'steps' = any (why) then 'We could not see one of the steps. Take the live selfie again: come closer when the app asks, then turn your head to the side.'
        when d.id = p_id_doc then 'We could not see a face on this photo. Send the side of your ID with your picture, close and clear.'
        else 'We could not see your face well. Take the live selfie again in good light, alone in the picture.' end
    where d.status = 'submitted' and (
      (d.id = p_id_doc and ('mismatch' = any (why) or 'no_face_id' = any (why)
        or 'expired' = any (why) or 'photo' = any (why)))
      or (d.id = p_selfie_doc and ('mismatch' = any (why) or 'no_face_selfie' = any (why) or 'no_colors' = any (why)
        or 'steps' = any (why))));
  end if;
  insert into core.audit_log (actor_id, action, target_type, target_id, detail)
  values (null, 'kyc.face_check', 'profile', p_user::text,
    jsonb_build_object('result', res, 'reasons', why, 'score', v_score, 'evidence', jsonb_build_array(p_id_doc, p_selfie_doc)));
  return res;
end;
$$;

-- ---------------------------------------------------------------- the table for staff
create or replace function kyc_private.check_table(f kyc_private.face_checks)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  cfg core.kyc_auto_settings;
  d jsonb := coalesce(f.detail, '{}');
  g jsonb;
  s jsonb;
  same numeric := (d ->> 'same')::numeric;
  num text := kyc_private.id_number_state(f.id_doc);
  tries int := kyc_private.failed_tries_before(f.user_id, f.created_at);
  steps boolean;
begin
  select * into cfg from core.kyc_auto_settings;
  select c.hints into g from kyc_private.doc_checks c where c.doc_id = f.id_doc;
  select c.hints into s from kyc_private.doc_checks c where c.doc_id = f.selfie_doc;
  steps := (s @> '{"live":{"oval":true,"closer":true,"turn":true}}') is true and (d ->> 'turned')::boolean is not false;
  return jsonb_build_array(
    jsonb_build_object('k', 'id_face', 'v', d -> 'id_face',
      'r', case when (d ->> 'id_face')::boolean then 'pass' else 'fail' end),
    jsonb_build_object('k', 'selfie_face', 'v', d -> 'selfie_face',
      'r', case when (d ->> 'selfie_face')::boolean then 'pass' else 'fail' end),
    jsonb_build_object('k', 'score', 'v', round(f.score::numeric, 2), 'need', cfg.face_pass,
      'r', case when f.score is null or f.score < cfg.face_reject then 'fail' when f.score < cfg.face_pass then 'staff' else 'pass' end),
    jsonb_build_object('k', 'score_more', 'v', (select jsonb_agg(round(x::numeric, 2))
        from unnest(array[d ->> 'id_closer', d ->> 'id_color']) x where x is not null), 'r', 'info'),
    jsonb_build_object('k', 'same', 'v', round(same, 2), 'need', 0.4,
      'r', case when same >= 0.4 then 'pass' else 'staff' end),
    jsonb_build_object('k', 'steps', 'v', steps, 'r', case when steps then 'pass' else 'staff' end),
    jsonb_build_object('k', 'color_face', 'v', round((d ->> 'color_face')::numeric, 2), 'need', 0.03,
      'r', case when (d ->> 'face_follows')::boolean then 'pass'
        when kyc_private.asked_staff(f.selfie_doc) then 'staff' else 'fail' end),
    jsonb_build_object('k', 'color_eyes', 'v', round((d ->> 'color_eyes')::numeric, 2), 'need', 0.05,
      'r', case when (d ->> 'eyes_follow')::boolean then 'pass' when cfg.need_eyes then 'staff' else 'info' end),
    jsonb_build_object('k', 'phone', 'v', kyc_private.phone_state(d), 'os', d #> '{device,os}', 'app', d #> '{device,app}',
      'why', d #> '{device,why}',
      'r', case when kyc_private.phone_state(d) = 'ok' then 'pass' when cfg.need_phone then 'staff' else 'info' end),
    jsonb_build_object('k', 'sharp', 'v', g -> 'sharp', 'r', case when (g ->> 'sharp')::boolean then 'pass' else 'staff' end),
    jsonb_build_object('k', 'bright', 'v', g -> 'bright', 'r', case when (g ->> 'bright')::boolean then 'pass' else 'staff' end),
    jsonb_build_object('k', 'name', 'v', g -> 'name', 'r', case when g ->> 'name' = 'match' then 'pass' else 'staff' end),
    jsonb_build_object('k', 'adult', 'v', g -> 'adult',
      'r', case (g ->> 'adult')::boolean when true then 'pass' when false then 'fail' else 'staff' end),
    -- Many Philippine IDs have no expiry date.
    jsonb_build_object('k', 'expired', 'v', g -> 'expired',
      'r', case (g ->> 'expired')::boolean when true then 'fail' when false then 'pass' else 'info' end),
    jsonb_build_object('k', 'id_number', 'v', num,
      'r', case num when 'read' then 'pass' when 'unread' then 'staff' else 'fail' end),
    jsonb_build_object('k', 'tries', 'v', tries, 'need', cfg.max_face_tries,
      'r', case when tries >= cfg.max_face_tries then 'staff' else 'pass' end),
    jsonb_build_object('k', 'sent_back', 'v', 'sent_back' = any (f.reasons),
      'r', case when 'sent_back' = any (f.reasons) then 'staff' else 'pass' end),
    jsonb_build_object('k', 'number', 'v', kyc_private.number_repeats(f.user_id),
      'r', case when not kyc_private.number_repeats(f.user_id) then 'pass' when cfg.hold_repeat_numbers then 'staff' else 'info' end),
    jsonb_build_object('k', 'ban', 'v', 'ban' = any (f.reasons),
      'r', case when 'ban' = any (f.reasons) then 'fail' else 'pass' end));
end;
$$;
