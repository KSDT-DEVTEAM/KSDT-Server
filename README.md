# KSDT shared server

This repository contains the shared KSDT server configuration. The `health` service is a replaceable example.

## Local development

Install Docker with Compose, then run:

```sh
docker compose up --build -d
curl --fail http://127.0.0.1:8080/health
docker compose ps
```

The health endpoint returns `{"status":"ok"}`. Caddy is the local entry point. Postgres is available to other containers as `db:5432`, with database, user and password `ksdt_dev`, `ksdt_dev`, and `ksdt_local_only`. These credentials are **only for local development**. The database is not published to the host or internet. To inspect it:

```sh
docker compose exec db psql -U ksdt_dev -d ksdt_dev
```

The example service reloads when `services/health/server.js` changes. `docker compose down` stops the stack and preserves database data; `docker compose down -v` also deletes the local database volume.

## Droplet

The Droplet currently runs Caddy directly on the host. `compose.production.yaml` starts only the example health service and Postgres, keeping the app on loopback port 8080 and Postgres on the internal Docker network. Keep the Droplet checkout in `/opt/ksdt-server`, owned by root and not writable by other users, because the backup timer runs its script as root. From that directory, run as root with a unique password in an untracked `.env`:

```sh
install -m 600 .env.example .env
# Replace the placeholder password before starting the stack.
docker compose -f compose.production.yaml up --build -d
docker compose -f compose.production.yaml ps
curl --fail http://127.0.0.1:8080/health
```

The host Caddyfile in `deploy/Caddyfile.api` serves `https://api.ksdtradio.org`. The health service responds at `https://api.ksdtradio.org/health`. Do not publish the database port. Set up an off-Droplet database backup and test a restore before storing production data.

Run `scripts/backup.sh` as a Docker-authorized maintainer to create a PostgreSQL custom-format dump in `/srv/ksdt-backups` (or set `BACKUP_DIR`). The `deploy/ksdt-backup.service` and `.timer` units run that script nightly and retain seven days of dumps. That local dump is only the first step: arrange an automated copy outside the Droplet and perform a restore drill before production data is collected.
