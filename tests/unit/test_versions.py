"""Tests for the scripts that decide about versions. No network needed."""

from pathlib import Path
import sys

import pytest

ROOT = Path(__file__).parent.parent.parent
sys.path[:0] = [str(ROOT), str(ROOT / "ci")]

import check_upstream  # noqa: E402
import pins  # noqa: E402

# From low to high, as AwesomeVersion of the Supervisor sorts them
SORTED = [
    "2026.12.4",
    "2026.12.4.1",
    "2026.12.5.dev1601",
    "2026.12.5.dev2805",
    "2026.12.5.dev160101",
    "2026.12.5",
    "2026.12.5.1",
    "2026.12.5.2",
    "2026.12.5.10",
    "2026.12.6.dev0101",
    "2027.01.0",
]


def use(monkeypatch: pytest.MonkeyPatch, supervisor: str, number: int = 1) -> None:
    """Set the pins."""
    monkeypatch.setitem(pins.PINS, "supervisor", supervisor)
    monkeypatch.setitem(pins.PINS, "rebuild", number)


@pytest.mark.parametrize(
    ("official", "number", "ours"),
    [
        ("2026.12.5", 1, "2026.12.5.1"),
        ("2026.12.5", 10, "2026.12.5.10"),
        ("2026.12.5.dev1601", 1, "2026.12.5.dev160101"),
        ("2026.12.5.dev1601", 12, "2026.12.5.dev160112"),
    ],
)
def test_our_version(monkeypatch, official, number, ours) -> None:
    """Our version is the official one with a number, and higher."""
    use(monkeypatch, official, number)
    assert pins.version() == ours
    assert pins.order(ours) > pins.order(official)


@pytest.mark.parametrize("number", [0, 100])
def test_number_is_needed(monkeypatch, number) -> None:
    """Without a number devices would ignore our version."""
    use(monkeypatch, "2026.12.5", number)
    with pytest.raises(SystemExit):
        pins.version()


@pytest.mark.parametrize(
    ("official", "commit", "good"),
    [
        ("2026.12.5", "", True),
        ("2026.12.5", "c8f29b7", False),
        ("2026.12.5.dev1601", "c8f29b7", True),
        ("2026.12.5.dev1601", "", False),
    ],
)
def test_commit(monkeypatch, official, commit, good) -> None:
    """The commit of an old development build must not stay behind."""
    use(monkeypatch, official)
    monkeypatch.setitem(pins.PINS, "commit", commit)
    if good:
        assert pins.commit() == commit
    else:
        with pytest.raises(SystemExit):
            pins.commit()


def test_order() -> None:
    """Versions sort like they do on a device."""
    assert sorted(reversed(SORTED), key=pins.order) == SORTED


def test_all_fixes_in_upstream(monkeypatch) -> None:
    """Then the advice is to go back to the official Supervisor."""
    use(monkeypatch, "2026.12.5")
    text = check_upstream.describe(
        "2027.01.0", ["in upstream: 0001-a.patch is part of 2027.01.0, it can go"]
    )
    assert text.startswith("Supervisor 2027.01.0 of Home Assistant has all our fixes\n")
    assert "version `none`" in text


@pytest.mark.parametrize(
    "other",
    [
        "fits:        0002-b.patch",
        "moved:       0002-b.patch fits after ./fixes.sh update 2027.01.0",
        "conflict:    0002-b.patch needs work on 2027.01.0",
    ],
)
def test_some_fixes_not_in_upstream(monkeypatch, other) -> None:
    """Then going back would bring the bug back."""
    use(monkeypatch, "2026.12.5")
    text = check_upstream.describe(
        "2027.01.0", ["in upstream: 0001-a.patch is part of 2027.01.0, it can go", other]
    )
    assert text.startswith("Supervisor 2027.01.0 of Home Assistant does not have all our fixes\n")
    assert "`./fixes.sh update 2027.01.0`" in text
    assert "`none`" not in text


@pytest.mark.parametrize(
    ("said", "good"),
    [
        ("in upstream: 0001-a.patch is part of it", False),
        ("in upstream: 0001-a.patch is part of it\\nin upstream: 0002-b.patch is part of it", True),
    ],
)
def test_advice_is_about_all_fixes(monkeypatch, tmp_path, capsys, said, good) -> None:
    """Going back is no good advice when fixes.sh stopped halfway."""
    use(monkeypatch, "2026.12.5")
    monkeypatch.setattr(check_upstream, "ROOT", tmp_path)
    monkeypatch.setattr(check_upstream, "get", lambda url: {"supervisor": "2027.01.0"})
    (tmp_path / "fixes").mkdir()
    for name in ("0001-a.patch", "0002-b.patch"):
        (tmp_path / "fixes" / name).touch()
    tool = tmp_path / "fixes.sh"
    tool.write_text(f"#!/bin/sh\nprintf '{said}\\n'\nexit 1\n")
    tool.chmod(0o755)
    if good:
        check_upstream.main()
        assert "has all our fixes" in capsys.readouterr().out
    else:
        with pytest.raises(SystemExit):
            check_upstream.main()
