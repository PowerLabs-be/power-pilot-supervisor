#!/usr/bin/env bash
# Try everything with a throwaway fix, in a copy of this repository. Most of the
# time fixes/ is empty. Without this nobody would notice that making a fix no
# longer works, until the day we need one.
#
#   tests/throwaway.sh <amd64 or aarch64> [official version]
set -euo pipefail

cd "$(dirname "$0")/.."
arch="${1:?usage: throwaway.sh <amd64 or aarch64> [official version]}"
copy="$PWD/out/throwaway-$$"
mkdir -p "$copy"
export IMAGE="${IMAGE:-power-pilot-supervisor}-throwaway"
trap 'rm -rf "$copy"; docker image rm "$IMAGE:$arch" "$IMAGE:$arch-test" >/dev/null 2>&1 || true' EXIT

fail() {
  echo "throwaway: $*" >&2
  exit 1
}

git ls-files -z --cached --others --exclude-standard | tar --null -T - -cf - | tar -xf - -C "$copy"
cd "$copy"
rm -f fixes/*.patch
if [[ -n "${2:-}" ]]; then
  printf '{"supervisor": "%s", "rebuild": 1}\n' "$2" >pins.json
  unset BASE
fi
official="$(python3 pins.py supervisor)"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@localhost
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@localhost

echo "== Make a fix for $official"
./fixes.sh open
main=work/supervisor/__main__.py
sed 's/"Running Supervisor"/"Running Supervisor with a throwaway fix"/' "$main" >main.py
cmp -s main.py "$main" && fail "$main has no text \"Running Supervisor\" any more, use another one here"
mv main.py "$main"
echo "# throwaway fix" >>work/rootfs/etc/services.d/supervisor/run
# A start script that moves must not stay in the old place too
git -C work mv rootfs/etc/services.d/watchdog rootfs/etc/services.d/moved ||
  fail "there is no service watchdog any more, move another one here"
ln -s moved/run work/rootfs/etc/services.d/throwaway-link
cat >work/tests/test_throwaway.py <<'TEST'
"""Runs together with all tests of Home Assistant."""

from pathlib import Path

import supervisor


def test_fix() -> None:
    """The tests of a fix run on the code with that fix."""
    assert "throwaway fix" in Path(supervisor.__path__[0], "__main__.py").read_text()
TEST
git -C work add --all
git -C work commit --quiet --message "Throwaway fix"
./fixes.sh save

echo "== A fix that would do nothing stops the build"
stops() { # <folder with a patch> <message>
  local output
  if output="$(docker run --rm --name "pp-test-$$" --network none --volume "$copy:/power-pilot:ro" --entrypoint bash \
    "${BASE:-ghcr.io/home-assistant/${arch}-hassio-supervisor:$official}" \
    /power-pilot/apply.sh 2099.1.0 "/power-pilot/$1" 2>&1)" || [[ "$output" != *"$2"* ]]; then
    fail "expected '$2', got: $output"
  fi
  echo "ok: $2"
}
change() { # <folder> <file>: a patch that only adds a line to this file
  echo "# throwaway fix" >>"work/$2"
  git -C work diff >"$1.diff"
  git -C work checkout --quiet .
  mkdir "$1"
  mv "$1.diff" "$1/0001-$1.patch"
}
change only-tests tests/conftest.py
stops only-tests "changes nothing in the Supervisor"
change library requirements.txt
stops library "changes requirements.txt"
mkdir old
sed 's/run_forever/run_never/' fixes/*.patch >old/0001-old.patch
stops old "does not fit"

./build.sh "$arch"
./test.sh "$arch" | tee test.log
grep -qF "Running Supervisor with a throwaway fix" test.log || fail "the fix is not in the Supervisor that runs"
