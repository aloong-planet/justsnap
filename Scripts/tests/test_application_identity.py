import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# The expected identifiers are literals on purpose: they are the application identities (ADR-0005 for release,
# ADR-0023 for development builds), so a change to one must fail here until the files this test reads have been
# changed too. It does not read the docs that name them (ADR-0005, ADR-0023, docs/ops/macos-signing.md).
#
# Gap: nothing here proves that a Developer ID provisioning profile exists for this App ID, that Sparkle's XPC
# services connect under these names, or that the Data Protection Keychain works with the profile
# (v1-core failure modes 20 and 22). Those are checked when a release is built, by Scripts/verify-macos-app.sh and
# the --verify-data-protection-keychain smoke in Scripts/release-macos.sh, which need the real profile.
#
# Gap: that a built app's Info.plist and signature carry these values end to end is checked by
# Scripts/verify-macos-app.sh, which needs a built app: the development package runs it, and the release build runs it
# with the Developer ID signature.
BUNDLE_ID = "com.loong.justsnap"
DEVELOPMENT_BUNDLE_ID = "com.loong.justsnap.dev"
DEVELOPMENT_NAME = "JustSnap Dev"
IDENTIFIER_FAMILY = re.compile(r"com\.loong\.[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*")
MACH_LOOKUP = "com.apple.security.temporary-exception.mach-lookup.global-name"
SHARED_PREFERENCE = "com.apple.security.temporary-exception.shared-preference.read-write"
IDENTITY_KEYS = {"CFBundleIdentifier", "CFBundleName", "CFBundleDisplayName"}

# Scripts that sign or check only the release identity: Developer ID signing exists for it alone.
RELEASE_ONLY_SCRIPTS = [
    "Scripts/sign-developer-id-app.sh",
    "Scripts/test-live-provider.sh",
]


def load_plist(relative):
    with (ROOT / relative).open("rb") as handle:
        return plistlib.load(handle)


def stamp(identity):
    """Stamps a copy of Distribution/Info.plist the way the app build does; returns (info, entitlements)."""
    with tempfile.TemporaryDirectory() as directory:
        info = Path(directory) / "Info.plist"
        entitlements = Path(directory) / "app.entitlements"
        shutil.copy2(ROOT / "Distribution/Info.plist", info)
        subprocess.run(
            [
                "/bin/bash",
                "-c",
                'source "$1" && stamp_application_identity "$2" "$3" "$4"',
                "stamp",
                str(ROOT / "Scripts/application-identity.sh"),
                identity,
                str(info),
                str(entitlements),
            ],
            check=True,
        )
        with info.open("rb") as handle, entitlements.open("rb") as other:
            return plistlib.load(handle), plistlib.load(other)


class ApplicationIdentityTests(unittest.TestCase):
    def test_app_bundle_identifier_is_justsnap(self):
        self.assertEqual(load_plist("Distribution/Info.plist")["CFBundleIdentifier"], BUNDLE_ID)

    def test_live_provider_gate_uses_the_app_identifier(self):
        self.assertEqual(load_plist("Distribution/LiveProviderGate-Info.plist")["CFBundleIdentifier"], BUNDLE_ID)

    def test_sparkle_xpc_exceptions_are_named_after_the_app_identifier(self):
        entitlements = load_plist("Distribution/JustSnap.entitlements")
        self.assertEqual(
            entitlements["com.apple.security.temporary-exception.mach-lookup.global-name"],
            [f"{BUNDLE_ID}-spki", f"{BUNDLE_ID}-spks"],
        )

    def test_shared_preference_exception_is_the_app_identifier_only(self):
        entitlements = load_plist("Distribution/JustSnap.entitlements")
        self.assertEqual(
            entitlements["com.apple.security.temporary-exception.shared-preference.read-write"],
            [BUNDLE_ID],
        )

    def test_keychain_service_is_scoped_by_the_app_identifier(self):
        source = (ROOT / "Sources/JustSnapCore/AppleKeychainProviderCredentialStore.swift").read_text(encoding="utf-8")
        match = re.search(r'defaultService\s*=\s*"([^"]+)"', source)
        self.assertIsNotNone(match, "defaultService literal not found")
        self.assertEqual(match.group(1), f"{BUNDLE_ID}.provider-api-key")

    def test_release_only_scripts_name_no_identity_but_the_release_one(self):
        for relative in RELEASE_ONLY_SCRIPTS:
            with self.subTest(script=relative):
                text = (ROOT / relative).read_text(encoding="utf-8")
                found = IDENTIFIER_FAMILY.findall(text)
                self.assertTrue(found, "script names no identifier")
                for identifier in found:
                    self.assertTrue(
                        identifier == BUNDLE_ID or identifier.startswith(f"{BUNDLE_ID}-"),
                        f"{identifier} is not derived from {BUNDLE_ID}",
                    )

    def test_scripts_use_the_identifier_where_the_profile_and_the_built_app_are_checked(self):
        q = re.escape(BUNDLE_ID)
        expectations = {
            # JustSnapSigningTool prepare <profile> <bundle identifier> ...: the identifier the profile must match.
            "Scripts/sign-developer-id-app.sh": [rf'prepare\s+\\\s*\n\s*"\$profile"\s+\\\s*\n\s*{q}\s+\\'],
            "Scripts/test-live-provider.sh": [rf'prepare\s+"\$profile"\s+{q}\s'],
        }
        for relative, patterns in expectations.items():
            text = (ROOT / relative).read_text(encoding="utf-8")
            for pattern in patterns:
                with self.subTest(script=relative, pattern=pattern):
                    self.assertRegex(text, re.compile(pattern, re.MULTILINE))


def run_verify(app, identity_name, *signing):
    """Runs Scripts/verify-macos-app.sh on an app path, which these callers never build: it stops before reading it."""
    return subprocess.run(
        [
            "/bin/bash",
            str(ROOT / "Scripts/verify-macos-app.sh"),
            app,
            "arm64",
            "1.0.0",
            "1",
            "https://development.invalid/justsnap/appcast-arm64.xml",
            "public-key",
            identity_name,
            *signing,
        ],
        capture_output=True,
        text=True,
    )


def identity(name):
    """The (bundle identifier, application name) the build scripts use for an identity."""
    result = subprocess.run(
        [
            "/bin/bash",
            "-c",
            'source "$1" && application_identity "$2" && printf "%s\\n%s" "$bundle_identifier" "$application_name"',
            "identity",
            str(ROOT / "Scripts/application-identity.sh"),
            name,
        ],
        check=True,
        capture_output=True,
        text=True,
    )
    return tuple(result.stdout.split("\n"))


@unittest.skipUnless(sys.platform == "darwin", "stamps with /usr/libexec/PlistBuddy")
class BuildIdentityTests(unittest.TestCase):
    def test_the_build_scripts_know_the_release_and_development_identities(self):
        self.assertEqual(identity("release"), (BUNDLE_ID, "JustSnap"))
        self.assertEqual(identity("development"), (DEVELOPMENT_BUNDLE_ID, DEVELOPMENT_NAME))

    def test_a_release_build_keeps_the_distribution_files_as_they_are(self):
        info, entitlements = stamp("release")
        self.assertEqual(info, load_plist("Distribution/Info.plist"))
        self.assertEqual(entitlements, load_plist("Distribution/JustSnap.entitlements"))
        self.assertEqual(info["CFBundleIdentifier"], BUNDLE_ID)

    def test_a_development_build_has_its_own_identifier_and_name(self):
        info, _ = stamp("development")
        self.assertEqual(info["CFBundleIdentifier"], DEVELOPMENT_BUNDLE_ID)
        self.assertEqual(info["CFBundleName"], DEVELOPMENT_NAME)
        self.assertEqual(info["CFBundleDisplayName"], DEVELOPMENT_NAME)

    def test_a_development_builds_identifier_derived_entitlements_follow_its_identifier(self):
        _, entitlements = stamp("development")
        self.assertEqual(
            entitlements[MACH_LOOKUP],
            [f"{DEVELOPMENT_BUNDLE_ID}-spki", f"{DEVELOPMENT_BUNDLE_ID}-spks"],
        )
        self.assertEqual(entitlements[SHARED_PREFERENCE], [DEVELOPMENT_BUNDLE_ID])

    def test_a_development_build_differs_from_a_release_build_only_in_its_identity(self):
        info, entitlements = stamp("development")
        release_info = load_plist("Distribution/Info.plist")
        release_entitlements = load_plist("Distribution/JustSnap.entitlements")
        self.assertEqual(set(info), set(release_info))
        self.assertEqual(
            {key: value for key, value in info.items() if key not in IDENTITY_KEYS},
            {key: value for key, value in release_info.items() if key not in IDENTITY_KEYS},
        )
        self.assertEqual(set(entitlements), set(release_entitlements))
        self.assertEqual(
            {key: value for key, value in entitlements.items() if key not in {MACH_LOOKUP, SHARED_PREFERENCE}},
            {key: value for key, value in release_entitlements.items() if key not in {MACH_LOOKUP, SHARED_PREFERENCE}},
        )

    def test_the_app_build_refuses_an_unknown_identity_before_building(self):
        with tempfile.TemporaryDirectory() as directory:
            environment = dict(os.environ)
            # A refused identity must stop before any build starts; if it did not, the missing developer directory
            # makes the build fail with a different exit status instead of compiling anything.
            environment["DEVELOPER_DIR"] = str(Path(directory) / "no-developer-dir")
            environment["JUSTSNAP_SCRATCH_PATH"] = str(Path(directory) / "scratch")
            result = subprocess.run(
                [
                    "/bin/bash",
                    str(ROOT / "Scripts/build-macos-app.sh"),
                    "arm64",
                    "1.0.0",
                    "1",
                    "https://development.invalid/justsnap/appcast-arm64.xml",
                    "public-key",
                    str(Path(directory) / "JustSnap.app"),
                    "staging",
                ],
                env=environment,
                capture_output=True,
                text=True,
            )
        self.assertEqual(result.returncode, 64)
        self.assertIn("Unsupported application identity: staging", result.stderr)

    def test_the_app_checks_expect_the_identity_they_are_given(self):
        text = (ROOT / "Scripts/verify-macos-app.sh").read_text(encoding="utf-8")
        for pattern in [
            r'^application_identity "\$identity" \|\| exit 64$',
            r'^assert_plist_value CFBundleIdentifier "\$bundle_identifier"$',
            r'^assert_plist_value CFBundleName "\$application_name"$',
            r'^assert_plist_value CFBundleDisplayName "\$application_name"$',
            r'global-name:0\s+\\\s*\n\s*"\$bundle_identifier-spki"$',
            r'global-name:1\s+\\\s*\n\s*"\$bundle_identifier-spks"$',
            r'read-write:0\s+\\\s*\n\s*"\$bundle_identifier"$',
        ]:
            with self.subTest(pattern=pattern):
                self.assertRegex(text, re.compile(pattern, re.MULTILINE))

    def test_each_package_script_builds_its_own_identity(self):
        expectations = {
            "Scripts/release-macos.sh": "release",
            "Scripts/build-development-dmgs.sh": '"$identity"',
        }
        for relative, argument in expectations.items():
            text = (ROOT / relative).read_text(encoding="utf-8")
            with self.subTest(script=relative):
                self.assertRegex(
                    text,
                    re.compile(rf'"\$app" \\\n\s*{re.escape(argument)}\n', re.MULTILINE),
                )
        development = (ROOT / "Scripts/build-development-dmgs.sh").read_text(encoding="utf-8")
        self.assertRegex(development, re.compile(r"^identity=development$", re.MULTILINE))
        # The DMG's copy of the app is what a drag install puts into /Applications (verify-macos-app.sh checks the
        # built app's own file name).
        self.assertRegex(
            development,
            re.compile(r'^/usr/bin/ditto "\$app" "\$staging/\$application_name\.app"$', re.MULTILINE),
        )

    def test_the_app_checks_refuse_an_app_file_name_that_is_not_the_identitys(self):
        for identity_name, file_name in [("development", "JustSnap.app"), ("release", "JustSnap Dev.app")]:
            with self.subTest(identity=identity_name), tempfile.TemporaryDirectory() as directory:
                result = run_verify(str(Path(directory) / file_name), identity_name)
                self.assertEqual(result.returncode, 1)
                self.assertIn("Unexpected app file name", result.stderr)

    def test_the_app_checks_refuse_signing_metadata_for_a_development_build(self):
        with tempfile.TemporaryDirectory() as directory:
            result = run_verify(
                str(Path(directory) / f"{DEVELOPMENT_NAME}.app"), "development", "signing.plist", "Developer ID"
            )
        self.assertEqual(result.returncode, 64)
        self.assertIn("Only a release build is Developer ID signed", result.stderr)


if __name__ == "__main__":
    unittest.main()
