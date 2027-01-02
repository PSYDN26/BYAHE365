-- B365-084 (Sherwin, 2026-12-30): a selfie from an old app or an old web page
-- has no live steps for the face match, and the person did not read the text
-- that explains it. It went to staff. Now it goes back at once, with what to do.
--
-- The insert itself still works, so the old app shows the reason instead of
-- "Upload failed". Only the selfie: an ID photo from an old app is fine, the
-- new selfie brings the new text.
create function kyc_private.return_old_selfie()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- reviewer_id stays empty: the system did it, so it is not held against the person.
  update core.kyc_documents d set status = 'rejected', reviewed_at = now(),
    review_note = 'This selfie came from an old version. Update the Byahe365 app (or reload the web page), then take the live selfie.'
  where d.id = new.id and d.status = 'submitted';
  return null;
end;
$$;
revoke all on function kyc_private.return_old_selfie() from public, anon, authenticated;

create trigger kyc_return_old_selfie after insert on core.kyc_documents
  for each row when (new.doc_type = 'selfie' and new.notice_version is distinct from 'kyc-v4')
  execute function kyc_private.return_old_selfie();

-- Those that wait for staff now.
update core.kyc_documents d set status = 'rejected', reviewed_at = now(),
  review_note = 'This selfie came from an old version. Update the Byahe365 app (or reload the web page), then take the live selfie.'
where d.doc_type = 'selfie' and d.status = 'submitted' and d.notice_version is distinct from 'kyc-v4';
