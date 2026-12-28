"""Compare our version like a device does. Runs inside our image."""

import sys

from awesomeversion import AwesomeVersion
from supervisor.supervisor import Supervisor


def next_version(official: str) -> str:
    """Return the lowest version that Home Assistant can release after this one."""
    year, month, patch, *build = official.split(".")
    return f"{year}.{month}.{patch}" if build else f"{year}.{month}.{int(patch) + 1}.dev0101"


class Device(Supervisor):
    """A Supervisor that is offered another version."""

    sys_dev = False
    latest_version = None

    def __init__(self, version: str, latest: str) -> None:
        """Set what runs and what is offered."""
        self.running, self.latest_version = AwesomeVersion(version), AwesomeVersion(latest)

    @property
    def version(self) -> AwesomeVersion:
        """Return the version that runs."""
        return self.running


official = sys.argv[1]
ours = str(Supervisor.version.fget(None))
upcoming = next_version(official)
assert Device(official, ours).need_update, f"{official} would not update to {ours}"
assert Device(ours, upcoming).need_update, f"{ours} would not update to {upcoming}"
assert not Device(ours, official).need_update, f"{ours} would go back to {official}"
print(f"{official} < {ours} < {upcoming}")
