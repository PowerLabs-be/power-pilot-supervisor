#!/usr/bin/env bash
# All tests of Home Assistant, inside the test image. test.sh starts this.
set -uo pipefail

log="$(mktemp)"
cache="$(mktemp -d)"
run() { # <options...>
  python3 -m pytest -q -o "cache_dir=$cache" "$@" tests 2>&1 | tee "$log"
}
everything=(-n auto --dist=loadfile)

run "${everything[@]}"
code=$?
[[ "$code" == 0 ]] && exit 0

# Some have a time limit that a busy computer does not make, those run again alone.
# But only when the first run got to the end. It stops early, for example, when one
# file can't be loaded, and then nearly nothing was tested.
result="$(tail -n 1 "$log")"
if [[ "$code" == 1 && "$result" == *" passed"* && "$result" != *error* ]]; then
  echo "== The tests that failed, again"
  run --last-failed --last-failed-no-failures=none
else
  echo "== Not all tests ran, so all of them again"
  run "${everything[@]}"
fi
