import pathlib
import unittest
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parents[2]
MAIN_MANIFEST = ROOT / "app" / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
DEBUG_MANIFEST = ROOT / "app" / "android" / "app" / "src" / "debug" / "AndroidManifest.xml"
DEBUG_NETWORK_CONFIG = (
    ROOT
    / "app"
    / "android"
    / "app"
    / "src"
    / "debug"
    / "res"
    / "xml"
    / "network_security_config.xml"
)
ANDROID_NS = "http://schemas.android.com/apk/res/android"
ANDROID = f"{{{ANDROID_NS}}}"


class AppAndroidConfigTest(unittest.TestCase):
    def _parse(self, path):
        self.assertTrue(path.is_file(), f"missing {path.relative_to(ROOT)}")
        return ET.parse(path).getroot()

    def test_release_main_manifest_declares_internet_permission(self):
        root = self._parse(MAIN_MANIFEST)
        permissions = {
            element.get(f"{ANDROID}name")
            for element in root.findall("uses-permission")
        }
        self.assertIn("android.permission.INTERNET", permissions)

    def test_release_main_manifest_does_not_relax_cleartext(self):
        root = self._parse(MAIN_MANIFEST)
        application = root.find("application")
        self.assertIsNotNone(application)
        self.assertNotEqual(
            application.get(f"{ANDROID}usesCleartextTraffic"), "true"
        )
        self.assertIsNone(application.get(f"{ANDROID}networkSecurityConfig"))

    def test_debug_only_network_config_allows_loopback_cleartext(self):
        debug_root = self._parse(DEBUG_MANIFEST)
        debug_application = debug_root.find("application")
        self.assertIsNotNone(debug_application)
        self.assertEqual(
            debug_application.get(f"{ANDROID}networkSecurityConfig"),
            "@xml/network_security_config",
        )

        config_root = self._parse(DEBUG_NETWORK_CONFIG)
        base_config = config_root.find("base-config")
        self.assertIsNotNone(base_config)
        self.assertNotEqual(
            base_config.get("cleartextTrafficPermitted"), "true"
        )

        loopback = {"localhost", "127.0.0.1", "::1"}
        cleartext_domains = set()
        for domain_config in config_root.findall("domain-config"):
            if domain_config.get("cleartextTrafficPermitted") != "true":
                continue
            for domain in domain_config.findall("domain"):
                cleartext_domains.add((domain.text or "").strip())
        self.assertTrue(cleartext_domains)
        self.assertLessEqual(cleartext_domains, loopback)


if __name__ == "__main__":
    unittest.main()
