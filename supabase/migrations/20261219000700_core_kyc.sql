-- Phase 1 task 5: KYC documents for riders and merchants (private bucket).
-- Files are WebP images (D25), converted on the device before upload.
-- JPEG is accepted only as a fallback for browsers that cannot encode WebP
-- (Safari); a later job converts those to WebP.
-- Path rule: kyc/<user id>/<doc type>-<random>.webp

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('kyc', 'kyc', false, 5242880, array['image/webp', 'image/jpeg'])
on conflict (id) do nothing;

create type core.kyc_doc_type as enum (
  'government_id',
  'selfie',
  'drivers_license',
  'vehicle_or_cr',
  'nbi_clearance',
  'business_permit',
  'dti_or_sec',
  'bir_2303',
  'storefront_photo'
);

create type core.kyc_status as enum ('submitted', 'approved', 'rejected');

create table core.kyc_documents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  doc_type core.kyc_doc_type not null,
  storage_path text not null unique,
  status core.kyc_status not null default 'submitted',
  reviewer_id uuid references auth.users (id),
  reviewed_at timestamptz,
  review_note text check (char_length(review_note) <= 300),
  created_at timestamptz not null default now(),
  check (storage_path like user_id::text || '/%')
);

create index kyc_documents_user_idx on core.kyc_documents (user_id);
create index kyc_documents_pending_idx on core.kyc_documents (created_at) where status = 'submitted';

alter table core.kyc_documents enable row level security;

-- Owners see their documents and add new ones while pending; they never
-- approve. Review happens in an Edge Function with the admin role check.
create policy kyc_owner_select on core.kyc_documents
  for select to authenticated using (user_id = (select auth.uid()));
create policy kyc_owner_insert on core.kyc_documents
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'submitted'
    and reviewer_id is null
    and reviewed_at is null
    and exists (
      select 1 from core.profiles p
      where p.id = (select auth.uid())
        and p.role in ('delivery_rider', 'merchant')
        and p.status in ('pending_review', 'active')
    )
  );

grant select, insert on core.kyc_documents to authenticated;
grant all on core.kyc_documents to service_role;

-- Storage: owners upload and read only inside their own folder.
create policy kyc_upload_own on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'kyc'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy kyc_read_own on storage.objects
  for select to authenticated
  using (
    bucket_id = 'kyc'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
