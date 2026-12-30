#!/bin/sh
# Runs inside the "offsite" container: upload one dump, prune old copies, report success.
set -eu

file=$1

if [ -z "$R2_BUCKET$RCLONE_CONFIG_R2_ENDPOINT$RCLONE_CONFIG_R2_ACCESS_KEY_ID$RCLONE_CONFIG_R2_SECRET_ACCESS_KEY" ]; then
  echo "WARNING: R2 is not configured, so this backup exists only on this server" >&2
  exit 0
fi
: "${R2_BUCKET:?is not set}"
: "${RCLONE_CONFIG_R2_ENDPOINT:?is not set}"
: "${RCLONE_CONFIG_R2_ACCESS_KEY_ID:?is not set}"
: "${RCLONE_CONFIG_R2_SECRET_ACCESS_KEY:?is not set}"

rclone copyto "/backups/$file" "r2:$R2_BUCKET/$file"
echo "Uploaded $file"
rclone delete "r2:$R2_BUCKET" --max-depth 1 --include 'ksdt-*.dump' --min-age 30d

if [ -z "$BACKUP_PING_URL" ]; then
  echo "WARNING: BACKUP_PING_URL is not set, so nobody is alerted when backups stop" >&2
  exit 0
fi
# The URL is a secret, so keep it out of the logs.
for attempt in 1 2 3; do
  if wget -q -T 10 -O /dev/null "$BACKUP_PING_URL" 2>/dev/null; then
    echo "Reported success to the backup monitor"
    exit 0
  fi
  sleep "$attempt"
done
echo "WARNING: the backup was uploaded, but the backup monitor could not be reached" >&2
