#!/usr/bin/env bash
# Find the official image in pins.json, check that Home Assistant's own workflow
# signed it, and print its exact address for build.sh.
#
#   ci/official_image.sh aarch64 >>"$GITHUB_ENV"
set -euo pipefail

cd "$(dirname "$0")/.."

arch="${1:?usage: official_image.sh <amd64 or aarch64>}"
image="ghcr.io/home-assistant/${arch}-hassio-supervisor"
version="$(python3 pins.py supervisor)"

digest="$(docker buildx imagetools inspect "${image}:${version}" --format '{{.Manifest.Digest}}')"
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
cosign verify \
  --certificate-identity-regexp '^https://github\.com/home-assistant/supervisor/\.github/workflows/' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  "${image}@${digest}" >/dev/null
echo "BASE=${image}:${version}@${digest}"
