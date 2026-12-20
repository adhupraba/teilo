import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tools" / "check_app_licences.py"
REPO_NOTICES = ROOT / "app" / "assets" / "third_party_notices.json"
REPO_PUBSPEC = ROOT / "app" / "pubspec.yaml"
REPO_EXCLUSIONS = ROOT / "tools" / "app-licence-exclusions.json"
ALLOWED = {
    "MIT",
    "Apache-2.0",
    "BSD-2-Clause",
    "BSD-3-Clause",
    "ISC",
    "OFL-1.1",
}

MIT_TEXT = (
    "MIT License\n\nCopyright (c) 2024 Example\n\n"
    "Permission is hereby granted, free of charge, to any person obtaining a copy "
    "of this software and associated documentation files (the \"Software\"), to deal "
    "in the Software without restriction, including without limitation the rights "
    "to use, copy, modify, merge, publish, distribute, sublicense, and/or sell "
    "copies of the Software, and to permit persons to whom the Software is "
    "furnished to do so.\n\nTHE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY.\n"
)
BSD3_TEXT = (
    "Copyright 2024 Example\n\nRedistribution and use in source and binary forms, "
    "with or without modification, are permitted provided that the following "
    "conditions are met:\n\nRedistributions of source code must retain the above "
    "copyright notice.\nRedistributions in binary form must reproduce the above "
    "copyright notice.\nNeither the name of Example nor the names of its "
    "contributors may be used to endorse or promote products.\n"
)
APACHE_TEXT = (
    "Apache License\nVersion 2.0, January 2004\n"
    "http://www.apache.org/licenses/\n\nTERMS AND CONDITIONS\n"
)
OFL_TEXT = (
    "Copyright 2020 The Example Project Authors\n\n"
    "This Font Software is licensed under the SIL Open Font License, Version 1.1.\n"
    "This license is copied below, and is also available with a FAQ at: "
    "http://scripts.sil.org/OFL\n"
)
ISC_TEXT = (
    "ISC License\n\nCopyright (c) 2026 Lucide Icons and Contributors\n\n"
    "Permission to use, copy, modify, and/or distribute this software for any "
    "purpose with or without fee is hereby granted, provided that the above "
    "copyright notice and this permission notice appear in all copies.\n\n"
    "THE SOFTWARE IS PROVIDED \"AS IS\" AND THE AUTHOR DISCLAIMS ALL WARRANTIES.\n"
)
MPL_TEXT = (
    "Mozilla Public License Version 2.0\n==================================\n\n"
    "1. Definitions\n--------------\n"
)


def write_file(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


class LicenceFixture:
    def __init__(self, root):
        self.root = root
        self.app = root / "app"
        self.packages = root / "packages"
        self.graph_packages = {}
        self.lock_entries = {}
        self.output = self.app / "assets" / "third_party_notices.json"
        self.add_package("teilo", pubspec="name: teilo\n", license_text=None)
        self.add_font("Archivo", OFL_TEXT)
        write_file(self.app / "assets/licenses/Lucide-ISC.txt", ISC_TEXT)

    def add_package(
        self,
        name,
        *,
        pubspec=None,
        license_text="MIT",
        license_name="LICENSE",
        file_name=None,
    ):
        directory = self.packages / name
        if pubspec is None:
            pubspec = f"name: {name}\nversion: 1.0.0\n"
        write_file(directory / "pubspec.yaml", pubspec)
        if license_text is not None:
            if license_text == "MIT":
                license_text = MIT_TEXT
            elif license_text == "BSD-3":
                license_text = BSD3_TEXT
            elif license_text == "Apache-2.0":
                license_text = APACHE_TEXT
            elif license_text == "ISC":
                license_text = ISC_TEXT
            elif license_text == "MPL-2.0":
                license_text = MPL_TEXT
            write_file(directory / license_name, license_text)
        self.graph_packages[name] = {
            "name": name,
            "version": "1.0.0",
            "dependencies": [],
        }
        self.lock_entries[name] = {
            "dependency": "transitive",
            "source": "hosted",
            "version": "1.0.0",
        }
        return directory

    def add_font(self, name, license_text):
        write_file(self.app / f"assets/fonts/OFL-{name}.txt", license_text)
        write_file(self.app / f"assets/fonts/{name}-Variable.ttf", "font")

    def write_manifests(self, root_dependencies=None, root_dev=None):
        root_dependencies = root_dependencies or []
        root_dev = root_dev or []
        self.graph_packages["teilo"] = {
            "name": "teilo",
            "version": "1.0.0+1",
            "dependencies": root_dependencies,
            "devDependencies": root_dev,
        }
        graph = {
            "roots": ["teilo"],
            "packages": list(self.graph_packages.values()),
        }
        write_file(
            self.app / ".dart_tool/package_graph.json",
            json.dumps(graph, indent=2) + "\n",
        )
        packages = []
        for name in sorted(self.graph_packages):
            packages.append(
                {
                    "name": name,
                    "rootUri": (self.packages / name).resolve().as_uri(),
                    "packageUri": "lib/",
                }
            )
        write_file(
            self.app / ".dart_tool/package_config.json",
            json.dumps({"configVersion": 2, "packages": packages}, indent=2)
            + "\n",
        )
        lock_lines = ["packages:"]
        for name in sorted(self.lock_entries):
            entry = self.lock_entries[name]
            lock_lines.extend(
                [
                    f"  {name}:",
                    f'    dependency: "{entry["dependency"]}"',
                    "    description:",
                    f"      name: {name}",
                    '      url: "https://pub.dev"',
                    f'    source: {entry["source"]}',
                    f'    version: "{entry["version"]}"',
                ]
            )
        write_file(self.app / "pubspec.lock", "\n".join(lock_lines) + "\n")

    def write_spdx_map(self, entries):
        path = self.root / "spdx_map.json"
        write_file(path, json.dumps(entries, indent=2) + "\n")
        return path


def run_checker(fixture, *extra, spdx_map=None, output=None):
    args = [
        sys.executable,
        str(SCRIPT),
        "--app-root",
        str(fixture.app),
        "--spdx-map",
        str(spdx_map if spdx_map else fixture.write_spdx_map({})),
    ]
    if output is not None:
        args.extend(["--output", str(output)])
    args.extend(extra)
    return subprocess.run(args, capture_output=True, text=True, check=False)


def load_notices(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    return data["notices"]


class AppLicenceCheckerTest(unittest.TestCase):
    def test_script_is_executable(self):
        self.assertTrue(SCRIPT.is_file(), "missing app licence script")
        self.assertTrue(os.access(SCRIPT, os.X_OK))

    def test_passes_allowlisted_runtime_packages_and_ignores_dev_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime_mit", license_text="MIT")
            fixture.add_package("runtime_bsd", license_text="BSD-3")
            fixture.add_package("runtime_apache", license_text="Apache-2.0")
            fixture.add_package(
                "dev_proprietary",
                license_text="All rights reserved. Proprietary.",
            )
            fixture.add_package("dev_missing", license_text=None)
            fixture.write_manifests(
                root_dependencies=[
                    "runtime_mit",
                    "runtime_bsd",
                    "runtime_apache",
                ],
                root_dev=["dev_proprietary", "dev_missing"],
            )
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertTrue(fixture.output.is_file())
            notices = load_notices(fixture.output)
            by_package = {n["package"]: n for n in notices}
            for name in ("runtime_mit", "runtime_bsd", "runtime_apache"):
                self.assertIn(name, by_package)
                for field in ("package", "name", "licence", "source"):
                    self.assertIn(field, by_package[name])
                self.assertIn(by_package[name]["licence"], ALLOWED)
            self.assertEqual(by_package["runtime_mit"]["licence"], "MIT")
            self.assertEqual(by_package["runtime_bsd"]["licence"], "BSD-3-Clause")
            self.assertEqual(by_package["runtime_apache"]["licence"], "Apache-2.0")
            self.assertNotIn("dev_proprietary", by_package)
            self.assertNotIn("dev_missing", by_package)
            fonts = [
                n
                for n in notices
                if n.get("kind") == "font" or n["package"] == "Archivo"
            ]
            self.assertTrue(fonts)
            self.assertEqual(fonts[0]["licence"], "OFL-1.1")
            self.assertEqual(fonts[0]["source"], "assets/fonts/OFL-Archivo.txt")
            lucide = [n for n in notices if n["licence"] == "ISC"]
            self.assertTrue(lucide)
            self.assertEqual(lucide[0]["source"], "assets/licenses/Lucide-ISC.txt")
            self.assertIn(
                "Lucide",
                lucide[0]["name"] + lucide[0]["package"],
            )

    def test_output_is_deterministic_and_check_mode_verifies_up_to_date(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.write_manifests(root_dependencies=["runtime"])
            first = run_checker(fixture)
            self.assertEqual(first.returncode, 0, first.stdout + first.stderr)
            first_bytes = fixture.output.read_bytes()
            second = run_checker(fixture)
            self.assertEqual(second.returncode, 0, second.stdout + second.stderr)
            self.assertEqual(first_bytes, fixture.output.read_bytes())

            checked = run_checker(fixture, "--check")
            self.assertEqual(checked.returncode, 0, checked.stdout + checked.stderr)

            modified = fixture.output.read_text(encoding="utf-8") + "\n"
            fixture.output.write_text(modified, encoding="utf-8")
            stale = run_checker(fixture, "--check")
            self.assertEqual(stale.returncode, 1, stale.stdout + stale.stderr)
            self.assertIn("out of date", stale.stdout + stale.stderr)
            self.assertEqual(fixture.output.read_text(encoding="utf-8"), modified)

            fixture.output.unlink()
            missing = run_checker(fixture, "--check")
            self.assertEqual(missing.returncode, 1, missing.stdout + missing.stderr)

    def test_fails_on_unknown_licence_text(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("mystery", license_text="All rights reserved.")
            fixture.write_manifests(root_dependencies=["mystery"])
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("mystery", output)
            self.assertFalse(fixture.output.exists())

    def test_fails_on_disallowed_licence(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("copyleft", license_text="MPL-2.0")
            fixture.write_manifests(root_dependencies=["copyleft"])
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("copyleft", output)
            self.assertIn("MPL-2.0", output)

    def test_fails_on_missing_licence(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("missing", license_text=None)
            fixture.write_manifests(root_dependencies=["missing"])
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("missing", result.stdout + result.stderr)

    def test_reads_license_variants(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package(
                "with_txt", license_text="MIT", license_name="LICENSE.txt"
            )
            fixture.write_manifests(root_dependencies=["with_txt"])
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            notices = load_notices(fixture.output)
            entry = [n for n in notices if n["package"] == "with_txt"][0]
            self.assertEqual(entry["licence"], "MIT")

    def test_spdx_map_used_when_license_metadata_absent(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("sdk_package", license_text=None)
            fixture.write_manifests(root_dependencies=["sdk_package"])
            spdx_map = fixture.write_spdx_map(
                {
                    "sdk_package": {
                        "licence": "BSD-3-Clause",
                        "source": "https://example.com/flutter",
                    }
                }
            )
            result = run_checker(fixture, spdx_map=spdx_map)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            notices = load_notices(fixture.output)
            entry = [n for n in notices if n["package"] == "sdk_package"][0]
            self.assertEqual(entry["licence"], "BSD-3-Clause")
            self.assertEqual(entry["source"], "https://example.com/flutter")

    def test_spdx_map_disallowed_licence_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("sdk_package", license_text=None)
            fixture.write_manifests(root_dependencies=["sdk_package"])
            spdx_map = fixture.write_spdx_map(
                {
                    "sdk_package": {
                        "licence": "MPL-2.0",
                        "source": "https://example.com/flutter",
                    }
                }
            )
            result = run_checker(fixture, spdx_map=spdx_map)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("MPL-2.0", result.stdout + result.stderr)

    def test_top_level_platform_metadata_does_not_skip_unlisted_mpl(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.add_package(
                "linux_only",
                pubspec="name: linux_only\nplatforms:\n  linux:\n",
                license_text="MPL-2.0",
            )
            fixture.add_package("linux_child", license_text="MPL-2.0")
            fixture.graph_packages["linux_only"]["dependencies"] = ["linux_child"]
            fixture.write_manifests(
                root_dependencies=["runtime", "linux_only"]
            )
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("linux_only", output)
            self.assertIn("MPL-2.0", output)
            self.assertFalse(fixture.output.exists())

    def test_web_only_plugin_mpl_is_not_skipped_by_metadata(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.add_package(
                "web_only",
                pubspec=(
                    "name: web_only\nflutter:\n  plugin:\n    platforms:\n"
                    "      web:\n        pluginClass: WebPlugin\n"
                ),
                license_text="MPL-2.0",
            )
            fixture.write_manifests(root_dependencies=["runtime", "web_only"])
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("web_only", output)
            self.assertIn("MPL-2.0", output)

    def test_explicit_reviewed_exclusions_report_nm_and_dbus(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.add_package("nm", license_text="MPL-2.0")
            fixture.add_package("dbus", license_text="MPL-2.0")
            fixture.graph_packages["nm"]["dependencies"] = ["dbus"]
            fixture.write_manifests(root_dependencies=["runtime", "nm"])
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("nm", output)
            self.assertIn("dbus", output)
            self.assertIn("MPL-2.0", output)
            self.assertIn("excluded", output.lower())
            packages = {n["package"] for n in load_notices(fixture.output)}
            self.assertIn("runtime", packages)
            self.assertNotIn("nm", packages)
            self.assertNotIn("dbus", packages)
            checked = run_checker(fixture, "--check")
            self.assertEqual(checked.returncode, 0, checked.stdout + checked.stderr)
            self.assertIn("nm", checked.stdout)
            self.assertIn("dbus", checked.stdout)
            self.assertIn("MPL-2.0", checked.stdout)

    def test_excluded_package_dependency_is_still_checked(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.add_package("nm", license_text="MPL-2.0")
            fixture.add_package("hidden_mpl", license_text="MPL-2.0")
            fixture.graph_packages["nm"]["dependencies"] = ["hidden_mpl"]
            fixture.write_manifests(root_dependencies=["runtime", "nm"])
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("hidden_mpl", output)
            self.assertIn("MPL-2.0", output)

    def test_reviewed_exclusion_list_is_explicit_and_only_nm_dbus(self):
        self.assertTrue(REPO_EXCLUSIONS.is_file(), REPO_EXCLUSIONS)
        data = json.loads(REPO_EXCLUSIONS.read_text(encoding="utf-8"))
        self.assertEqual(set(data), {"nm", "dbus"})
        for name, entry in data.items():
            self.assertEqual(entry["licence"], "MPL-2.0", name)
            reason = entry["reason"]
            self.assertIsInstance(reason, str)
            self.assertIn("Linux", reason, name)
            self.assertIn("connectivity_plus", reason, name)
        self.assertIn("NetworkManager", data["nm"]["reason"])
        self.assertIn("nm", data["dbus"]["reason"])
        self.assertNotIn("platforms", json.dumps(data).lower())

    def test_malformed_exclusion_entry_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.write_manifests(root_dependencies=["runtime"])
            exclusions = fixture.root / "exclusions.json"
            write_file(
                exclusions,
                json.dumps({"nm": {"licence": "MPL-2.0", "reason": ""}}),
            )
            result = run_checker(
                fixture, "--exclusions", str(exclusions)
            )
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("exclusion", (result.stdout + result.stderr).lower())

    def test_fails_when_lucide_or_font_licence_is_missing(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.write_manifests(root_dependencies=["runtime"])
            (fixture.app / "assets/licenses/Lucide-ISC.txt").unlink()
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("Lucide", result.stdout + result.stderr)

        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.write_manifests(root_dependencies=["runtime"])
            for path in (fixture.app / "assets/fonts").glob("OFL-*.txt"):
                path.unlink()
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("font", (result.stdout + result.stderr).lower())

    def test_fails_when_font_or_lucide_licence_text_is_unknown(self):
        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.write_manifests(root_dependencies=["runtime"])
            write_file(fixture.app / "assets/fonts/OFL-Archivo.txt", "not a licence")
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

        with tempfile.TemporaryDirectory() as tmp:
            fixture = LicenceFixture(pathlib.Path(tmp))
            fixture.add_package("runtime", license_text="MIT")
            fixture.write_manifests(root_dependencies=["runtime"])
            write_file(fixture.app / "assets/licenses/Lucide-ISC.txt", "not a licence")
            result = run_checker(fixture)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_committed_notices_are_bundled_and_well_formed(self):
        self.assertTrue(REPO_NOTICES.is_file(), REPO_NOTICES)
        pubspec = REPO_PUBSPEC.read_text(encoding="utf-8")
        self.assertIn("assets/third_party_notices.json", pubspec)
        data = json.loads(REPO_NOTICES.read_text(encoding="utf-8"))
        self.assertEqual(data.get("schemaVersion"), 1)
        notices = data["notices"]
        self.assertTrue(notices)
        for notice in notices:
            for field in ("package", "name", "licence", "source"):
                self.assertIn(field, notice)
                self.assertIsInstance(notice[field], str)
                self.assertTrue(notice[field])
            self.assertIn(notice["licence"], ALLOWED)
            self.assertNotIn("/home/", notice["source"])
        packages = {n["package"] for n in notices}
        self.assertIn("Archivo", packages)
        self.assertIn("InterTight", packages)
        self.assertIn("JetBrainsMono", packages)
        self.assertIn("Lucide", packages)
        self.assertNotIn("alchemist", packages)
        self.assertNotIn("nm", packages)
        self.assertNotIn("dbus", packages)
        font_packages = {
            n["package"] for n in notices if n["licence"] == "OFL-1.1"
        }
        self.assertEqual(
            font_packages, {"Archivo", "InterTight", "JetBrainsMono"}
        )
        sources = {n["source"] for n in notices}
        self.assertFalse(any(source.startswith("/") for source in sources))


if __name__ == "__main__":
    unittest.main()
