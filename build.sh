#!/usr/bin/env bash
# Build the Supervisor for one processor type, into local Docker.
#
#   ./build.sh aarch64        or amd64
#
# Makes these images:
#   $IMAGE:<arch>       the official Supervisor with our fixes
#   $IMAGE:<arch>-test  the same plus pytest, never published
#
# Optional variables:
#   IMAGE  local name, default power-pilot-supervisor
#   BASE   exact official image, the workflow passes a checked digest
#   OUT    folder for the OCI archive, the file that is published
set -euo pipefail

cd "$(dirname "$0")"

arch="${1:?usage: build.sh <amd64 or aarch64>}"
image="${IMAGE:-power-pilot-supervisor}"

build() { # <tag> <options...>
  local tag="$1"
  shift
  docker buildx build \
    --platform "linux/${arch/aarch64/arm64}" \
    --provenance=false \
    --build-arg "BUILD_FROM=${BASE:-ghcr.io/home-assistant/${arch}-hassio-supervisor:$(python3 pins.py supervisor)}" \
    --build-arg "BUILD_VERSION=$(python3 pins.py version)" \
    --tag "${image}:${tag}" \
    --load \
    "$@" .
}

if [[ -n "${OUT:-}" ]]; then
  mkdir -p "$OUT"
  build "$arch" --output "type=oci,dest=${OUT}/${arch}.tar"
  # The archive that is published must be the image that is loaded and tested
  loaded="$(docker image inspect --format '{{json .RootFS.Layers}}' "${image}:${arch}")"
  if [[ "$loaded" != "$(python3 ci/archive_layers.py "${OUT}/${arch}.tar")" ]]; then
    echo "${OUT}/${arch}.tar is not the image that was loaded" >&2
    exit 1
  fi
else
  build "$arch"
fi
build "${arch}-test" --target test
