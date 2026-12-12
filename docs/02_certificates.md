# Part 2: Cloudflare Origin certificates

Visitors talk HTTPS with Cloudflare. Between Cloudflare and the VPS, Caddy uses a **Cloudflare Origin certificate**: free, valid 15 years, nothing to renew. It is only trusted by Cloudflare, so the records of these domains must stay **proxied (orange cloud)**.

`tv.` and `request.angeluriot.com` are not concerned: they are "DNS only" and keep their own certificates on the media server.

### I.&ensp;Create one certificate per domain

Do this for `papermap.org`, `hexawar.io` and `angeluriot.com`:

1. Cloudflare dashboard → the domain → **SSL/TLS** → **Origin Server** → **Create Certificate**.
2. Keep "Generate private key and CSR with Cloudflare", key type **RSA (2048)**.
3. Hostnames: `<domain>` and `*.<domain>` (the default). Validity: **15 years**. Click **Create**.
4. On the VPS, paste the two blocks into files named after the domain:

	```bash
	nano /opt/infra/certs/<domain>.pem   # the "Origin Certificate" block
	nano /opt/infra/certs/<domain>.key   # the "Private Key" block (shown only once!)
	```

### II.&ensp;Protect the keys

```bash
chmod 600 /opt/infra/certs/*.key
ls -l /opt/infra/certs
```

* [ ] The folder holds 6 files: `papermap.org.pem/.key`, `hexawar.io.pem/.key`, `angeluriot.com.pem/.key`

The SSL mode of each domain stays **Flexible** for now: Caddy also answers plain HTTP, so nothing breaks. It is switched to **Full (strict)** during the DNS switch ([Part 4](04_dns_switch.md)).

Next: [Part 3: Copy the secrets and data, start and test](03_migration.md)
