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

The host Caddyfile in `deploy/Caddyfile.api` serves `https://api.ksdtradio.org`. The health service responds at `https://api.ksdtradio.org/health`. Do not publish the database port. Set up off-server backups, described below, before storing production data.

## Backups

The `deploy/ksdt-backup.service` and `.timer` units run `scripts/backup.sh` as root every night, shortly after 03:00 UTC. It:

1. writes a PostgreSQL dump to `/srv/ksdt-backups` (or `BACKUP_DIR`) and keeps about seven days of them;
2. uploads the dump to a private Cloudflare R2 bucket and deletes uploaded dumps older than 30 days;
3. pings a monitor, only if the upload succeeded. The monitor emails when a ping does not arrive.

Without R2 settings it only does step 1 and logs a warning.

### Set up R2 and the monitor

1. In Cloudflare R2, create a private bucket. Create an API token with **Object Read & Write** limited to that bucket.
2. In Healthchecks.io, create a check with the cron schedule `0 3 * * *`, timezone UTC, and a one-hour grace time.
3. On the Droplet, put the values in `/opt/ksdt-server/.env`, using the names in `.env.example`. Do not commit them or send them in chat.
4. Run a backup now, and confirm that the log shows both the upload and the ping:

```sh
systemctl start ksdt-backup.service
journalctl -u ksdt-backup.service -n 20 --no-pager
```

### Restore

These steps also work on a new server. If the old one is lost, create a new R2 token, check out this repository, and fill in `.env` first. Replace `BUCKET` and `FILE`.

```sh
alias dc='docker compose -f compose.production.yaml'
dc up -d --wait db
dc run --rm -T --entrypoint rclone offsite lsl r2:BUCKET
dc run --rm -T --entrypoint rclone offsite cat r2:BUCKET/FILE > restore.dump

# Restore into a separate database first and check it.
dc exec -T db createdb -U ksdt restore_check
dc exec -T db pg_restore -U ksdt -d restore_check --exit-on-error < restore.dump
dc exec db psql -U ksdt -d restore_check
```

On a new server, once the check looks right, run the same `pg_restore` with `-d ksdt`. Then drop `restore_check` and delete `restore.dump`.

`scripts/test-backup.sh` tests all of this against a throwaway database and a fake S3 server. CI runs it on every pull request.
