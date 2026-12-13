# DEPLOY.md — Agri Planner on Oracle Cloud Always Free

> **STATUS: READY-TO-RUN — not yet executed.** This document is the runbook for
> moving the backend to Oracle Cloud Infrastructure (OCI) Always Free
> resources. Follow it only when the team says **"connect it"**. Until then all
> work runs on the local sandbox (`127.0.0.1:8091`) and the live LAN box
> (`192.168.137.1:8090`).

## Goal

Run PocketBase (the whole API + web/PWA host) on an **Automate-compatible**
single VM, fronted by HTTPS. The Flutter app points its server URL at the
deployed host.

## Cost / quotas used (Always Free)

- 2 × AMD Micro (1/8 OCPU, 1 GB RAM) **or** 1 × Arm Ampere A1 (4 OCPU, 24 GB)
- 200 GB block storage total (across all block volumes)
- ~10 TB outbound data / month
- 1 ephemeral IP is included with the VNIC; a reserved public IP is cheap but
  a static IP avoids re-configuring the app when the VM restarts.

**Recommendation:** 1 × AMD Micro for PocketBase is plenty (single-binary, SQLite).

## Architecture

```
Phone / Chrome (Agri Planner app)
   │  HTTPS :443
   ▼
Caddy (reverse proxy + automatic TLS, on the VM)
   │  proxy_pass http://127.0.0.1:8090
   ▼
PocketBase serve --http=127.0.0.1:8090        // NOT exposed to the internet
   └── pb_data / pb_migrations / pb_hooks
```

HTTPS is mandatory for the PWA service worker and for real-device installs;
PocketBase itself stays bound to loopback only.

---

## Step 0 — Prerequisites

- OCI Free Tier account at https://cloud.oracle.com, home region selected.
- `oci` CLI or the web console (this runbook uses the web console — no CLI needed).
- SSH keypair already created (console can generate one).

## Step 1 — Create the VM (Compute → Instances → Create instance)

1. Name: `agriplanner-pb`.
2. Image: **Ubuntu 24.04 (Minimal)**, shape: **VM.Standard.E2.1.Micro**
   (AMD) — select when the shape filter says "Always Free eligible".
3. Add your SSH public key.
4. Boot volume: keep default (Always Free includes storage).
5. Create, wait for "Running", note the **Public IP** (e.g. `150.230.12.34`).

## Step 2 — Open the firewall

OCI security lists and Ubuntu's ufw both need port 443 (HTTPS). SSH 22 is
usually already open.

**OCI (Virtual Cloud Networks → security list → Add Ingress Rule):**
- Source 0.0.0.0/0, destination port **TCP 443**, allow.
- (Optional) TCP 80 for Caddy's TLS challenge — Caddy can do TLS via DNS so
  80 is not strictly required; keep 443 only for a stricter posture.

**On the VM:**
```bash
sudo ufw allow 22/tcp
sudo ufw allow 443/tcp
sudo ufw enable
```
(If you prefer no ufw, the OCI security list alone is sufficient.)

## Step 3 — Install PocketBase

```bash
ssh ubuntu@<public-ip>
cd /srv
sudo mkdir -p /srv/pocketbase
cd /srv/pocketbase
PB_VER=0.40.4   # match backend/pocketbase.exe version if you want zero surprises
sudo apt-get update && sudo apt-get install -y wget unzip
sudo wget https://github.com/pocketbase/pocketbase/releases/download/v${PB_VER}/pocketbase_${PB_VER}_linux_amd64.zip
sudo unzip -o pocketbase_${PB_VER}_linux_amd64.zip
```

## Step 4 — Upload the project data

Upload the backend hooks, migrations, and a *freshly seeded* `pb_data`
(farm/user data travels in a backup snapshot):

**Locally:**
```powershell
powershell -ExecutionPolicy Bypass -File tools\backup_pb.ps1
# produce / untar $dest on the VM, then:
scp -r backend\pb_migrations  ubuntu@<public-ip>:/srv/pocketbase/
scp -r backend\pb_hooks      ubuntu@<public-ip>:/srv/pocketbase/
scp -r backend\pb_backup_*   ubuntu@<public-ip>:/srv/pocketbase/   # → rename to pb_data
```

> Windows `scp` ships with OpenSSH. If a path has spaces, quote it on both ends.

## Step 5 — First-run superuser

PocketBase creates the superuser from environment variables on first start.
Do this **once**, before the systemd start:

```bash
sudo env FIRST_SUPERUSER=admin@agri.test \
          FIRST_SUPERUSER_PASSWORD='<superuser-password>' \
          /srv/pocketbase/pocketbase superuser upsert
```

## Step 6 — systemd service + Caddy

`/etc/systemd/system/pocketbase.service`:
```ini
[Unit]
Description=PocketBase for Agri Planner
After=network.target

[Service]
WorkingDirectory=/srv/pocketbase
ExecStart=/srv/pocketbase/pocketbase serve --http=127.0.0.1:8090
Restart=always
RestartSec=3
User=ubuntu

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now pocketbase
curl http://127.0.0.1:8090/api/health   # expect {"code":200}
```

Caddy (reverse proxy + automatic HTTPS):
```bash
curl -s https://caddyserver.com/api/download?os=linux\&arch=amd64 -o /usr/local/bin/caddy
sudo chmod +x /usr/local/bin/caddy
sudo mkdir -p /etc/caddy
```

`/etc/caddy/Caddyfile`:
```
agriplanner.example.com {
    reverse_proxy 127.0.0.1:8090
    encode gzip
    header {
        Strict-Transport-Security "max-age=31536000"
        X-Content-Type-Options nosniff
    }
}
```

```bash
sudo systemctl enable caddy   # (service unit from the Caddy docs)
sudo systemctl start caddy    # fire-and-forget; Caddy provisions the TLS cert
```

> Use your real domain (e.g. a `agriplanner.*` subdomain). The domain must
> point to the VM's public IP (A record) before Caddy can issue the cert.

## Step 7 — Point the app at the deployed server

Options, in increasing sophistication:

1. **In-app (any build):** Settings → server row → **Connect to your farm
   server** → `https://agriplanner.example.com` → Save & connect.
2. **Production build** (bakes the URL so users never touch Settings):
   ```powershell
   flutter build apk --release --dart-define=DEFAULT_SERVER_URL=https://agriplanner.example.com
   ```
   Web: `flutter build web --dart-define=DEFAULT_SERVER_URL=https://agriplanner.example.com`
   then deploy `build/web` into `backend/pb_public` (or a static host) — the
   PWA manifest (`web/manifest.json`) and theme are already branded.

## Step 8 — Ongoing housekeeping

Backups / snapshots:
```bash
# native SQLite checkpoint + tar (server keeps running; restarts apply)
sudo systemctl stop pocketbase
sudo tar -czf /srv/backups/pb_$(date +%F).tar.gz -C /srv/pocketbase pb_data
sudo systemctl start pocketbase
```
Schedule via cron (`crontab -e`):
```
30 2 * * *  (stop pc; tar -czf ...; start pb)   # or use OCI Block Volume snapshots
```

- `sudo journalctl -u pocketbase -f` — logs.
- Apply new `pb_migrations`/`pb_hooks`: upload the folder, restart the service.
- OS updates: `sudo apt update && sudo apt upgrade`.

## Rollback / notes

- To revert: restore a `pb_backup_*` tar into `/srv/pocketbase/pb_data` and
  restart — no other moving parts.
- The live LAN box stays on `192.168.137.1:8090`; the Oracle host is an
  additional backend, not a replacement, unless decided otherwise.
- Migrations run automatically on each PocketBase start (v0.23-style compat
  shim already in the repo).

## Go-live checklist

- [ ] VM running, security list allows 443
- [ ] `curl https://agriplanner.example.com/api/health` → 200
- [ ] Demo + a fresh user register + log in
- [ ] E2E smoke on the deployed URL:
  ```powershell
  powershell -ExecutionPolicy Bypass -File tools\live_e2e.ps1 -Server https://agriplanner.example.com
  ```
- [ ] PWA installs on Chrome (manifest + service worker over HTTPS)
- [ ] Full `flutter test` green against the deployed backend config