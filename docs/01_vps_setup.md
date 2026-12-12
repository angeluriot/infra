# Part 1: Set up the VPS

Target: a fresh **Ubuntu 24.04** VPS at OVH, at least **4 GB of RAM** (Papermap alone may use up to 2 GB).

### I.&ensp;User and SSH key

1. Connect with the account given by OVH (usually `ubuntu`), then create your own user:

	```bash
	sudo adduser angel
	sudo usermod -aG sudo angel
	```

2. On your **PC** (PowerShell), send your SSH key to the new user (type the password one last time):

	```powershell
	type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh angel@<VPS_IP> "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
	```

3. Add a shortcut at the end of `C:\Users\<you>\.ssh\config`:

	```
	Host infra
	  HostName <VPS_IP>
	  User angel
	  IdentityFile ~/.ssh/id_ed25519
	```

	* [ ] `ssh infra` connects **without asking for a password**

4. Only once the previous check works, forbid password logins on the VPS:

	```bash
	echo -e "PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no" | sudo tee /etc/ssh/sshd_config.d/99-hardening.conf
	sudo systemctl restart ssh
	```

	* [ ] In a **new** PowerShell window, `ssh infra` still connects (keep the old one open until then)

### II.&ensp;Firewall

```bash
sudo ufw allow 22/tcp comment 'SSH'
sudo ufw allow 80/tcp comment 'HTTP'
sudo ufw allow 443/tcp comment 'HTTPS'
sudo ufw enable
sudo ufw status numbered
```

* [ ] The last command shows the 3 rules and `Status: active`

> Docker opens the ports of a container itself, without asking ufw. That's fine here: only Caddy publishes ports (80 and 443), and Mongo has none.

### III.&ensp;Docker

1. Install Docker from its official repository:

	```bash
	sudo apt update && sudo apt install -y ca-certificates curl
	sudo install -m 0755 -d /etc/apt/keyrings
	sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
	echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" | sudo tee /etc/apt/sources.list.d/docker.list
	sudo apt update && sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
	```

2. Let your user run Docker without `sudo`, then log out and back in:

	```bash
	sudo usermod -aG docker angel
	exit
	```

	* [ ] After reconnecting, `docker compose version` prints a version

### IV.&ensp;The infra repository

```bash
sudo mkdir -p /opt/infra && sudo chown angel:angel /opt/infra
git clone https://github.com/angeluriot/infra.git /opt/infra
cd /opt/infra
mkdir -p env certs data/caddy data/mongo data/hexawar data/proverbot/data data/proverbot/queue
```

The Hexawar and Proverbot containers run as the user `node` (id 1000), so they need to own their data folders. Run this again after copying files into them:

```bash
sudo chown -R 1000:1000 /opt/infra/data/hexawar /opt/infra/data/proverbot
```

* [ ] `ls /opt/infra` shows `compose.yml`, `Caddyfile`, `env`, `certs` and `data`

Next: [Part 2: Cloudflare Origin certificates](02_certificates.md)
