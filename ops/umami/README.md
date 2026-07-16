# Private Umami analytics for Shudflow

This directory contains recovery-safe deployment references for the private Umami 3.2.0 instance. Production currently runs natively on Windows Server 2022 with PostgreSQL 18, Node.js 22 and Caddy. The Docker Compose files remain as a Linux migration option; `.env` must never be committed.

## 1. DNS and resource check

Create an `A` record in Namecheap:

- Host: `analytics`
- Value: `145.63.134.87`
- TTL: `Automatic`

Before installing, verify that n8n is healthy and that the VPS has at least 1 GiB available RAM and 2 GiB available disk:

```sh
free -h
df -h /
docker ps
```

Stop if resources are below the requirement. Do not stop or recreate the n8n containers.

## 2. Production deployment (Windows Server)

The live application is pinned to the official `v3.2.0` tag in `C:\Services\umami`. PostgreSQL listens only on `127.0.0.1`/`::1`, while Umami listens only on `127.0.0.1:3001`. `PRIVATE_MODE=1` and `DISABLE_TELEMETRY=1` are stored in the ACL-protected `.env` file.

`windows/start-umami.ps1` is registered as the `Umami Analytics` startup task under the local `SYSTEM` account. Task Scheduler restarts it one minute after an unexpected exit. The script loads secrets without writing them to logs and rotates application logs at 10 MiB.

The source installation is intentionally started through the root Next.js server on Windows. The generated pnpm standalone tree contains Windows symlinks that raise `EPERM`; the root server avoids that platform-specific failure while retaining the production build.

## 3. Optional Linux/Docker migration

```sh
sudo install -d -m 700 /opt/umami /opt/backups/umami
sudo cp compose.yaml backup.sh restore-test.sh /opt/umami/
cd /opt/umami
printf 'POSTGRES_PASSWORD=%s\nAPP_SECRET=%s\n' "$(openssl rand -hex 32)" "$(openssl rand -hex 32)" | sudo tee .env >/dev/null
sudo chmod 600 .env
sudo chmod 700 backup.sh restore-test.sh
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
```

Umami binds only to `127.0.0.1:3001`. PostgreSQL has no host port.

## 4. Caddy

Add `Caddyfile.snippet` to the existing Caddy configuration without changing the n8n host. Validate before reloading:

```sh
sudo caddy validate --config /etc/caddy/Caddyfile
sudo systemctl reload caddy
```

Verify that `https://analytics.shudflow.com` is HTTPS, while `145.63.134.87:3001` and PostgreSQL are not externally reachable.

## 5. Private account and website

Sign in once with the initial Umami credentials, immediately change the username/password to the owner account `vladislav`, and ensure no additional users, teams, shared links, or public dashboards exist. Do not store the new password in this repository.

Create one website:

- Name: `shudflow.com`
- Domain: `shudflow.com`
- Timezone: `Europe/Kyiv`

Copy its Website ID into the `umami-website-id` meta tag in the public `index.html`, then deploy the site. Until this UUID is present, `analytics.js` deliberately does not load the tracker.

## 6. Daily backup and restore test

On the Windows production host, install `windows/backup-umami.ps1` as the daily `Umami Database Backup` scheduled task. It creates PostgreSQL custom-format backups in `C:\Backups\umami` and keeps the latest 14 files. The backup directory must grant access only to the local Administrator and `SYSTEM` accounts.

Run `windows/restore-test.ps1` against the newest backup after installation and after material database upgrades. It prompts for the local PostgreSQL administrator password, restores into an isolated temporary database, verifies that public tables exist, and deletes the temporary database. No administrator password is persisted.

For an optional Linux/Docker deployment, install a root cron entry:

Install a root cron entry:

```cron
17 3 * * * /opt/umami/backup.sh >>/var/log/umami-backup.log 2>&1
```

Create the first backup and test it in an isolated temporary database:

```sh
BACKUP=$(/opt/umami/backup.sh)
/opt/umami/restore-test.sh "$BACKUP"
```

Backups are mode `600` and files older than 14 daily retention windows are deleted.

## 7. Privacy and validation

- `PRIVATE_MODE=1` and `DISABLE_TELEMETRY=1` are set.
- The tracker uses domain restriction, performance collection, hash exclusion, DNT, and a pre-send opt-out guard.
- `https://shudflow.com/?analytics=off` opts this browser out before the tracker loads.
- `https://shudflow.com/?analytics=on` enables analytics again.
- Chat text, chat session IDs, contact details, and Telegram usernames are never sent as event data.
- Telegram/Calendly clicks are outbound intent only.

After launch, configure the three private funnels in the Umami dashboard:

1. pageview → `section_view:product` → `section_view:contact` → `contact_action`
2. `section_view:calculator` → `calculator_interaction` → `calculator_cta_click`
3. `section_view:contact` → `chat_open` → `chat_message_sent` → `chat_reply_received`

Observe the event stream for 48 hours and remove any duplicate instrumentation before using the figures operationally.
