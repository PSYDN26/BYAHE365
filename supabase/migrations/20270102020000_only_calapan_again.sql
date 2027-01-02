-- B365-114 (Sherwin, 2027-01-02): take orders only in Calapan City again.
-- The 14 towns stay in core.service_areas, switched off. To open one, staff
-- switch it on in Service areas: its barangays can then be chosen at once.

-- Which town an area is for. Null = an area staff drew by hand.
alter table core.service_areas
  add column town_code text unique references core.psgc (code);
update core.service_areas a set town_code = c.code
from core.psgc c
where c.parent_code = '1705200000' and c.name = a.name;

-- The address forms offer the towns whose area is on.
create function core.town_follows_area()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update core.psgc set in_service = new.is_active
  where (code = new.town_code or parent_code = new.town_code)
    and in_service <> new.is_active;
  return null;
end;
$$;
revoke all on function core.town_follows_area() from public, anon, authenticated;

create trigger town_follows_area
after insert or update of is_active, town_code on core.service_areas
for each row when (new.town_code is not null)
execute function core.town_follows_area();

update core.service_areas set is_active = (town_code = '1705205000') where town_code is not null;
