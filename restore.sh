#!/bin/bash
set -euo pipefail

# Configuration
PROJECT_DIR="/srv/fedisea-api"
DB_CONTAINER="fedisea_db"
ICONS_VOLUME="fedisea-api_fedisea_icons"
DOCKER="/usr/bin/docker"

# Validate arguments
if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <db_backup.sql.gz> <icons_backup.tar.gz>" >&2
  exit 1
fi

DB_BACKUP_FILE="$1"
ICONS_BACKUP_FILE="$2"

if [[ ! -f "$DB_BACKUP_FILE" ]]; then
  echo "Error: Database backup file not found: $DB_BACKUP_FILE" >&2
  exit 1
fi

if [[ ! -f "$ICONS_BACKUP_FILE" ]]; then
  echo "Error: Icons backup file not found: $ICONS_BACKUP_FILE" >&2
  exit 1
fi

# Resolve absolute paths so mounting works regardless of where you run the script from
DB_BACKUP_FILE="$(realpath "$DB_BACKUP_FILE")"
ICONS_BACKUP_FILE="$(realpath "$ICONS_BACKUP_FILE")"
ICONS_DIR="$(dirname "$ICONS_BACKUP_FILE")"
ICONS_NAME="$(basename "$ICONS_BACKUP_FILE")"

# Load environment variables
set -a
# shellcheck source=/dev/null
source "$PROJECT_DIR/.env"
set +a

# Safety confirmation
echo "WARNING: This will overwrite the '$DB_NAME' database and the '$ICONS_VOLUME' volume."
echo "  - DB Backup:    $DB_BACKUP_FILE"
echo "  - Icons Backup: $ICONS_BACKUP_FILE"
read -r -p "Are you sure you want to continue? [y/N] " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
  echo "Restore cancelled."
  exit 0
fi

echo "Starting restore..."

# 1. Stream Postgres backup directly into psql (stops on first SQL error)
echo "Restoring Postgres database '$DB_NAME'..."
gunzip -c "$DB_BACKUP_FILE" |
  "$DOCKER" exec -i -e PGPASSWORD="$DB_PASSWORD" "$DB_CONTAINER" \
    psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$DB_NAME"

# 2. Restore the icons volume (clears regular files AND dotfiles safely)
echo "Restoring icons volume '$ICONS_VOLUME'..."
"$DOCKER" run --rm \
  -v "${ICONS_VOLUME}:/icons" \
  -v "${ICONS_DIR}:/backup:ro" \
  alpine sh -c 'find /icons -mindepth 1 -delete && tar -xzf "/backup/$1" -C /icons' -- "$ICONS_NAME"

echo "Restore completed successfully."

