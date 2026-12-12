# Part 3: Copy the secrets and data, start and test

Nothing changes for visitors in this part: the DNS still points to the old servers.

The commands with `scp -3` run on your **PC** (PowerShell) and copy straight from an old VPS to the new one, using the SSH shortcuts `papermap.org`, `hexawar.io`, `angeluriot.com` and `infra`.

### I.&ensp;Images must be public

Each app repository builds its image on GitHub when its `main`/`master` branch changes (or with **Actions** → **Build image** → **Run workflow**). The first time, make each image public:
GitHub → your profile → **Packages** → the image → **Package settings** → **Change visibility** → **Public**.

* [ ] `papermap`, `hexawar`, `proverbot`, `portfolio`, `maze_solver` and `fly-battle` are listed and public

### II.&ensp;Secrets

1. Papermap and Proverbot: their `.env` are copied as they are.

	```powershell
	scp -3 papermap.org:~/Papermap/.env infra:/opt/infra/env/papermap.env
	scp -3 angeluriot.com:~/Proverbot/.env infra:/opt/infra/env/proverbot.env
	```

2. Mongo: create its admin account file on the VPS.

	```bash
	cd /opt/infra
	cp env/mongo.env.example env/mongo.env
	sed -i "s|<long random password>|$(openssl rand -hex 24)|" env/mongo.env
	cat env/mongo.env
	```

3. Hexawar: copy its `.env`, then edit it.

	```powershell
	scp -3 hexawar.io:~/Hexawar.io/.env infra:/opt/infra/env/hexawar.env
	```

	```bash
	nano /opt/infra/env/hexawar.env
	```

	* **Delete** the `MONGODB_URL` line (`compose.yml` sets it).
	* Set `MONGODB_USER` and `MONGODB_PASSWORD` to the values of `env/mongo.env`.
	* Keep `TOKEN_SECRET` as it is: changing it would log every player out.
	* Set `DOMAIN=https://www.hexawar.io` (the address players come back to after a Stripe payment).

4. Protect the files:

	```bash
	chmod 600 /opt/infra/env/*.env
	```

	* [ ] `ls /opt/infra/env` shows `papermap.env`, `proverbot.env`, `mongo.env` and `hexawar.env`

### III.&ensp;Data

```powershell
scp -3 -r angeluriot.com:~/Proverbot/data infra:/opt/infra/data/proverbot/
scp -3 -r angeluriot.com:~/Proverbot/queue infra:/opt/infra/data/proverbot/
scp C:\Users\angel\Backups\hexawar\hexawar-2026-12-11.archive.gz infra:/tmp/hexawar.archive.gz
```

`generated/` and `misc/` of Proverbot are not used by the bot: keep a copy on your PC if you want them.

```bash
sudo chown -R 1000:1000 /opt/infra/data/hexawar /opt/infra/data/proverbot
```

### IV.&ensp;Start everything except Proverbot

Proverbot must never run in two places at once (it would post twice): it is started during the switch.

```bash
cd /opt/infra
docker compose pull
docker compose up -d caddy papermap mongo hexawar portfolio maze_solver fly_battle
```

Restore the Hexawar accounts into the new Mongo:

```bash
docker compose exec -T mongo sh -c 'mongorestore -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --drop --archive --gzip' < /tmp/hexawar.archive.gz
docker compose exec -T mongo sh -c 'mongosh -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --quiet --eval "db.getSiblingDB(\"hexawar\").users.countDocuments()"'
```

* [ ] The last command prints the number of accounts (132 on 2026-12-11)

Wait one minute, then:

```bash
docker compose ps
```

* [ ] Every service shows `(healthy)`

### V.&ensp;Test before touching the DNS

These requests reach the new server directly (`--resolve`), as Cloudflare will later:

```bash
cat > /tmp/test.sh <<'EOF'
args=(-k -s -o /dev/null -w "%{http_code} %{redirect_url}\n")
for h in papermap.org www.papermap.org hexawar.io www.hexawar.io angeluriot.com www.angeluriot.com; do
  args+=(--resolve "$h:443:127.0.0.1" --resolve "$h:80:127.0.0.1")
done
for u in https://www.papermap.org/ https://www.papermap.org/health https://papermap.org/ \
         https://www.hexawar.io/ https://www.hexawar.io/health "https://www.hexawar.io/socket.io/?EIO=4&transport=polling" \
         https://angeluriot.com/ https://www.angeluriot.com/ https://www.angeluriot.com/portfolio/ \
         https://www.angeluriot.com/maze_solver/ https://www.angeluriot.com/jeu_college/ http://www.angeluriot.com/portfolio/; do
  printf "%-60s " "$u"; curl "${args[@]}" "$u"
done
EOF
bash /tmp/test.sh
```

* [ ] Every line shows `200`, except the redirects: `papermap.org` → `https://www.papermap.org/`, `angeluriot.com` → `https://www.angeluriot.com/`, `www.angeluriot.com/` → `/portfolio/`

Next: [Part 4: Switch the DNS, one domain at a time](04_dns_switch.md)
