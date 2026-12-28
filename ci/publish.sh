#!/usr/bin/env bash
# Push the tested image file of one processor type to ghcr.io and sign it.
#
#   GH_TOKEN=... ci/publish.sh aarch64 2026.12.5.1 <folder>
#
# A version never changes: when it exists with other content, this stops. Then
# raise "rebuild" in pins.json.
set -euo pipefail

arch="${1:?}"
version="${2:?}"
file="${3:?}/${arch}.tar"
# Image names are lowercase, the name of the organization is not
owner="${GITHUB_REPOSITORY_OWNER,,}"
registry="${REGISTRY:-ghcr.io}"
image="${registry}/${owner}/${arch}-power-pilot-supervisor"

login() { # <command...>
  "$@" login "$registry" --username "$GITHUB_ACTOR" --password-stdin <<<"$GH_TOKEN"
}
login skopeo
login cosign

# After an update the Supervisor looks for its own image by this version, and
# deletes the others
labels="$(skopeo inspect --config "oci-archive:$file" |
  jq -r '.config.Labels | "\(."io.hass.type") \(."io.hass.arch") \(."io.hass.version")"')"
if [[ "$labels" != "supervisor $arch $version" ]]; then
  echo "::error::The labels of $file do not match ${image}:${version}: $labels"
  exit 1
fi

target="docker://${image}:${version}"
digest="$(skopeo manifest-digest <(skopeo inspect --raw "oci-archive:$file"))"
current="$(skopeo inspect --format '{{.Digest}}' "$target" 2>/dev/null || true)"
if [[ -n "$current" && "$current" != "$digest" ]]; then
  echo "::error::${image}:${version} exists with other content. Raise \"rebuild\" in pins.json."
  exit 1
fi
if [[ "$current" != "$digest" ]]; then
  skopeo copy --preserve-digests "oci-archive:$file" "$target"
fi
cosign sign --yes "${image}@${digest}"
echo "- \`${image}:${version}\` \`${digest}\`" >>"$GITHUB_STEP_SUMMARY"
