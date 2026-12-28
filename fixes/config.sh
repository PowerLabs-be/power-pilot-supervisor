# shellcheck shell=bash disable=SC2034
# For ../fixes.sh. The version is in pins.json.
UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/home-assistant/supervisor}"
official="$(python3 pins.py supervisor)"
PINNED="${PINNED:-$official}"
[[ "$PINNED" != "$official" ]] || PINNED_COMMIT="$(python3 pins.py commit)"
