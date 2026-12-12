# Infra

One server, many projects. Every project runs in its own Docker container, and a single [Caddy](https://caddyserver.com) container sends each visitor to the right one.

```mermaid
flowchart TD
    V([Visitors]) -->|HTTPS| CF[Cloudflare<br/>DNS + proxy]
    CF -->|"HTTPS, ports 80 and 443<br/>(Cloudflare Origin certificate)"| C
    subgraph S["Server (only Caddy has public ports)"]
        C["Caddy<br/>routes by domain and path"]
        C --> W[Web app]
        C --> T[Static site]
        W --> D[(Database)]
        B[Bot, worker...]
    end
```

* **Every project is a Docker image**, built by GitHub Actions when its default branch changes and stored on GHCR (`ghcr.io/angeluriot/<project>`), tagged `latest` and `sha-<commit>`. The server never builds anything: it downloads images and starts them.
* **Deploys are automatic**: every 5 minutes, [`scripts/update.sh`](scripts/update.sh) pulls this repository (applying changes to `compose.yml` and the Caddyfile), downloads the new images of the running projects and restarts the ones that changed. Merging to a project's default branch, or to this repository, is enough: it is online a few minutes later.
* **[`compose.yml`](compose.yml)** lists every container: its image, secrets, data folders and healthcheck.
* **[`caddy/Caddyfile`](caddy/Caddyfile)** says which domain and path go to which container, and redirects the bare domains to `www`.
* Containers reach each other by service name (`http://my-app:3000`, `mongodb://mongo:27017`) on Compose's private network. Only Caddy publishes ports.

## Files

| Path | In git | What it is |
| --- | --- | --- |
| `compose.yml` | yes | Every container |
| `caddy/Caddyfile` | yes | Routing, redirects, certificates |
| `env/<project>.env.example` | yes | Template of a project's secrets |
| `.github/workflows/build-image.yml` | yes | Shared workflow that builds and pushes a project's image |
| `scripts/update.sh`, `systemd/` | yes | Automatic deploys, run every 5 minutes |
| `env/<project>.env` | **no** | Real secrets, only on the server |
| `certs/` | **no** | Cloudflare Origin certificates, only on the server |
| `data/` | **no** | Everything a container must keep between restarts, only on the server |
| `.env` | **no** | Optional version pins (see [Everyday commands](#everyday-commands)) |

On the server the repository lives in `/opt/infra`. **`env/`, `certs/` and `data/` are the only things to back up**: everything else comes back from GitHub.

## Add a project

### 1. Make it a Docker image

In the project's repository, add a `Dockerfile` (and a `.dockerignore` that excludes `.git`, `.env` and `node_modules`). A few rules make it fit here:

* **No secrets in the image.** Read them from environment variables at startup: they come from `env/<project>.env`.
* **Listen on a fixed port** (for example `3000`). No need to publish it, Caddy reaches it from inside.
* **Write only in one folder** (for example `/app/data`), mounted from `data/<project>/` on the server. Anything else is lost on update.
* **Keep private files out of the image.** The images are public, so files the project needs but that are not in git (private assets, generated files, a queue...) live in `data/<project>/` on the server and are mounted into the container (see step 3).
* **Run as a non-root user** (`USER node` in Node images).
* **Answer a health route** (`GET /health` → `200`) for a web app, so Docker and the monitoring know it works. A bot with no port can touch a file every minute instead (see `proverbot` in `compose.yml`).

A static site only needs:

```dockerfile
FROM caddy:2-alpine
COPY . /srv
CMD ["caddy", "file-server", "--root", "/srv", "--listen", ":80"]
```

### 2. Build it on GitHub

Add `.github/workflows/build.yml` to the project (with its real default branch):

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

Optional inputs: `context` (default `.`) and `dockerfile` (default `Dockerfile`). The image also gets a `GIT_SHA` build argument, handy to show the running version in `/health`.

The image of a public repository is public, so the server can download it. For a private repository, make the image public after the first build: GitHub → your profile → **Packages** → the image → **Package settings** → **Change visibility** → **Public**.

### 3. Add it to `compose.yml`

```yaml
  my-app:
    <<: *common
    image: ghcr.io/angeluriot/my-app:${MY_APP_TAG:-latest}
    env_file: env/my-app.env             # only if it has secrets
    volumes:
      - ./data/my-app:/app/data          # only if it keeps files
    healthcheck:
      test: ["CMD", "node", "-e", "fetch('http://127.0.0.1:3000/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 30s
    labels:
      infra.project: "My app"
      infra.auto_update: "true"
      infra.url: "https://www.my-app.com"
      infra.health: "https://www.my-app.com/health"
```

* If it has secrets, commit `env/my-app.env.example` with the variable names and fake values.
* If it needs files that are not in git, mount each folder from `data/my-app/` (add `:ro` at the end if the project only reads it):

	```yaml
	    volumes:
	      - ./data/my-app/assets:/app/assets:ro
	      - ./data/my-app/queue:/app/queue
	```

	Copy them once from your PC with `scp -r assets infra:/opt/infra/data/my-app/`. They are backed up with the rest of `data/` (see [Everyday commands](#everyday-commands)). If the project's code imports one of these files, compile it when the container starts rather than in the image (see `proverbot`).
* If it needs a database, add it as another service with its data in `data/` (see `mongo`), and no `ports:`.
* `infra.auto_update` lets `scripts/update.sh` deploy each new image. The other `labels` are for the future monitoring server: keep them up to date.

### 4. Route it in `caddy/Caddyfile`

**On a new domain**: write the site once as a snippet, then serve it on `www` over HTTPS and HTTP, and redirect the bare domain:

```caddyfile
(my-app) {
	import access_log
	reverse_proxy my-app:3000 {
		import real_ip
	}
}

https://www.my-app.com {
	import origin_cert my-app.com
	import my-app
}
http://www.my-app.com {
	import my-app
}
https://my-app.com {
	import origin_cert my-app.com
	redir https://www.my-app.com{uri} permanent
}
http://my-app.com {
	redir https://www.my-app.com{uri} permanent
}
```

**Under a path of an existing domain** (a static site): add `import static_site <path> <service> <fallback>` in that domain's snippet, for example `import static_site my-app my-app /`. Unknown files redirect to `<fallback>` instead of showing an error page.

`real_ip` passes the visitor's real IP to the app in `X-Real-IP`, `X-Forwarded-For` and `X-Client-IP`. Use one of those headers in the app, never the socket address (it is always Caddy's).

### 5. Domain and certificate (new domain only)

1. Cloudflare → **DNS**: an `A` record for the bare domain and one for `www`, both pointing to the server's IP, **Proxied** (orange cloud).
2. Cloudflare → **SSL/TLS** → **Origin Server** → **Create Certificate** (RSA, hostnames `my-app.com` and `*.my-app.com`, 15 years). Save the two blocks on the server as `certs/my-app.com.pem` and `certs/my-app.com.key` (the key is shown only once), then `chmod 600 certs/*.key`.
3. Cloudflare → **SSL/TLS** → **Overview**: mode **Full (strict)**.

The Origin certificate is only trusted by Cloudflare, so the records must stay proxied.

### 6. Deploy

Merge the changes to this repository. Within 5 minutes the server pulls them and reloads Caddy, but it never starts a new service by itself: put its files in place and start it once:

```bash
cd /opt/infra
git pull                               # if the server has not pulled it yet
nano env/my-app.env                    # if it has secrets
mkdir -p data/my-app                   # if it keeps files or needs files not in git (copy them here)
sudo chown -R 1000:1000 data/my-app    # 1000 = the "node" user that runs the container
docker compose up -d my-app            # starts the new container
docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile
docker compose ps                      # wait for "healthy"
```

From then on, every merge to the project's default branch is deployed automatically.

## Everyday commands

Run them in `/opt/infra` on the server.

```bash
docker compose ps                          # every container and its health
docker compose logs -f --tail 100 my-app   # logs of one container (Ctrl+C to quit)
docker stats --no-stream                   # CPU and RAM per container
```

**Deploys** happen on their own a few minutes after GitHub built a new image. To see them, or to deploy right away:

```bash
sudo journalctl -u infra-update --since today   # what the automatic deploys did
sudo systemctl start infra-update           # check for new images now
```

**Go back to an older version** with the commit tag shown on the package page: set the service's `<NAME>_TAG` variable (see `compose.yml`) in `/opt/infra/.env`, so the automatic deploys keep it. Delete the line to go back to `latest`:

```bash
echo "MY_APP_TAG=sha-1a2b3c4" >> .env
docker compose up -d my-app
```

**Back up** `env/`, `certs/` and `data/`. Dump databases rather than copying their files while they run, for example for Mongo:

```bash
docker compose exec -T mongo sh -c 'mongodump -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --archive --gzip' > ~/mongo-$(date +%F).archive.gz
sudo tar czf ~/infra-$(date +%F).tar.gz --exclude=data/mongo env certs data
```

**Free disk space** with `docker image prune -f`. **Never run `docker system prune --volumes`**: it can delete the data of a stopped container.

## Set up a new server

On a fresh **Debian** server, with your SSH key already allowed:

1. **Lock SSH** to keys only (check first that the key login works):

	```bash
	echo -e "PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no" | sudo tee /etc/ssh/sshd_config.d/99-hardening.conf
	sudo systemctl restart ssh
	```

2. **Firewall**: `sudo apt install -y ufw && sudo ufw allow 22/tcp && sudo ufw allow 80/tcp && sudo ufw allow 443/tcp && sudo ufw enable`

3. **Git and Docker**: `sudo apt install -y git`, then Docker from [its official repository](https://docs.docker.com/engine/install/debian/), then `sudo usermod -aG docker $USER` and log in again.

4. **This repository**:

	```bash
	sudo mkdir -p /opt/infra && sudo chown $USER:$USER /opt/infra
	git clone https://github.com/angeluriot/infra.git /opt/infra
	cd /opt/infra
	mkdir -p env certs data/caddy
	```

5. Put the secrets in `env/`, the certificates in `certs/` and the data in `data/` (from a backup or the previous server), then `docker compose up -d`.

6. **Automatic deploys**:

	```bash
	sudo cp /opt/infra/systemd/infra-update.* /etc/systemd/system/
	sudo systemctl daemon-reload
	sudo systemctl enable --now infra-update.timer
	```
