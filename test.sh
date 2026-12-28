#!/usr/bin/env bash
# Test the image that build.sh made. Needs Docker, git and jq.
#
#   ./test.sh aarch64        or amd64
set -euo pipefail

cd "$(dirname "$0")"

arch="${1:?usage: test.sh <amd64 or aarch64>}"
image="${IMAGE:-power-pilot-supervisor}:${arch}"
name="pp-test-$$"
official="$(python3 pins.py supervisor)"
version="$(python3 pins.py version)"
out="$PWD/out/test-$$"
mkdir -p "$out/image"
trap 'rm -rf "$out"' EXIT

fail() {
  echo "test: $*" >&2
  exit 1
}

echo "== The labels"
labels="$(docker inspect --format '{{index .Config.Labels "io.hass.type"}} {{index .Config.Labels "io.hass.arch"}} {{index .Config.Labels "io.hass.version"}}' "$image")"
[[ "$labels" == "supervisor $arch $version" ]] || fail "wrong labels: $labels"

echo "== The code is that of Home Assistant $official with our fixes, nothing else"
./fixes.sh check
# Only through the index, so work/ stays as it is
export GIT_INDEX_FILE="$out/index"
git -C work read-tree "refs/tags/$official"
for fix in "$PWD"/fixes/*.patch; do
  [[ ! -e "$fix" ]] || git -C work apply --cached "$fix"
done
git -C work checkout-index --all --prefix="$out/source/"
unset GIT_INDEX_FILE
const="$out/source/supervisor/const.py"
sed "s/^SUPERVISOR_VERSION = .*/SUPERVISOR_VERSION = \"$version\"/" "$const" >"$out/const.py"
mv "$out/const.py" "$const"
docker run --rm --name "$name" --network none --entrypoint tar "$image" --create --file - \
  --directory /usr/src/supervisor --exclude __pycache__ supervisor rootfs |
  tar -x -f - -C "$out/image"
for folder in supervisor rootfs; do
  diff -r "$out/source/$folder" "$out/image/$folder" || fail "$folder/ is different"
done
docker run --rm --name "$name" --network none --entrypoint bash --workdir /usr/src/supervisor/rootfs "$image" -c \
  'find . -type f | while read -r file; do cmp "$file" "/$file" || exit 1; done' ||
  fail "a file of rootfs/ is not in its place"
# What a fix moved or removed must be gone, because an old start script would still run
git -C work ls-tree -r -t --name-only "refs/tags/$official" rootfs/ | while IFS= read -r path; do
  [[ -e "$out/source/$path" ]] || echo "/${path#rootfs/}"
done >"$out/gone"
docker run --rm --interactive --name "$name" --network none --entrypoint bash "$image" -c '
  while IFS= read -r path; do
    [[ -d "$path" && -n "$(ls -A "$path")" ]] && continue # with other files in it
    [[ ! -e "$path" ]] || { echo "$path"; exit 1; }
  done' <"$out/gone" ||
  fail "a file is still there, but no longer in rootfs/"

echo "== A device sees our version as newer than $official, and the next one as newer than ours"
docker run --rm --name "$name" --network none --volume "$PWD/tests/version_test.py:/version_test.py:ro" \
  --entrypoint python3 "$image" /version_test.py "$official"

echo "== All tests of Home Assistant"
docker run --rm --name "$name" --network none --volume "$out/source/tests:/tests:ro" \
  --entrypoint bash --workdir /usr/src/supervisor "${image}-test" -c '
    cp -r /tests .
    # They expect the version that is in the source
    sed -i "s/^SUPERVISOR_VERSION = .*/SUPERVISOR_VERSION = \"9999.9.9.dev9999\"/" supervisor/const.py
    # Some have a time limit that a busy computer does not make, those run again alone
    python3 -m pytest -q -o cache_dir=/tmp/cache -n auto --dist=loadfile tests ||
      python3 -m pytest -q -o cache_dir=/tmp/cache --last-failed --last-failed-no-failures=none tests'

echo "== Start, and update itself to a next version"
tests/start_test.sh "$image"
