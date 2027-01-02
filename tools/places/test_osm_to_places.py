import json
import unittest

from osm_to_places import convert


def feat(fid, geom, **tags):
    return "\x1e" + json.dumps({"type": "Feature", "id": fid, "geometry": geom, "properties": tags})


PT = {"type": "Point", "coordinates": [121.18, 13.41]}


class ConvertTest(unittest.TestCase):
    def test_keeps_named_places_with_category(self):
        rows = convert([
            feat("n1", PT, name="Jollibee", amenity="fast_food", alt_name="JB Bayanan"),
            feat("n2", PT, amenity="cafe"),                         # no name
            feat("w3", PT, name="Bahay ni Juan", building="house"),  # private home
            feat("n4", PT, name="Bench", amenity="bench"),
            feat("n5", PT, name="Lalud", place="village"),
            feat("n1", PT, name="Duplicate", amenity="cafe"),
        ])
        self.assertEqual([r["id"] for r in rows], ["n1", "n5"])
        self.assertEqual(rows[0]["category"], "fast_food")
        self.assertEqual(rows[0]["alt"], "JB Bayanan")
        self.assertEqual(rows[1]["category"], "village")

    def test_polygon_centre(self):
        poly = {"type": "Polygon", "coordinates": [[[121.0, 13.0], [121.2, 13.0], [121.2, 13.2], [121.0, 13.2]]]}
        row = convert([feat("w9", poly, name="Calapan Central School", amenity="school")])[0]
        self.assertAlmostEqual(row["lat"], 13.1)
        self.assertAlmostEqual(row["lng"], 121.1)

    def test_odd_category_is_cleaned(self):
        row = convert([feat("n7", PT, name="Shop", shop="Sari Sari;general")])[0]
        self.assertEqual(row["category"], "sari_sari")


if __name__ == "__main__":
    unittest.main()
