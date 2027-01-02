-- Close public email sign-up (Dec 24). Customers, riders and merchants
-- sign up with a mobile number and SMS code. Email sign-in stays for staff,
-- whose accounts the staff-setup function creates: an email-only account is
-- allowed only while an open staff invite (code checked first) exists for
-- that email. GoTrue saves app_metadata after the insert, so it can't be used.
-- Note: staff users made in the Supabase dashboard are refused now; use the
-- staff set-up code (User management > Add staff) instead.
create or replace function core.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  wanted text := new.raw_user_meta_data ->> 'signup_as';
  chosen core.app_role := 'customer';
  first_status core.account_status := 'active';
  name text := nullif(btrim(new.raw_user_meta_data ->> 'display_name'), '');
begin
  -- Phone only for the public (Dec 24, before Play launch). An account with
  -- no phone needs an open staff invite for its email (staff set-up).
  if coalesce(new.phone, '') = '' and not exists (
       select 1 from core.staff_invites i
       where i.email = lower(btrim(coalesce(new.email, '')))
         and i.used_at is null and i.expires_at > now()) then
    raise exception 'email_signup_closed' using errcode = '42501',
      hint = 'Sign up with a mobile number. Staff use their set-up code.';
  end if;

  -- Partner sign-up only asks for a role; it starts in pending_review.
  -- Staff roles are never set here.
  if wanted in ('delivery_rider', 'merchant') then
    chosen := wanted::core.app_role;
    first_status := 'pending_review';
  end if;

  insert into core.profiles (id, phone, role, status, display_name)
  values (
    new.id,
    case when new.phone is null or new.phone = '' then null
         else '+' || ltrim(new.phone, '+') end,
    chosen,
    'active',
    left(name, 80)
  );
  insert into core.account_roles (user_id, role, status) values (new.id, chosen, first_status);
  return new;
end;
$$;
revoke all on function core.handle_new_user() from public, anon, authenticated;
