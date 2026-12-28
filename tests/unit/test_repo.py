"""Rules for the workflows."""

from pathlib import Path
import re

import pytest

ROOT = Path(__file__).parent.parent.parent


@pytest.mark.parametrize(
    "file", sorted((ROOT / ".github/workflows").glob("*.yml")), ids=lambda file: file.name
)
def test_workflow(file: Path) -> None:
    """Actions have a commit hash, scripts have no expressions, nothing is default."""
    text = file.read_text()
    for action in re.findall(r"uses: (\S+)", text):
        assert re.fullmatch(r"[\w./-]+@[0-9a-f]{40}", action), action
    assert re.search(r"^permissions:\n  contents: read$", text, re.MULTILINE)
    assert "    shell: bash\n" in text
    for script in re.findall(r"^( +)run: \|\n((?:\1  .*\n|\n)+)", text, re.MULTILINE):
        assert "${{" not in script[1], script[1]
    assert not re.search(r"run: [^|\n]*\$\{\{", text)
    assert "secrets." not in text


def test_no_moving_images_in_tests() -> None:
    """These containers run with full rights, next to the image we publish."""
    text = (ROOT / "tests/start_test.sh").read_text()
    for image in re.findall(r"(?:docker|registry):\d\S*", text):
        assert re.search(r"@sha256:[0-9a-f]{64}$", image), image
