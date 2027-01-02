import json
import unittest

from osm_to_streets import numbers, streets

LINE = {"type": "LineString", "coordinates": [[121.18, 13.41], [121.19, 13.42]]}
PT = {"type": "Point", "coordinates": [121.18, 13.41]}


def feat(fid, geom, tags):
    return "\x1e" + json.dumps({"type": "Feature", "id": fid, "geometry": geom, "properties": tags})


class StreetsTest(unittest.TestCase):
    def test_keeps_named_roads_only(self):
        rows = streets([
            feat("w1", LINE, {"highway": "residential", "name": "Rizal Street"}),
            feat("w2", LINE, {"highway": "residential"}),
            feat("w3", LINE, {"highway": "proposed", "name": "Future Road"}),
            feat("n4", PT, {"highway": "bus_stop", "name": "Stop"}),
            feat("w5", {"type": "Polygon", "coordinates": [LINE["coordinates"]]},
                 {"highway": "service", "name": "Loop"}),
        ])
        self.assertEqual([r["name"] for r in rows], ["Rizal Street", "Loop"])
        self.assertEqual(rows[0]["line"], [[121.18, 13.41], [121.19, 13.42]])

    def test_house_numbers_without_names(self):
        rows = numbers([
            feat("n1", PT, {"addr:housenumber": "12", "addr:street": "Rizal Street", "name": "Juan"}),
            feat("n2", PT, {"addr:street": "Rizal Street"}),
        ])
        self.assertEqual(rows, [{"id": "n1", "number": "12", "lat": 13.41, "lng": 121.18, "street": "Rizal Street"}])


if __name__ == "__main__":
    unittest.main()
