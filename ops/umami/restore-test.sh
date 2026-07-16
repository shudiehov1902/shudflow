#!/usr/bin/env sh
set -eu

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 /path/to/umami-backup.sql.gz" >&2
  exit 2
fi

UMAMI_DIR=${UMAMI_DIR:-/opt/umami}
BACKUP=$1
TEST_DB=umami_restore_test

test -r "$BACKUP"
gzip -t "$BACKUP"
cd "$UMAMI_DIR"

cleanup() {
  docker compose exec -T db dropdb --if-exists -U umami "$TEST_DB" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

cleanup
docker compose exec -T db createdb -U umami "$TEST_DB"
gzip -dc "$BACKUP" | docker compose exec -T db psql -v ON_ERROR_STOP=1 -U umami -d "$TEST_DB" >/dev/null
TABLE_COUNT=$(docker compose exec -T db psql -At -U umami -d "$TEST_DB" -c "select count(*) from pg_tables where schemaname = 'public';")

if [ "$TABLE_COUNT" -lt 1 ]; then
  echo "Restore test failed: no public tables were restored." >&2
  exit 1
fi

echo "Restore test passed: $TABLE_COUNT public tables restored."
