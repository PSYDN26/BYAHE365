"""python -m unittest tools/prod/test_prod_tools.py"""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import check_auth  # noqa: E402
import preflight  # noqa: E402

GOOD_ENV = {
    "STAGE": "prod",
    "SUPABASE_URL": "https://abcdefghijklmnop.supabase.co",
    "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_x",
    "MAP_TILE_URL": "https://tiles.example/{z}/{x}/{y}.png",
    "TURNSTILE_SITE_KEY": "0x4AAA",
}
GOOD_AUTH = {
    "external_phone_enabled": True, "disable_signup": False, "sms_otp_length": 6, "sms_otp_exp": 300,
    "hook_custom_access_token_enabled": True, "hook_custom_access_token_uri": "pg-functions://postgres/core/custom_access_token_hook",
    "hook_send_sms_enabled": True, "hook_send_sms_uri": "https://abc.supabase.co/functions/v1/sms-send",
    "mfa_totp_enroll_enabled": True, "mfa_totp_verify_enabled": True, "refresh_token_rotation_enabled": True,
    "mailer_autoconfirm": False, "site_url": "https://app.byahe365.com",
}


class PreflightTest(unittest.TestCase):
    def test_repo_prod_file_is_not_ready_yet(self):
        import json
        env = json.loads(pathlib.Path("env/prod.json").read_text())
        self.assertTrue(preflight.problems(env))

    def test_good(self):
        self.assertEqual(preflight.problems(GOOD_ENV), [])

    def test_staging_and_secret_refused(self):
        bad = {**GOOD_ENV, "SUPABASE_URL": "https://jpvzoqzzxdulxlvomofe.supabase.co",
               "SUPABASE_PUBLISHABLE_KEY": "sb_secret_oops"}
        p = preflight.problems(bad)
        self.assertIn("SUPABASE_URL is the staging project", p)
        self.assertTrue(any("publishable" in x for x in p))


class AuthCheckTest(unittest.TestCase):
    def test_good(self):
        self.assertEqual(check_auth.check(GOOD_AUTH), [])

    def test_bad(self):
        bad = {**GOOD_AUTH, "hook_send_sms_enabled": False, "site_url": "http://localhost:3000"}
        self.assertEqual(sorted(check_auth.check(bad)), ["hook_send_sms_enabled", "site_url"])


if __name__ == "__main__":
    unittest.main()
