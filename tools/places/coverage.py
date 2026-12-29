#!/usr/bin/env python3
"""Read only: how often a pin in Calapan gets a street, house number or landmark,
and whether OSM barangay names agree with our outlines. Prints counts only."""
from load_places import query

# Test pins: mapped public places, i.e. where people really are.
SQL = """
with pins as (
  select p.name, p.category, extensions.st_y(p.location::extensions.geometry) as lat,
    extensions.st_x(p.location::extensions.geometry) as lng
  from core.osm_places p
  join core.barangay_shapes b on extensions.st_covers(b.area, p.location)
  join core.psgc g on g.code = b.code and g.parent_code = '1705205000'
), a as (select pins.*, core.address_at(lat, lng) as j from pins)
select count(*) filter (where category not in ('village', 'hamlet', 'suburb', 'neighbourhood', 'quarter')) as pins,
  count(*) filter (where j ->> 'street' is not null and category not in ('village', 'hamlet', 'suburb', 'neighbourhood', 'quarter')) as with_street,
  count(*) filter (where j ->> 'house_number' is not null and category not in ('village', 'hamlet', 'suburb', 'neighbourhood', 'quarter')) as with_house_number,
  count(*) filter (where category in ('village', 'suburb', 'quarter') and exists (
    select 1 from core.psgc g where g.parent_code = '1705205000' and lower(g.name) = lower(a.name))) as barangay_nodes,
  count(*) filter (where category in ('village', 'suburb', 'quarter') and exists (
    select 1 from core.psgc g where g.parent_code = '1705205000' and lower(g.name) = lower(a.name)
      and a.j -> 'barangays' ? g.code)) as barangay_nodes_that_agree
from a
"""

if __name__ == "__main__":
    print(query(SQL))
