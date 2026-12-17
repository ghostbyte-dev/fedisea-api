#!/bin/bash
set -euo pipefail

# Configuration
PROJECT_DIR="/srv/fedisea-api"
BACKUP_DIR="/root/backups/fedisea-backup"
DB_CONTAINER="fedisea_db"
ICONS_VOLUME="fedisea-api_fedisea_icons"
RETENTION_DAYS=7
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")

DB_BACKUP_FILE="$BACKUP_DIR/backup_${TIMESTAMP}.sql.gz"
ICONS_BACKUP_FILE="$BACKUP_DIR/icons_backup_${TIMESTAMP}.tar.gz"
DOCKER="/usr/bin/docker"

# Load environment variables
set -a
# shellcheck source=/dev/null
source "$PROJECT_DIR/.env"
set +a

mkdir -p "$BACKUP_DIR"

echo "[$TIMESTAMP] Starting backup..."

# 1. Dump Postgres database directly to host (avoids container storage & docker cp)
"$DOCKER" exec -e PGPASSWORD="$DB_PASSWORD" "$DB_CONTAINER" \
  pg_dump -U "$DB_USER" "$DB_NAME" |
  gzip >"$DB_BACKUP_FILE"

# 2. Backup the icons volume
"$DOCKER" run --rm \
  -v "${ICONS_VOLUME}:/icons:ro" \
  -v "$BACKUP_DIR:/backup" \
  alpine tar -czf "/backup/$(basename "$ICONS_BACKUP_FILE")" -C /icons .

echo "Backup completed:"
echo "  - Postgres: $DB_BACKUP_FILE ($(du -h "$DB_BACKUP_FILE" | cut -f1))"
echo "  - Icons:    $ICONS_BACKUP_FILE ($(du -h "$ICONS_BACKUP_FILE" | cut -f1))"

# 3. Delete old backups (scoped to backup files only)
echo "Deleting backups older than $RETENTION_DAYS days..."
find "$BACKUP_DIR" -maxdepth 1 -type f \( -name "backup_*.sql.gz" -o -name "icons_backup_*.tar.gz" \) -mtime +"$RETENTION_DAYS" -delete

echo "Finished."

