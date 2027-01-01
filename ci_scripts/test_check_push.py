"""python3 ci_scripts/test_check_push.py"""

import pathlib
import plistlib
import re
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
VARIANT = ROOT / "Components/Variants/WitlyDev"
GOOD_INFO = {"WitlyPushGateway": "https://push.dev.agchat.uk"}
GOOD_ENTITLEMENTS = {"aps-environment": "development"}


class CheckPushTests(unittest.TestCase):
    def check(self, info: dict, entitlements: dict) -> tuple[int, str]:
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for name, content in (("Info.plist", info), ("App.entitlements", entitlements)):
                path = pathlib.Path(folder, name)
                path.write_bytes(plistlib.dumps(content))
                paths.append(str(path))
            result = subprocess.run([sys.executable, ROOT / "ci_scripts/check_push.py", *paths], capture_output=True, text=True)
            return result.returncode, result.stdout

    def test_both_there(self):
        self.assertEqual(self.check(GOOD_INFO, GOOD_ENTITLEMENTS), (0, ""))
        self.assertEqual(self.check(GOOD_INFO, {"aps-environment": "production"}), (0, ""))

    def test_gateway_missing_or_another(self):
        for info in ({}, {"WitlyPushGateway": ""}, {"WitlyPushGateway": "https://matrix.org"}):
            code, text = self.check(info, GOOD_ENTITLEMENTS)
            self.assertEqual(code, 1)
            self.assertIn("error: Push: WitlyPushGateway", text)

    def test_permission_missing(self):
        code, text = self.check(GOOD_INFO, {})
        self.assertEqual(code, 1)
        self.assertIn("error: Push: aps-environment", text)

    def test_the_variant_has_both_and_the_normal_app_neither(self):
        # XcodeGen writes this file again from witly-dev.yml.
        self.assertEqual(plistlib.loads((VARIANT / "WitlyDev.entitlements").read_bytes()).get("aps-environment"), "development")
        variant = (VARIANT / "witly-dev.yml").read_text()
        self.assertRegex(variant, r"(?m)^  WITLY_PUSH_GATEWAY: https://push\.dev\.agchat\.uk$")
        self.assertRegex(variant, r"(?m)^        aps-environment: development$")
        self.assertIn("ci_scripts/check_push.py", variant)

        self.assertNotIn("aps-environment", plistlib.loads((ROOT / "ElementX/SupportingFiles/ElementX.entitlements").read_bytes()))
        for path in ("project.yml", "app.yml", "ElementX/SupportingFiles/target.yml", "ElementX.xcodeproj/project.xcproj"):
            self.assertIsNone(re.search(r"^\s*\"?(WITLY_PUSH_GATEWAY|aps-environment)\"?\s*:", (ROOT / path).read_text(), re.MULTILINE), path)

    def test_the_variant_has_the_normal_apps_other_entitlements(self):
        normal = plistlib.loads((ROOT / "ElementX/SupportingFiles/ElementX.entitlements").read_bytes())
        self.assertEqual(plistlib.loads((VARIANT / "WitlyDev.entitlements").read_bytes()), normal | GOOD_ENTITLEMENTS)


if __name__ == "__main__":
    unittest.main()
