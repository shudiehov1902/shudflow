#!/usr/bin/env sh
set -eu

UMAMI_DIR=${UMAMI_DIR:-/opt/umami}
BACKUP_DIR=${BACKUP_DIR:-/opt/backups/umami}
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
DESTINATION="$BACKUP_DIR/umami-$STAMP.sql.gz"

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
cd "$UMAMI_DIR"

docker compose exec -T db pg_dump --clean --if-exists --no-owner --no-privileges -U umami -d umami | gzip -9 > "$DESTINATION"
chmod 600 "$DESTINATION"
find "$BACKUP_DIR" -type f -name 'umami-*.sql.gz' -mtime +13 -delete

printf '%s\n' "$DESTINATION"
