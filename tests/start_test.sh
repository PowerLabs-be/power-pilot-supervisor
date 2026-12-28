#!/usr/bin/env bash
# Start the Supervisor in a Docker of its own, like the start script of the OS
# does, and let it update itself. An own Supervisor that can't do that any more is
# the worst mistake possible: then no device can be helped from a distance.
#
#   tests/start_test.sh <image>
#
# It uses the internet like a new device does, for the plugins. There is no OS
# around it, so it reports itself as unhealthy. That is normal here.
set -euo pipefail

image="${1:?usage: start_test.sh <image>}"
label() { docker inspect --format "{{index .Config.Labels \"io.hass.$1\"}}" "$image"; }
arch="$(label arch)"
version="$(label version)"
official="ghcr.io/home-assistant/${arch}-hassio-supervisor"
name="pp-test-$$"
out="$(mktemp -d)"

device() { docker exec -i "$name" "$@"; }
finish() {
  local result=$?
  if [[ $result != 0 ]]; then
    device docker logs --tail 80 hassio_supervisor 2>&1 || true
  fi
  docker rm --force --volumes "$name" "${name}-web" >/dev/null 2>&1 || true
  docker network rm "$name" >/dev/null 2>&1 || true
  rm -rf "$out"
  exit "$result"
}
trap finish EXIT

docker network create "$name" >/dev/null
docker run --detach --privileged --name "$name" --network "$name" \
  docker:29-dind@sha256:2e5afaf0dca61bfd7da2939d4d446772b9fdcd2f9da0d18a4613d4a454dfb30c --feature containerd-snapshotter=true >/dev/null
docker run --detach --name "${name}-web" --network "$name" --volume "$out:/www:ro" \
  --entrypoint python3 "$image" -m http.server 8000 --directory /www >/dev/null
web="$(docker inspect --format "{{(index .NetworkSettings.Networks \"$name\").IPAddress}}" "${name}-web")"

wait_for() { # <seconds> <what> <command...>
  local end=$((SECONDS + $1)) what="$2"
  shift 2
  until "$@" >/dev/null 2>&1; do
    if ((SECONDS > end)); then
      echo "start: $what takes too long" >&2
      return 1
    fi
    sleep 2
  done
}
wait_for 60 Docker device docker info

# The version file: that of Home Assistant, but no real Core, it is far too big
offer() { # <Supervisor version> <its image>
  curl -fsSL --retry 3 https://version.home-assistant.io/stable.json |
    jq --arg version "$1" --arg image "$2" \
      '.supervisor = $version | .images.supervisor = $image
      | .homeassistant |= map_values("2000.1.0")' >"$out/new"
  mv "$out/new" "$out/stable.json"
}

# The OS starts the tag latest, always under the official name
docker save "$image" | device docker load --quiet
device docker tag "$image" "$official:latest"
device sh -c 'mkdir -p /mnt/data/supervisor /run/supervisor /run/dbus /run/udev
  echo 0123456789abcdef0123456789abcdef >/etc/machine-id
  echo "{\"ignore_conditions\": [\"healthy\"]}" >/mnt/data/supervisor/jobs.json'
offer "$version" "ghcr.io/powerlabs-be/{arch}-power-pilot-supervisor"
machine=qemuarm-64
[[ "$arch" == aarch64 ]] || machine=qemux86-64
device docker run --detach --name hassio_supervisor --privileged \
  --volume /run/docker.sock:/run/docker.sock --volume /run/dbus:/run/dbus:ro \
  --volume /run/supervisor:/run/os --volume /run/udev:/run/udev:ro \
  --volume /etc/machine-id:/etc/machine-id:ro \
  --volume /mnt/data/supervisor:/data:rw,slave \
  --env SUPERVISOR_SHARE=/mnt/data/supervisor --env SUPERVISOR_NAME=hassio_supervisor \
  --env "SUPERVISOR_MACHINE=$machine" --env SUPERVISOR_HOST_CLI=1 \
  --env "SUPERVISOR_VERSION_URL=http://$web:8000/{channel}.json" \
  "$official:latest" >/dev/null

api() { # <path> <curl options...>
  local path="$1" token
  shift
  token="$(device cat /mnt/data/supervisor/homeassistant.json | jq -r .access_token)"
  device docker exec hassio_supervisor curl -fsS --max-time 60 "$@" \
    --header "Authorization: Bearer $token" "http://172.30.32.2/$path"
}
running() { [[ "$(api info | jq -r .data.state)" == running ]]; }
wait_for 300 "the start" running

device docker logs hassio_supervisor >"$out/log" 2>&1
if grep -A 30 Traceback "$out/log"; then
  echo "start: there is an error in the log" >&2
  exit 1
fi
# Only true when the version file came from our address
if ! api supervisor/info | jq -e --arg version "$version" \
  '.data | .version == $version and .version_latest == $version' >/dev/null; then
  echo "start: $version ignores SUPERVISOR_VERSION_URL, devices would leave us" >&2
  exit 1
fi
grep -F '[__main__]' "$out/log"
echo "$version runs and reads our version file"

# A next version, in a registry on the device
next=2099.01.0
device docker run --quiet --detach --publish 5000:5000 --name registry registry:2@sha256:a3d8aaa63ed8681a604f1dea0aa03f100d5895b6a58ace528858a7b332415373 >/dev/null
printf 'FROM %s\nLABEL io.hass.version=%s\n' "$image" "$next" |
  device docker build --quiet --platform "linux/${arch/aarch64/arm64}" --tag "localhost:5000/${arch}-next:$next" - >/dev/null
wait_for 60 "the registry" device docker push "localhost:5000/${arch}-next:$next"
offer "$next" "localhost:5000/{arch}-next"
updated() {
  # Refused when it is less than 30 seconds after the last time
  api supervisor/reload --request POST || true
  [[ "$(device docker image inspect --format '{{index .Config.Labels "io.hass.version"}}' \
    "$official:latest")" == "$next" ]]
}
wait_for 180 "the update to a next version" updated
echo "$version updates itself to a next version"
