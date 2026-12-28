#!/usr/bin/env bash
# Stop early when a device would ignore our version, or when it was used before.
# Without fixes there is nothing to look at.
set -euo pipefail

cd "$(dirname "$0")/.."

[[ -n "$(find fixes -name '*.patch')" ]] || exit 0
version="$(python3 pins.py version)"
url="${VERSION_FILE:-https://raw.githubusercontent.com/PowerLabs-be/power-pilot-version/master/stable.json}"

used="$(git ls-remote origin "refs/tags/$version")"
if [[ -n "$used" ]]; then
  git fetch --quiet --depth 1 origin "refs/tags/$version:refs/tags/$version"
  if ! git diff --quiet "refs/tags/$version" -- fixes pins.json apply.sh Dockerfile; then
    echo "::error::$version is published already and never changes. Raise \"rebuild\" in pins.json."
    exit 1
  fi
fi

devices="$(curl -fsSL --retry 3 "$url" | jq -er .supervisor)"
if [[ "$version" != "$devices" && "$(python3 pins.py highest "$version" "$devices")" != "$version" ]]; then
  echo "::error::Devices have Supervisor $devices, they ignore $version because it is lower. Move the fixes to $devices first: ./fixes.sh update"
  exit 1
fi
