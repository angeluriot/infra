# Part 5: Everyday commands

Run them in `/opt/infra` on the VPS (`ssh infra`, then `cd /opt/infra`).

### State and logs

```bash
docker compose ps                      # every container and its health
docker compose logs -f --tail 100 hexawar   # logs of one service (Ctrl+C to quit)
docker stats --no-stream               # CPU and RAM per container
```

### Update an app by hand

The image is built by GitHub when the app's main branch changes. To run the new version:

```bash
docker compose pull papermap
docker compose up -d papermap
```

### Go back to an older version

Each build is also tagged with its commit (`sha-1a2b3c4`, visible in the GitHub package page):

```bash
PAPERMAP_TAG=sha-1a2b3c4 docker compose up -d papermap
```

The variables are `PAPERMAP_TAG`, `HEXAWAR_TAG`, `PROVERBOT_TAG`, `PORTFOLIO_TAG`, `MAZE_SOLVER_TAG` and `FLY_BATTLE_TAG`. Running `docker compose up -d papermap` without it goes back to `latest`.

### Change compose.yml or the Caddyfile

Edit them in this repository (pull request), then on the VPS:

```bash
git pull
docker compose up -d                                          # applies compose.yml changes
docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile   # applies Caddyfile changes
```

### Back up

`env/`, `certs/` and `data/` are the only things that can't be rebuilt from GitHub. A Mongo dump is safer than copying its files while it runs:

```bash
docker compose exec -T mongo sh -c 'mongodump -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --db hexawar --archive --gzip' > ~/hexawar-$(date +%F).archive.gz
sudo tar czf ~/infra-backup-$(date +%F).tar.gz --exclude=data/mongo env certs data
```

Then copy both files to your PC:

```powershell
scp "infra:~/*-20*.gz" C:\Users\angel\Backups\infra\
```

### Free disk space

```bash
docker image prune -f      # removes images no container uses anymore
```

**Never run `docker system prune --volumes`** on this server: it can delete data of a stopped container.
