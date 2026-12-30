#!/usr/bin/env python3
"""Copy the public legal texts from docs/legal into the apps.

docs/legal is the master. Run this after every change there, from the repo
root: python3 tools/legal_sync.py
The test packages/feature_auth/test/legal_test.dart fails when they differ.
"""

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILES = {
    "01 Terms of Service.md": "terms.md",
    "02 Privacy Policy.md": "privacy.md",
    "03 Rider Partner Agreement.md": "rider-agreement.md",
    "04 Merchant Agreement.md": "merchant-agreement.md",
    "05 Community Rules.md": "community-rules.md",
    "06 Cancellation, Refund and Deposit Policy.md": "refunds.md",
    "07 Data Processing Agreement.md": "data-processing.md",
}

out = ROOT / "packages/feature_auth/assets/legal"
out.mkdir(parents=True, exist_ok=True)
for source, target in FILES.items():
    text = (ROOT / "docs/legal" / source).read_text(encoding="utf-8")
    (out / target).write_text(text, encoding="utf-8", newline="\n")
    print(target)
