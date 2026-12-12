#!/bin/sh
# Deploys new versions automatically: run every few minutes by systemd (see README.md).
#
# For every RUNNING service labelled infra.auto_update in compose.yml (the images built by
# GitHub), download the image again and restart the service only if the image changed.
# Stopped services stay stopped, and the other images (caddy, mongo) are only updated by hand.
#
# To pin a service to an older version, set its tag in /opt/infra/.env (e.g. PAPERMAP_TAG=sha-1a2b3c4).

set -eu
cd "$(dirname "$0")/.."

targets=$(docker ps --filter label=infra.auto_update=true --format '{{.Label "com.docker.compose.service"}}' | sort -u | tr '\n' ' ')

[ -n "${targets% }" ] || exit 0

# Quiet when nothing changes: show the pull output only if it fails
out=$(docker compose pull --quiet $targets 2>&1) || { echo "$out"; exit 1; }
docker compose up -d --no-deps $targets 2>&1 | grep -E 'Recreate|Started' || true
docker image prune -f > /dev/null
