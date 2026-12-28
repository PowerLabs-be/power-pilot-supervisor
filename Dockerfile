# check=skip=InvalidDefaultArgInFrom
# The official Home Assistant Supervisor with our fixes. Use build.sh, it fills in
# the arguments from pins.json.
ARG BUILD_FROM
FROM ${BUILD_FROM} AS supervisor

ARG BUILD_VERSION

RUN --mount=type=bind,target=/tmp/power-pilot \
    /tmp/power-pilot/apply.sh "${BUILD_VERSION}" /tmp/power-pilot/fixes \
    && cp /tmp/power-pilot/NOTICE /usr/src/supervisor/NOTICE

# io.hass.version must be equal to the tag: after an update the Supervisor looks
# for its own image by this label and deletes the others. The other io.hass labels
# come from the official image.
LABEL \
    io.hass.version="${BUILD_VERSION}" \
    org.opencontainers.image.authors="Power Labs, based on work by The Home Assistant Authors" \
    org.opencontainers.image.description="Home Assistant Supervisor with fixes by Power Labs. Not affiliated with or endorsed by the Open Home Foundation or Nabu Casa." \
    org.opencontainers.image.documentation="https://github.com/PowerLabs-be/power-pilot-supervisor" \
    org.opencontainers.image.licenses="Apache-2.0" \
    org.opencontainers.image.source="https://github.com/PowerLabs-be/power-pilot-supervisor" \
    org.opencontainers.image.title="Power Pilot Supervisor" \
    org.opencontainers.image.url="https://github.com/PowerLabs-be/power-pilot-supervisor" \
    org.opencontainers.image.vendor="Power Labs" \
    org.opencontainers.image.version="${BUILD_VERSION}"


# Only to run the tests of Home Assistant, never published
FROM supervisor AS test
RUN apk add --no-cache dbus \
    && UV_EXTRA_INDEX_URL="" uv pip install --no-cache -r /usr/src/supervisor/requirements_tests.txt


# The default target
FROM supervisor
