#!/usr/bin/env python3
"""Read pins.json for the build script and the workflows.

pins.py version         our version, tag and label of the image, e.g. 2026.12.5.1
pins.py supervisor      the official version it is based on
pins.py commit          the source of that version, only for one without a tag
pins.py highest A B     the highest of two versions, the way a device sees it
"""

import json
from pathlib import Path
import sys

PINS = json.loads((Path(__file__).parent / "pins.json").read_text())


def version() -> str:
    """Return our version: the official one with our own number at the end.

    A device only takes a higher version. Ours is higher than the official one it
    is based on and lower than the next one, so going back works by itself.
    A development build can't have a fourth number, there it goes behind the third.
    """
    official, number = PINS["supervisor"], PINS["rebuild"]
    if not 1 <= number <= 99:
        sys.exit("pins.json: rebuild must be 1 to 99, a fix needs its own version")
    return f"{official}{number:02}" if "dev" in official else f"{official}.{number}"


def commit() -> str:
    """Return the source of a development build, those have no tag in git."""
    value = PINS.get("commit", "")
    if bool(value) != ("dev" in PINS["supervisor"]):
        sys.exit("pins.json: a development build needs its commit, other versions can't have one")
    return value


def order(version: str) -> tuple[int, ...]:
    """Return a version for comparing: development builds, the release, our own."""
    year, month, patch, *rest = version.split(".")
    last = (1, 0)
    if rest:
        last = (0, int(rest[0][3:])) if rest[0].startswith("dev") else (2, int(rest[0]))
    return (int(year), int(month), int(patch), *last)


def main(what: str, *versions: str) -> None:
    """Print one value."""
    if what == "version":
        print(version())
    elif what == "commit":
        print(commit())
    elif what == "highest":
        print(max(versions, key=order))
    else:
        print(PINS[what])


if __name__ == "__main__":
    main(*sys.argv[1:])
