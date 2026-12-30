#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
backup_dir=${BACKUP_DIR:-/srv/ksdt-backups}
export BACKUP_DIR="$backup_dir"
mkdir -p "$backup_dir"
chmod 700 "$backup_dir"
backup_file="$backup_dir/ksdt-$(date -u +%Y%m%dT%H%M%SZ).dump"
temporary_file="$backup_file.tmp"
trap 'rm -f "$temporary_file"' EXIT HUP INT TERM

docker compose -f compose.production.yaml exec -T db \
  pg_dump -U ksdt -d ksdt -Fc > "$temporary_file"
chmod 600 "$temporary_file"
mv "$temporary_file" "$backup_file"
trap - EXIT HUP INT TERM
find "$backup_dir" -maxdepth 1 -type f -name 'ksdt-*.dump' -mtime +6 -delete
printf 'Backup written to %s\n' "$backup_file"

# If this fails, the local dump stays, the script fails, and the monitor hears nothing.
docker compose -f compose.production.yaml run --rm -T offsite "$(basename "$backup_file")" < /dev/null
