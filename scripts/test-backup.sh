#!/bin/sh
# Tests backup.sh end to end with a throwaway database, a fake S3 server and a fake monitor.
set -eu

cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME="ksdt-backup-test-$$"
export KSDT_DB_PASSWORD=test-only
BACKUP_DIR=$(mktemp -d)
export BACKUP_DIR
export R2_ENDPOINT=http://s3:8080 R2_BUCKET=test-bucket
export R2_ACCESS_KEY_ID=testkey R2_SECRET_ACCESS_KEY=testsecret
export BACKUP_PING_URL=http://monitor:9000/ping
s3="$COMPOSE_PROJECT_NAME-s3"
monitor="$COMPOSE_PROJECT_NAME-monitor"
network="${COMPOSE_PROJECT_NAME}_default"
image=rclone/rclone:1.74

compose() { docker compose -f compose.production.yaml "$@"; }
psql() { compose exec -T db psql -U ksdt -v ON_ERROR_STOP=1 -qAt "$@"; }
r2() { compose run --rm -T --entrypoint rclone offsite "$@" < /dev/null; }
pings() { docker exec "$monitor" sh -c 'wc -l < /tmp/pings' | tr -d ' '; }
dumps() { find "$BACKUP_DIR" -name 'ksdt-*.dump' | wc -l | tr -d ' '; }
fail() { echo "FAIL: $*" >&2; exit 1; }
expect() { [ "$2" = "$3" ] || fail "$1: expected '$3', got '$2'"; echo "ok: $1"; }
cleanup() {
  docker rm -f "$s3" "$monitor" > /dev/null 2>&1 || true
  compose down -v > /dev/null 2>&1 || true
  rm -rf "$BACKUP_DIR"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

compose up -d --wait db
# Starts with old and unrelated files, to check that pruning removes only expired dumps.
docker run -d --name "$s3" --network "$network" --network-alias s3 --entrypoint sh "$image" -c \
  'mkdir -p /data/test-bucket && cd /data/test-bucket &&
   touch -d "2020-01-01 00:00:00" ksdt-old.dump keep-me.txt && touch ksdt-recent.dump &&
   exec rclone serve s3 /data --addr :8080 --auth-key testkey,testsecret' > /dev/null
# shellcheck disable=SC2016 # Expanded inside the container.
docker run -d --name "$monitor" --network "$network" --network-alias monitor --entrypoint sh "$image" -c \
  'touch /tmp/pings; exec nc -lk -p 9000 -e sh -c "read -r line; echo hit >> /tmp/pings; printf \"HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nOK\""' > /dev/null

for try in 1 2 3 4 5 6 7 8 9 10; do
  r2 lsf r2:test-bucket > /dev/null 2>&1 && break
  [ "$try" != 10 ] || fail "fake S3 server did not start"
  sleep 1
done
expect "fake S3 server starts with the expired dump" "$(r2 lsf r2:test-bucket | grep -c '^ksdt-old.dump$')" 1

psql -d ksdt -c "create table shows (id serial primary key, name text, at timestamptz);
  insert into shows (name, at) select 'Show ñ ' || n, timestamptz '2026-01-01' + n * interval '1 hour' from generate_series(1, 500) n;"

scripts/backup.sh
dump=$(basename "$(find "$BACKUP_DIR" -name 'ksdt-*.dump')")
expect "monitor was pinged once" "$(pings)" 1
expect "only the expired dump was pruned" "$(r2 lsf r2:test-bucket | sort | tr '\n' ' ')" \
  "$(printf '%s\n' keep-me.txt ksdt-recent.dump "$dump" | sort | tr '\n' ' ')"

r2 cat "r2:test-bucket/$dump" > "$BACKUP_DIR/downloaded"
psql -d ksdt -c 'create database restore_check'
compose exec -T db pg_restore -U ksdt -d restore_check --exit-on-error < "$BACKUP_DIR/downloaded"
rows='select * from shows order by id'
expect "restored row count" "$(psql -d restore_check -c 'select count(*) from shows')" 500
expect "restored rows match" "$(psql -d restore_check -c "$rows")" "$(psql -d ksdt -c "$rows")"

sleep 1 # Dump names have one-second resolution.
if R2_SECRET_ACCESS_KEY=wrong scripts/backup.sh; then fail "a rejected upload must fail the backup"; fi
expect "rejected upload keeps the local dump" "$(dumps)" 2
expect "rejected upload does not ping" "$(pings)" 1

sleep 1
if R2_BUCKET='' scripts/backup.sh; then fail "partial R2 settings must fail the backup"; fi
expect "partial settings do not ping" "$(pings)" 1

sleep 1
R2_ENDPOINT='' R2_BUCKET='' R2_ACCESS_KEY_ID='' R2_SECRET_ACCESS_KEY='' scripts/backup.sh
expect "without R2 the local dump is still written" "$(dumps)" 4
expect "without R2 there is no ping" "$(pings)" 1

sleep 1
BACKUP_PING_URL=http://monitor:1/ scripts/backup.sh
expect "an unreachable monitor does not fail the backup" "$(dumps)" 5

compose stop db > /dev/null 2>&1
if scripts/backup.sh; then fail "a failed dump must fail the backup"; fi
expect "failed dump leaves no file" "$(find "$BACKUP_DIR" -name 'ksdt-*' | wc -l | tr -d ' ')" 5
expect "failed dump does not ping" "$(pings)" 1
echo "All backup tests passed"
