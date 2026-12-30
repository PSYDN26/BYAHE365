-- pgTAP: fee rule (must equal the app's FeeRule tests) and quotes.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select plan(9);

select is((core.compute_fee('food', 0)).fee_centavos, 4900, '0 km = base fee');
select is((core.compute_fee('food', 2000)).fee_centavos, 4900, '2.0 km = base fee');
select is((core.compute_fee('food', 2001)).fee_centavos, 5100, '2.001 km -> 0.1 km extra -> 50.20 -> rounds up to 51');
select is((core.compute_fee('food', 5000)).fee_centavos, 8500, '5 km = 49 + 3x12 = 85');
select is((core.compute_fee('express', 5000, 'large')).fee_centavos, 13500, 'large parcel adds 50');
select is((core.compute_fee('food', 5000)).rider_pay_centavos, 8500, 'the rider gets the whole fee');
select throws_ok($$select core.compute_fee('food', 99999)$$, '22023', null, 'too far is refused');

insert into auth.users (id, phone) values ('00000000-0000-0000-0000-0000000000e1', '639170000021');
-- Calapan City hall to Calapan port (both inside Oriental Mindoro)
select is((core.create_fee_quote('00000000-0000-0000-0000-0000000000e1', 'food', 'small', 13.4115, 121.1803, 13.4235, 121.1966, 3100, 480, 'abc', '{}')).fee_centavos, 6300, 'quote stores server fee');
-- Manila is outside
select throws_ok($$select core.create_fee_quote('00000000-0000-0000-0000-0000000000e1', 'food', 'small', 14.5995, 120.9842, 13.4235, 121.1966, 3100, 480, 'abc', '{}')$$, '22023', null, 'outside service area refused');

select * from finish();
rollback;
