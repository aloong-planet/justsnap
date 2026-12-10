#!/usr/bin/env python3
"""Fails when a target in Capture/ depends on anything outside Capture/ and Apple's frameworks (ADR-0021).

The strict build's import check only catches an import the target does not declare; a dependency
declared in Package.swift passes it. This reads the declared manifest instead: every target whose path
is under Capture/ may depend only on other targets under Capture/, never on another JustSnap target or
on a package product, may link only frameworks (no libraries), and may pass no unsafe flags, through
which a framework outside the SDK could be linked.

    python3 Scripts/verify-capture-module.py [--manifest dump.json]

Without --manifest it reads `swift package dump-package` of the current directory.
"""

import argparse
import json
import os
import subprocess
import sys

MODULE_PREFIX = "Capture/"


def violations(manifest):
    module = {
        target["name"]
        for target in manifest["targets"]
        if os.path.normpath(target.get("path") or "").startswith(MODULE_PREFIX)
    }
    found = []
    for target in manifest["targets"]:
        if target["name"] not in module:
            continue
        for dependency in target.get("dependencies", []):
            (kind, value), = dependency.items()
            name = value[0]
            if kind in ("byName", "target") and name in module:
                continue
            found.append(f"{target['name']} depends on {kind} {name}, which is outside {MODULE_PREFIX}")
        for setting in target.get("settings") or []:
            (kind, value), = setting["kind"].items()
            if kind == "unsafeFlags":
                found.append(f"{target['name']} passes unsafe flags to the {setting['tool']}")
            elif setting["tool"] == "linker" and kind != "linkedFramework":
                found.append(f"{target['name']} links {kind} {value.get('_0')}; only frameworks may be linked")
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--manifest", help="JSON from `swift package dump-package`")
    arguments = parser.parse_args()
    if arguments.manifest:
        with open(arguments.manifest, encoding="utf-8") as file:
            manifest = json.load(file)
    else:
        manifest = json.loads(subprocess.run(
            ["swift", "package", "dump-package"], check=True, capture_output=True, text=True
        ).stdout)
    found = violations(manifest)
    for line in found:
        print(line, file=sys.stderr)
    if found:
        return 1
    print("Capture/ declares nothing outside itself, links frameworks only and passes no unsafe flags.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
