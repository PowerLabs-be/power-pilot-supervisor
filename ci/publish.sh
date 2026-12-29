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
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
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
# The raw text, because what is there can also be a list of images for several
# processors, and then skopeo looks for the one of this computer
if skopeo inspect --raw "$target" >"$tmp/there" 2>"$tmp/error"; then
  current="$(skopeo manifest-digest "$tmp/there")"
elif grep -q "manifest unknown" "$tmp/error"; then
  # Only a clear "not there" is a reason to push, a registry with a problem is not
  current=""
else
  echo "::error::Can't see if ${image}:${version} exists: $(<"$tmp/error")"
  exit 1
fi
if [[ -n "$current" && "$current" != "$digest" ]]; then
  echo "::error::${image}:${version} exists with other content. Raise \"rebuild\" in pins.json."
  exit 1
fi
if [[ "$current" != "$digest" ]]; then
  skopeo copy --preserve-digests "oci-archive:$file" "$target"
fi
cosign sign --yes "${image}@${digest}"
echo "- \`${image}:${version}\` \`${digest}\`" >>"$GITHUB_STEP_SUMMARY"
