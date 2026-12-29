#!/usr/bin/env bash
# Put our fixes in the official Supervisor. Runs inside its image, during the build.
#
#   apply.sh <our version> <folder with the patches>
#
# The official image runs the Python source in /usr/src/supervisor. The files in
# rootfs/ of that source are also copied to / there.
set -euo pipefail

version="${1:?}"
fixes="${2:?}"
cd /usr/src/supervisor

fail() {
  echo "apply: $*" >&2
  exit 1
}

# The official build wrote its version over this line, a fix can be next to it
set_version() {
  sed -i "s/^SUPERVISOR_VERSION = .*/SUPERVISOR_VERSION = \"$1\"/" supervisor/const.py
  grep -qxF "SUPERVISOR_VERSION = \"$1\"" supervisor/const.py ||
    fail "supervisor/const.py has no SUPERVISOR_VERSION any more"
}

[[ "$(cd / && python3 -c 'import supervisor; print(*supervisor.__path__)')" == "$PWD/supervisor" ]] ||
  fail "Python has the Supervisor somewhere else now, a fix here would do nothing"

set_version 9999.9.9.dev9999
before="$(find rootfs -mindepth 1 | sort -r)" # the files in a folder, then the folder
for fix in "$fixes"/*.patch; do
  [[ -e "$fix" ]] || break # no fixes
  name="${fix##*/}"
  used=0
  while IFS=$'\t' read -r _ _ file; do
    case "$file" in
      supervisor/* | rootfs/*) used=1 ;;
      # Not in the image. The tests of a fix run outside of it, see test.sh
      tests/* | script/* | .* | *.md | requirements_tests.txt) ;;
      *) fail "$name changes $file. That would do nothing here, because only supervisor/ and rootfs/ of the official image can change. Leave that file out of the fix, or wait for the next official version" ;;
    esac
  done < <(git apply --numstat "$fix")
  [[ "$used" == 1 ]] || fail "$name changes nothing in the Supervisor"

  git apply --whitespace=nowarn --include='supervisor/*' --include='rootfs/*' "$fix" ||
    fail "$name does not fit. Try: ./fixes.sh check"
  echo "applied: $name"
done

# The start scripts that run are the copies in /. A fix can also move one, and then
# the old one has to go there, or both would run
while IFS= read -r path; do
  if [[ ! -e "$path" && -d "/${path#rootfs/}" ]]; then
    rmdir "/${path#rootfs/}" 2>/dev/null || true # there can be other files in it
  elif [[ ! -e "$path" ]]; then
    rm "/${path#rootfs/}"
  fi
done <<<"$before"
while IFS= read -r path; do
  mkdir -p "$(dirname "/${path#rootfs/}")"
  cp -pP "$path" "/${path#rootfs/}"
done < <(find rootfs ! -type d)

set_version "$version"

python3 -m compileall -q supervisor
