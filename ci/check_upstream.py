#!/usr/bin/env python3
"""Look whether Home Assistant released a Supervisor that has our fixes.

check_upstream.py           the text for an issue, nothing when there is no news
check_upstream.py newest    the newest official version, or ours when that is newer
"""

import json
from pathlib import Path
import subprocess
import sys
from urllib.request import Request, urlopen

ROOT = Path(__file__).parent.parent
sys.path.insert(0, str(ROOT))

from pins import PINS, order, version  # noqa: E402

VERSIONS = "https://version.home-assistant.io/stable.json"
IN_UPSTREAM = "in upstream:"


def get(url: str) -> dict:
    """Download JSON."""
    # The version server refuses the default name of urllib
    request = Request(url, headers={"User-Agent": "version-check"})
    with urlopen(request, timeout=30) as response:
        return json.load(response)


def describe(latest: str, result: list[str]) -> str:
    """Return the steps to take. The result is what ./fixes.sh check says."""
    if all(line.startswith(IN_UPSTREAM) for line in result):
        title = f"Supervisor {latest} of Home Assistant has all our fixes"
        steps = [
            "In `power-pilot-version`: **Actions > Release or update**, part `supervisor`, "
            "version `none`. First on `beta`, a day later on `stable`.",
            "When every channel is back on the official one: remove the patches from "
            "`fixes/` here.",
        ]
    else:
        title = f"Supervisor {latest} of Home Assistant does not have all our fixes"
        steps = [
            f"`./fixes.sh update {latest}`, then `./fixes.sh save`. That is all for a fix that "
            "`fits` or has `moved`, and one that is `in upstream` disappears by itself. At a "
            "`conflict` git first asks you to solve something in `work/`.",
            f"`pins.json`: `supervisor` to `{latest}`, `commit` away, `rebuild` to 1.",
            "Pull request, merge, start the workflow **Build** by hand.",
            "In `power-pilot-version`: release the new number, first on `beta`.",
        ]
    lines = [f"{index}. {step}" for index, step in enumerate(steps, 1)]
    return "\n".join(
        [
            title,
            f"Our own version is {version()}. "
            f"[Release notes](https://github.com/home-assistant/supervisor/releases/tag/{latest})",
            "",
            *(f"    {line}" for line in result),
            "",
            *lines,
        ]
    )


def main(what: str = "") -> None:
    """Look up the newest version and print the result."""
    latest = get(VERSIONS)["supervisor"]
    if what == "newest":
        print(max(latest, PINS["supervisor"], key=order))
        return
    fixes = list((ROOT / "fixes").glob("*.patch"))
    if not fixes or order(latest) <= order(PINS["supervisor"]):
        return
    check = subprocess.run(
        [ROOT / "fixes.sh", "check", latest], stdout=subprocess.PIPE, text=True, check=False
    )
    result = check.stdout.splitlines()
    if len(result) != len(fixes):
        sys.exit("fixes.sh did not get to the end, see above")
    print(describe(latest, result))


if __name__ == "__main__":
    main(*sys.argv[1:])
