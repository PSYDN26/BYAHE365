-- pgTAP: photo buckets take WebP only (B365-092).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(2);
select results_eq(
  $$select id::text from storage.buckets where allowed_mime_types = array['image/webp'] order by id::text collate "C"$$,
  $$values ('chat'), ('deposit-qr'), ('kyc'), ('media'), ('place-photos')$$,
  'the five photo buckets take WebP only');
-- A new photo bucket must follow the same rule.
select is_empty(
  $$select id from storage.buckets where exists (select 1 from unnest(allowed_mime_types) t where t like 'image/%' and t <> 'image/webp')$$,
  'no bucket takes another picture type');
select * from finish();
rollback;
