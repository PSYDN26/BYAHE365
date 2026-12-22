import json
import unittest

from overture_to_places import convert


def feat(fid, name, conf=0.9, cat="cafe", geom=None):
    props = {"id": fid, "names": {"primary": name}, "categories": {"primary": cat}, "confidence": conf}
    return json.dumps({"type": "Feature", "geometry": geom or {"type": "Point", "coordinates": [121.17, 13.40]},
                       "properties": props})


class OvertureTest(unittest.TestCase):
    def test_keeps_confident_named_points(self):
        rows = convert([
            feat("08f1", "Kape ni Juan"),
            feat("08f2", "Low confidence", conf=0.2),
            feat("08f3", "X"),
            feat("08f1", "Duplicate"),
            feat("08f4", "Polygon", geom={"type": "Polygon", "coordinates": []}),
        ])
        self.assertEqual([r["id"] for r in rows], ["08f1"])
        self.assertEqual(rows[0]["category"], "cafe")
        self.assertEqual(rows[0]["lat"], 13.4)

    def test_names_as_json_text(self):
        line = json.dumps({"type": "Feature", "geometry": {"type": "Point", "coordinates": [121.1, 13.4]},
                           "properties": {"id": "abc1", "names": json.dumps({"primary": "Jollibee"})}})
        self.assertEqual(convert([line])[0]["name"], "Jollibee")


if __name__ == "__main__":
    unittest.main()
