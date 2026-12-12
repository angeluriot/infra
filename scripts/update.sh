#!/bin/sh
# Deploys new versions automatically: run every 5 minutes by systemd (see README.md).
#
# 1. This repository: pull the merged changes. If compose.yml changed, update the services
#    that are running. If the Caddyfile changed, reload Caddy (it keeps its old config if the
#    new one is invalid). New services are never started: a new project is started by hand.
#
# 2. The projects: for every RUNNING service labelled infra.auto_update in compose.yml (the
#    images built by GitHub), download the image again and restart the service only if the
#    image changed. Stopped services stay stopped, caddy and mongo are only updated by hand.
#
# To pin a service to an older version, set its tag in /opt/infra/.env (e.g. PAPERMAP_TAG=sha-1a2b3c4).
#
# Everything is inside main() so that the shell reads the whole file before running it:
# `git pull` may replace this very file while it runs.

main()
{
	set -eu
	cd "$(dirname "$0")/.."

	update_repository
	update_images
}

update_repository()
{
	# Run git as the owner of the folder, so root never owns files in it.
	# setpriv rather than runuser: no PAM session, so no extra lines in the journal.
	owner=$(stat -c %U .)
	owner_home=$(getent passwd "$owner" | cut -d: -f6)
	as_owner() { setpriv --reuid="$owner" --regid="$owner" --init-groups env HOME="$owner_home" "$@"; }
	before=$(as_owner git rev-parse HEAD)

	if ! out=$(as_owner git pull --ff-only --quiet 2>&1); then
		echo "infra: git pull failed, keeping the current version:"
		echo "$out"
		return 0
	fi

	after=$(as_owner git rev-parse HEAD)
	[ "$before" != "$after" ] || return 0

	changed=$(as_owner git diff --name-only "$before" "$after")
	echo "infra: updated to $(as_owner git log -1 --format='%h %s')"

	if echo "$changed" | grep -q '^compose.yml$'; then
		running=$(docker compose ps --services --status running | tr '\n' ' ')
		[ -z "${running% }" ] || docker compose up -d --no-deps $running 2>&1 | grep -E 'Recreate|Started' || true
	fi

	if echo "$changed" | grep -q '^caddy/'; then
		if docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile 2>&1; then
			echo "infra: Caddy reloaded"
		else
			echo "infra: the new Caddyfile was refused, Caddy keeps its previous config"
		fi
	fi

	if echo "$changed" | grep -q '^systemd/'; then
		cp systemd/infra-update.* /etc/systemd/system/
		systemctl daemon-reload
		echo "infra: systemd units updated"
	fi
}

update_images()
{
	targets=$(docker ps --filter label=infra.auto_update=true --format '{{.Label "com.docker.compose.service"}}' | sort -u | tr '\n' ' ')

	[ -n "${targets% }" ] || return 0

	# Quiet when nothing changes: show the pull output only if it fails
	out=$(docker compose pull --quiet $targets 2>&1) || { echo "$out"; exit 1; }
	docker compose up -d --no-deps $targets 2>&1 | grep -E 'Recreate|Started' || true
	docker image prune -f > /dev/null
}

main "$@"
