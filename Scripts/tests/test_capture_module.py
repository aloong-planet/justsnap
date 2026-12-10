import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "verify-capture-module.py"


def target(name, path=None, dependencies=(), settings=()):
    # Shaped like `swift package dump-package`: a target with the default path has "path": null.
    return {"name": name, "path": path, "type": "regular", "dependencies": list(dependencies),
            "settings": list(settings)}


def setting(tool, kind, value):
    return {"kind": {kind: {"_0": value}}, "tool": tool}


def by_name(name):
    return {"byName": [name, None]}


def clean_targets():
    return [
        target("JustSnapCore", dependencies=[by_name("JustSnapCapture")],
               settings=[setting("linker", "linkedLibrary", "z")]),
        target("JustSnapCapture", "Capture/Sources/JustSnapCapture",
               settings=[setting("linker", "linkedFramework", "ScreenCaptureKit")]),
        target("JustSnapCaptureUI", "Capture/Sources/JustSnapCaptureUI", [by_name("JustSnapCapture")]),
    ]


class CaptureModuleTests(unittest.TestCase):
    def setUp(self):
        # An SDK with only the framework the clean manifest links.
        directory = tempfile.TemporaryDirectory(prefix="justsnap-capture-module-")
        self.addCleanup(directory.cleanup)
        self.sdk = Path(directory.name)
        (self.sdk / "System/Library/Frameworks/ScreenCaptureKit.framework").mkdir(parents=True)

    def run_script(self, targets):
        manifest = self.sdk / "manifest.json"
        manifest.write_text(json.dumps({"name": "JustSnap", "dependencies": [], "targets": targets}))
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--manifest", str(manifest), "--sdk", str(self.sdk)],
            capture_output=True, text=True,
        )

    def test_module_depending_on_itself_passes_while_the_app_depends_on_it(self):
        result = self.run_script(clean_targets())
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_module_target_depending_on_an_app_target_fails(self):
        for dependency in (by_name("JustSnapCore"), {"target": ["JustSnapCore", None]}):
            with self.subTest(dependency=dependency):
                targets = clean_targets()
                targets[2]["dependencies"].append(dependency)
                result = self.run_script(targets)
                self.assertEqual(result.returncode, 1)
                self.assertIn("JustSnapCaptureUI depends on", result.stderr)
                self.assertIn("JustSnapCore", result.stderr)

    def test_module_target_is_checked_whatever_form_its_path_takes(self):
        for path in ("./Capture/Sources/JustSnapCaptureUI", "capture/Sources/JustSnapCaptureUI", "Capture"):
            with self.subTest(path=path):
                targets = clean_targets()
                targets[2]["path"] = path
                targets[2]["dependencies"].append(by_name("JustSnapCore"))
                result = self.run_script(targets)
                self.assertEqual(result.returncode, 1)
                self.assertIn("JustSnapCaptureUI depends on byName JustSnapCore", result.stderr)

    def test_module_target_linking_a_framework_outside_the_sdk_fails(self):
        targets = clean_targets()
        targets[1]["settings"].append(setting("linker", "linkedFramework", "Python"))
        result = self.run_script(targets)
        self.assertEqual(result.returncode, 1)
        self.assertIn("JustSnapCapture links framework Python, which is not in the macOS SDK", result.stderr)

    def test_module_target_depending_on_a_package_product_fails(self):
        targets = clean_targets()
        targets[1]["dependencies"].append({"product": ["Sparkle", "Sparkle", None, None]})
        result = self.run_script(targets)
        self.assertEqual(result.returncode, 1)
        self.assertIn("JustSnapCapture depends on product Sparkle", result.stderr)

    def test_module_target_linking_a_library_or_passing_unsafe_flags_fails(self):
        cases = [
            (setting("linker", "linkedLibrary", "z"), "JustSnapCapture links linkedLibrary z"),
            (setting("linker", "unsafeFlags", ["-F/opt/Frameworks"]), "JustSnapCapture passes unsafe flags"),
            (setting("swift", "unsafeFlags", ["-Xfrontend", "x"]), "JustSnapCapture passes unsafe flags"),
        ]
        for added, message in cases:
            with self.subTest(setting=added):
                targets = clean_targets()
                targets[1]["settings"].append(added)
                result = self.run_script(targets)
                self.assertEqual(result.returncode, 1)
                self.assertIn(message, result.stderr)


if __name__ == "__main__":
    unittest.main()
