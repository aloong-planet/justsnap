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
    def run_script(self, targets):
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as file:
            json.dump({"name": "JustSnap", "dependencies": [], "targets": targets}, file)
        self.addCleanup(Path(file.name).unlink)
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--manifest", file.name], capture_output=True, text=True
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

    def test_module_target_whose_path_starts_with_a_dot_segment_is_checked(self):
        targets = clean_targets()
        targets[2]["path"] = "./Capture/Sources/JustSnapCaptureUI"
        targets[2]["dependencies"].append(by_name("JustSnapCore"))
        result = self.run_script(targets)
        self.assertEqual(result.returncode, 1)
        self.assertIn("JustSnapCaptureUI depends on byName JustSnapCore", result.stderr)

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
