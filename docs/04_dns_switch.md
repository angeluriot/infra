# Part 4: Switch the DNS, one domain at a time

The records are proxied by Cloudflare, so a change of IP takes effect in a few seconds. **To undo a step, put the old IP back** (and the SSL mode back to Flexible). Keep the old servers running during this whole part.

Before each domain, **write down the old IP** shown in Cloudflare, to be able to undo.

### I.&ensp;www.angeluriot.com

1. Cloudflare → `angeluriot.com` → **DNS** → edit the `A` records `angeluriot.com` and `www`: content = IP of the new VPS, keep **Proxied**. Don't touch `tv`, `request` and the `CAA` records.
2. In a private browser window, open `https://angeluriot.com`, then the portfolio, Maze solver and Fly Battle.

	* [ ] `angeluriot.com` ends on `https://www.angeluriot.com/portfolio/` and the 3 sites work

3. **SSL/TLS** → **Overview** → **Configure** → **Full (strict)**. `tv.` and `request.` are "DNS only", so this setting doesn't apply to them.

	* [ ] The 3 sites still work

### II.&ensp;Proverbot

Do it **outside the posting hours** (14:00, 17:00 and 21:00, Paris time), so that no post is lost or sent twice.

1. On the old server (`ssh angeluriot.com`), stop the bot:

	```bash
	forever list
	forever stop ~/Proverbot/build/sources/main.js
	```

	* [ ] `forever list` doesn't show Proverbot anymore

2. On your PC, copy the queue again (it may have changed), then start the bot on the new server:

	```powershell
	scp -3 -r angeluriot.com:~/Proverbot/queue infra:/opt/infra/data/proverbot/
	```

	```bash
	cd /opt/infra
	sudo chown -R 1000:1000 data/proverbot
	docker compose up -d proverbot
	docker compose logs -f proverbot
	```

	* [ ] No error in the logs (Ctrl+C to quit), and after 2 minutes `docker compose ps proverbot` shows `(healthy)`

### III.&ensp;papermap.org

1. Cloudflare → `papermap.org` → **DNS** → edit `papermap.org` and `www`: IP of the new VPS, **Proxied**.
2. Open `https://www.papermap.org` (and check `https://papermap.org` redirects to it), a map, and the search.

	* [ ] Papermap works

3. **SSL/TLS** → **Full (strict)**.

	* [ ] Papermap still works

> The old Papermap server stays useful for now: its CD (`cd.yml`) and its Discord notifications (`pr.yml`, `issue.yml`) still connect to it. They are moved to the new server in the CD part, before that server is cancelled.

### IV.&ensp;hexawar.io

1. Cloudflare → `hexawar.io` → **DNS** → edit `hexawar.io` and `www`: IP of the new VPS, **Proxied**.
2. Open `https://www.hexawar.io` (and check `https://hexawar.io` redirects to it), log into an existing account and play a game.

	* [ ] The account still has its level and skins, and the game runs

3. **SSL/TLS** → **Full (strict)**.

	* [ ] Hexawar still works

### V.&ensp;Afterwards

After about a week without problems:

1. Make a last backup of each old server (Mongo dump, `~/Proverbot`, `~/Portfolio`).
2. Cancel the old servers at OVH, once their CD and Discord jobs are moved (CD part).

Next: [Part 5: Everyday commands](05_operations.md)
