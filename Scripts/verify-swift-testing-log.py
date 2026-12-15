#!/usr/bin/env python3
"""Verify that a successful swift test process actually finished Swift Testing.

With Swift Build, SwiftPM's default build system since Xcode 27, `swift test` runs each test target in a process of its
own, so a log holds one run after another; with the native build system it holds a single run of all targets.
"""

import argparse
from pathlib import Path
import re
import sys


STARTED = "◇ Test run started."
FINISHED = re.compile(
    r"✔ Test run with [1-9][0-9]* tests?(?: in [0-9]+ suites?)? "
    r"passed after [0-9]+(?:\.[0-9]+)? seconds\."
)
ACTIVITY = ("◇ Test ", "◇ Suite ", "✘")


def finished_runs(lines):
    """The completion lines of the runs. Raises ValueError unless every run is complete, nonempty and successful."""
    finished = []
    running = False
    for number, line in enumerate(lines, start=1):
        if line == STARTED:
            if running:
                raise ValueError(f"Line {number}: a test run started before the one ahead of it finished.")
            running = True
        elif FINISHED.fullmatch(line):
            if not running:
                raise ValueError(f"Line {number}: a test run finished that had not started.")
            running = False
            finished.append(line)
        elif finished and not running and line.startswith(ACTIVITY):
            raise ValueError(f"Line {number}: test activity continued after the completion report.")
    if running or not finished:
        raise ValueError("Swift Testing did not report a complete, nonempty, successful run.")
    return finished


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--runs", type=int, default=1, help="how many runs the log must hold (default: 1)")
    args = parser.parse_args()
    try:
        finished = finished_runs(args.log.read_text(encoding="utf-8").splitlines())
        if len(finished) != args.runs:
            raise ValueError(f"Expected {args.runs} test runs, found {len(finished)}.")
    except (OSError, ValueError) as error:
        print(f"{args.log}: {error}", file=sys.stderr)
        return 1
    print("\n".join(finished))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
