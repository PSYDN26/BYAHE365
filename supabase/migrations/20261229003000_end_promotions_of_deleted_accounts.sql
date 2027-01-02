-- B365-060: promotions of a store whose owner deleted the account.
--
-- Before: core.delete_account paused the store but left its promotions
-- 'active', so staff still saw them as running.
--
-- Now a trigger ends them when a profile becomes 'deleted', whichever code
-- marks it. They are ended, not deleted: past order lines point at them, and
-- an ended promotion can never start again (food.set_promotion_status).
-- The staff list leaves out every promotion of a deleted owner's store.

create or replace function food.end_promotions_of_deleted_owner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update food.promotions p set status = 'ended'
  from food.stores s
  where s.id = p.store_id and s.owner_id = new.id and p.status <> 'ended';
  return new;
end;
$$;
revoke all on function food.end_promotions_of_deleted_owner() from public, anon, authenticated;

create trigger profiles_end_promotions
  after update of status on core.profiles
  for each row when (new.status = 'deleted' and old.status is distinct from new.status)
  execute function food.end_promotions_of_deleted_owner();

-- Accounts deleted before this migration.
update food.promotions p set status = 'ended'
from food.stores s join core.profiles o on o.id = s.owner_id
where s.id = p.store_id and o.status = 'deleted' and p.status <> 'ended';

-- As in 20261226003000, without the stores of deleted owners.
create or replace function food.admin_promotions()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform core.require_staff(1);
  return (select coalesce(jsonb_agg(food.promotion_row(p) || jsonb_build_object('store_name', s.name)
      order by p.created_at desc), '[]')
    from food.promotions p join food.stores s on s.id = p.store_id
    where (p.status <> 'ended' or p.ends_on > food.manila_today() - 30)
      and not exists (select 1 from core.profiles o where o.id = s.owner_id and o.status = 'deleted'));
end;
$$;
revoke all on function food.admin_promotions() from public, anon;
grant execute on function food.admin_promotions() to authenticated;
