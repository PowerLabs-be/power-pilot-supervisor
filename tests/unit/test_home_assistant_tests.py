"""Tests for the script that runs all tests of Home Assistant."""

from pathlib import Path
import subprocess

import pytest

SCRIPT = Path(__file__).parent.parent / "home_assistant_tests.sh"
# FIRST is true in the first run, also in the processes that xdist starts
CONFTEST = """
def pytest_configure(config):
    if not hasattr(config, "workerinput"):
        with open("runs", "a") as file:
            file.write("x")
"""
FIRST = 'from pathlib import Path\nFIRST = Path("runs").read_text() == "x"\n'
OTHERS = "import pytest\n@pytest.mark.parametrize('x', range(5))\ndef test_other(x): pass\n"


@pytest.mark.parametrize(
    ("moody", "good", "last_run"),
    [
        # The usual case: one test is too slow on a busy computer
        ("def test_moody(): assert not FIRST", True, "1 passed in"),
        # Nothing ran the first time, so only this file is not enough
        ("assert not FIRST\ndef test_moody(): pass", True, "6 passed in"),
        ("def test_moody(): assert False", False, "1 failed in"),
        ("assert False", False, "error"),
    ],
)
def test_second_run(tmp_path: Path, moody: str, good: bool, last_run: str) -> None:
    """The tests only pass when every one of them ran."""
    tests = tmp_path / "tests"
    tests.mkdir()
    (tests / "conftest.py").write_text(CONFTEST)
    (tests / "test_moody.py").write_text(f"{FIRST}{moody}\n")
    (tests / "test_others.py").write_text(OTHERS)
    result = subprocess.run(
        [SCRIPT], cwd=tmp_path, capture_output=True, text=True, check=False
    )
    assert last_run in result.stdout.splitlines()[-1], result.stdout + result.stderr
    assert (result.returncode == 0) == good
