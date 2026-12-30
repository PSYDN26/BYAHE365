-- B365-092: every picture people send is WebP. The apps convert on the device
-- (Safari too, with our own encoder), so the photo buckets take nothing else.
-- Pictures that are already stored stay and still open.
update storage.buckets set allowed_mime_types = array['image/webp']
where id in ('kyc', 'media', 'chat', 'deposit-qr', 'place-photos');

do $$
declare b text; n int;
begin
  for b, n in
    select bucket_id, count(*) from storage.objects
    where bucket_id in ('kyc', 'media', 'chat', 'deposit-qr', 'place-photos')
      and coalesce(metadata->>'mimetype', '') <> 'image/webp'
    group by 1 order by 1
  loop
    raise notice 'webp_only: % old pictures in % are not WebP', n, b;
  end loop;
end $$;
