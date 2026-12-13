import os
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# The output of `security find-identity -v -p codesigning`, in the shape this Mac prints it (macOS 27.2).
APPLE_DEVELOPMENT = '"Apple Development: Longfei Zhou (QP27GKGB2K)"'
LISTING_ONE = f"""  1) 5537053170F880820395720F652CA234A31580A3 {APPLE_DEVELOPMENT}
  2) 5B280019133859B9A7547E0FE6BFDEE806CEACC3 "Apple Distribution: Longfei Zhou (RHQ28XS7D9)"
  3) A4AE5D22EBFAA2ECCEC7794C30B739F54AA61576 "Developer ID Application: Longfei Zhou (RHQ28XS7D9)"
     3 valid identities found
"""
LISTING_NONE = """  1) A4AE5D22EBFAA2ECCEC7794C30B739F54AA61576 "Developer ID Application: Longfei Zhou (RHQ28XS7D9)"
     1 valid identities found
"""
LISTING_TWO = LISTING_ONE.replace(
    "     3 valid identities found",
    '  4) 1111111111111111111111111111111111111111 "Apple Development: Someone Else (ABCDE12345)"\n'
    "     4 valid identities found",
)


def choose(listing, override=None):
    environment = {key: value for key, value in os.environ.items() if key != "MACOS_DEVELOPMENT_SIGNING_IDENTITY"}
    if override is not None:
        environment["MACOS_DEVELOPMENT_SIGNING_IDENTITY"] = override
    return subprocess.run(
        ["/bin/bash", "-c", 'source Scripts/development-signing.sh && development_signing_identity'],
        cwd=ROOT,
        input=listing,
        env=environment,
        capture_output=True,
        text=True,
    )


class DevelopmentSigningIdentityTests(unittest.TestCase):
    def test_the_only_apple_development_identity_signs_a_development_build(self):
        result = choose(LISTING_ONE)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "Apple Development: Longfei Zhou (QP27GKGB2K)\n")

    def test_the_environment_names_the_identity_whatever_the_keychain_holds(self):
        for listing in [LISTING_ONE, LISTING_NONE, LISTING_TWO]:
            with self.subTest(listing=listing.splitlines()[-1].strip()):
                result = choose(listing, override="Developer ID Application: Longfei Zhou (RHQ28XS7D9)")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout, "Developer ID Application: Longfei Zhou (RHQ28XS7D9)\n")

    def test_without_an_apple_development_identity_the_build_stays_ad_hoc_and_says_so(self):
        result = choose(LISTING_NONE)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "-\n")
        self.assertIn("ad-hoc", result.stderr)

    def test_two_apple_development_identities_stop_the_build_until_one_is_named(self):
        result = choose(LISTING_TWO)
        self.assertEqual(result.returncode, 64)
        self.assertEqual(result.stdout, "")
        self.assertIn("MACOS_DEVELOPMENT_SIGNING_IDENTITY", result.stderr)


if __name__ == "__main__":
    unittest.main()
