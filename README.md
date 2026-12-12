# infra

Everything that runs on the shared VPS: **Papermap**, **Hexawar.io** (+ MongoDB), **Proverbot** and **www.angeluriot.com** (Portfolio, Maze solver, Fly Battle).

```
                   Cloudflare (HTTPS, orange cloud)
                                 │
                       VPS ports 80 / 443
                                 │
                              ┌──┴──┐
                              │Caddy│  routes by domain and path
                              └──┬──┘
        ┌───────────────┬────────┴────────┬─────────────────────────────┐
  papermap.org      hexawar.io     www.angeluriot.com             (no port)
        │               │          /portfolio/  /maze_solver/        proverbot
    papermap         hexawar ── mongo   /jeu_college/                     │
                                 portfolio  maze_solver  fly_battle    posts on X
```

* **Caddy** is the only container with public ports. It sends each request to the right container and talks HTTPS with Cloudflare using a Cloudflare Origin certificate.
* Every app is a **Docker image** built by GitHub Actions (each repository calls [`build-image.yml`](.github/workflows/build-image.yml)) and stored on GHCR: `ghcr.io/angeluriot/<app>:latest` and `:sha-<commit>`.
* The VPS never builds anything: it only downloads images (`docker compose pull`) and starts them.

## Files

| Path | In git | What it is |
| --- | --- | --- |
| `compose.yml` | yes | Every container, its image, volumes, healthcheck |
| `Caddyfile` | yes | Which domain / path goes to which container |
| `env/*.env.example` | yes | Templates of the secrets files |
| `.github/workflows/build-image.yml` | yes | Shared workflow that builds and pushes an app image |
| `docs/` | yes | Step by step guides |
| `env/*.env` | **no** | Secrets of each app (only on the VPS) |
| `certs/` | **no** | Cloudflare Origin certificates (only on the VPS) |
| `data/` | **no** | Mongo, Proverbot data and queue, Hexawar blacklist (only on the VPS) |

On the VPS, the repository lives in `/opt/infra`. **`env/`, `certs/` and `data/` are the only things to back up**: everything else comes back from GitHub.

## Guides

1. [Set up the VPS](docs/01_vps_setup.md)
2. [Cloudflare Origin certificates](docs/02_certificates.md)
3. [Copy the secrets and data, start and test](docs/03_migration.md)
4. [Switch the DNS, one domain at a time](docs/04_dns_switch.md)
5. [Everyday commands: update, rollback, logs, backup](docs/05_operations.md)

## Add the build to an app repository

Create `.github/workflows/build.yml` in the app repository (with its real default branch):

```yaml
name: Build image

on:
  push:
    branches:
      - main
  workflow_dispatch:

jobs:
  build:
    permissions:
      contents: read
      packages: write
    uses: angeluriot/infra/.github/workflows/build-image.yml@main
    with:
      image: my-app
```

Optional inputs: `context` (default `.`) and `dockerfile` (default `Dockerfile`).
