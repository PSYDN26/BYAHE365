"""python -m unittest tools/push/test_write_web_sw.py"""
import json
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import write_web_sw  # noqa: E402

FULL = {
    "FIREBASE_API_KEY": "AIza-test",
    "FIREBASE_PROJECT_ID": "byahe365-test",
    "FIREBASE_SENDER_ID": "123",
    "FIREBASE_APP_ID_WEB": "1:123:web:abc",
}


class WriteSwTest(unittest.TestCase):
    def test_off_without_firebase(self):
        self.assertIsNone(write_web_sw.render({"STAGE": "staging"}))
        self.assertIsNone(write_web_sw.render({**FULL, "FIREBASE_APP_ID_WEB": ""}))

    def test_written_with_values(self):
        text = write_web_sw.render(FULL)
        self.assertIn('"projectId": "byahe365-test"', text)
        self.assertIn("firebase-messaging-compat.js", text)
        self.assertIn("/#/orders/", text)

    def test_tap_listener_comes_before_the_sdk(self):
        # The SDK stops listeners added after its own, so a tap would do nothing.
        text = write_web_sw.render(FULL)
        self.assertLess(text.index("'notificationclick'"), text.index("importScripts("))
        for app in ("customer", "web"):
            page = pathlib.Path(__file__).parents[2] / "apps" / app / "web" / "index.html"
            self.assertIn("byaheOpen", page.read_text())

    def test_main_writes_and_removes(self):
        with tempfile.TemporaryDirectory() as d:
            env = pathlib.Path(d, "env.json")
            env.write_text(json.dumps(FULL))
            write_web_sw.main(["x", str(env), d])
            sw = pathlib.Path(d, "firebase-messaging-sw.js")
            self.assertTrue(sw.exists())
            env.write_text("{}")
            write_web_sw.main(["x", str(env), d])
            self.assertFalse(sw.exists())


if __name__ == "__main__":
    unittest.main()
