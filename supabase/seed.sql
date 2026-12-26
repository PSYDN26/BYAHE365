-- Local stack only (`supabase db reset --local` / `supabase start`).
-- Never run on staging or production: `supabase db push` does not load it.

-- No-op Send SMS hook for the local stack (config.jsonc auth.hook.send_sms).
-- No message leaves the machine; use the auth.sms.test_otp numbers.
create or replace function public.local_send_sms_hook(event jsonb)
returns jsonb
language sql
as $$ select '{}'::jsonb $$;
grant execute on function public.local_send_sms_hook(jsonb) to supabase_auth_admin;
revoke execute on function public.local_send_sms_hook(jsonb) from public, anon, authenticated;

-- One sample live restaurant with categories and a small menu, for UI checks.
insert into auth.users (id, instance_id, aud, role, phone, created_at, updated_at,
  raw_app_meta_data, raw_user_meta_data)
values ('5eed0000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
  'authenticated', 'authenticated', '639179990001', now(), now(), '{}', '{}')
on conflict do nothing;

insert into food.stores (id, owner_id, kind, status, name, description, street,
  barangay_code, location, prep_minutes, rating_avg, rating_count)
select '5eed0000-0000-0000-0000-0000000005e1', '5eed0000-0000-0000-0000-000000000001',
  'restaurant', 'live', 'Kusina ni Aling Nena', 'Home-style Filipino meals.',
  'J.P. Rizal St.', (select code from core.psgc where in_service limit 1),
  extensions.st_point(121.18, 13.41)::extensions.geography, 20, 4.7, 120
on conflict do nothing;

insert into food.store_hours (store_id, weekday, opens, closes)
select '5eed0000-0000-0000-0000-0000000005e1', d, '00:00', '23:59:59'
from generate_series(0, 6) d
on conflict do nothing;

insert into food.store_category_links (store_id, category_id)
select '5eed0000-0000-0000-0000-0000000005e1', id
from food.store_categories order by sort limit 2
on conflict do nothing;

insert into food.menu_categories (id, store_id, name, sort) values
  ('5eed0000-0000-0000-0000-0000000000c1', '5eed0000-0000-0000-0000-0000000005e1', 'Rice meals', 0),
  ('5eed0000-0000-0000-0000-0000000000c2', '5eed0000-0000-0000-0000-0000000005e1', 'Drinks', 1)
on conflict do nothing;

insert into food.menu_items (store_id, category_id, name, description, price_centavos,
  is_available, sort) values
  ('5eed0000-0000-0000-0000-0000000005e1', '5eed0000-0000-0000-0000-0000000000c1',
   'Chicken adobo', 'With rice and egg', 12000, true, 0),
  ('5eed0000-0000-0000-0000-0000000005e1', '5eed0000-0000-0000-0000-0000000000c1',
   'Pork sinigang', 'Sour tamarind soup', 15000, false, 1),
  ('5eed0000-0000-0000-0000-0000000005e1', '5eed0000-0000-0000-0000-0000000000c2',
   'Calamansi juice', null, 4500, true, 0);
