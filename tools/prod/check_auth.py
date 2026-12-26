#!/usr/bin/env python3
"""Check a Supabase auth config (Management API JSON) against BYAHE365 launch rules.

Usage: python tools/prod/check_auth.py auth.json   (exit 1 on any failure)
Prints only names and pass/fail, never values that could be secrets.
"""
import json
import sys

# (key, test, what it should be)
RULES = [
    ("external_phone_enabled", lambda v: v is True, "phone sign-in on"),
    ("disable_signup", lambda v: v is not True, "sign-up open (phone; email is closed in the database)"),
    ("sms_otp_length", lambda v: v == 6, "6-digit SMS code"),
    ("sms_otp_exp", lambda v: isinstance(v, int) and 60 <= v <= 600, "SMS code expires in 1-10 min"),
    ("hook_custom_access_token_enabled", lambda v: v is True, "access token hook on (roles in JWT)"),
    ("hook_custom_access_token_uri", lambda v: isinstance(v, str) and v.endswith("/core/custom_access_token_hook"), "hook = core.custom_access_token_hook"),
    ("hook_send_sms_enabled", lambda v: v is True, "Send SMS hook on (sms-send)"),
    ("hook_send_sms_uri", lambda v: isinstance(v, str) and v.endswith("/functions/v1/sms-send"), "hook = sms-send function"),
    ("mfa_totp_enroll_enabled", lambda v: v is True, "TOTP MFA for staff"),
    ("mfa_totp_verify_enabled", lambda v: v is True, "TOTP MFA verify"),
    ("refresh_token_rotation_enabled", lambda v: v is True, "refresh token rotation"),
    ("mailer_autoconfirm", lambda v: v is not True, "no auto-confirmed public email accounts"),
]


def check(cfg: dict) -> list[str]:
    failures = []
    for key, ok, want in RULES:
        good = key in cfg and ok(cfg[key])
        print(f"{'ok ' if good else 'BAD'} {key}: should be {want}")
        if not good:
            failures.append(key)
    site = str(cfg.get("site_url") or "")
    if "jpvzoqzzxdulxlvomofe" in site or "staging" in site or "localhost" in site:
        print("BAD site_url points at staging or localhost")
        failures.append("site_url")
    else:
        print("ok  site_url is not staging/localhost")
    return failures


if __name__ == "__main__":
    bad = check(json.load(open(sys.argv[1])))
    if bad:
        print(f"::error::{len(bad)} auth setting(s) not ready: {', '.join(bad)}")
        sys.exit(1)
    print("Auth settings ready for launch.")
