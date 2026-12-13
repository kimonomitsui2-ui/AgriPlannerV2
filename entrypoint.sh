#!/bin/sh
# Start script for Agri Planner's PocketBase on Dockhold.
#
# Dockhold hands this app a port (PORT) and, when App storage is turned on, a
# folder that survives restarts (DATA_DIR). The admin email and password come
# from Dockhold's Secrets as PB_ADMIN_EMAIL and PB_ADMIN_PASSWORD. This script
# checks those, creates or updates the admin account, and then hands over to
# PocketBase. It reads only PORT, DATA_DIR, PB_ADMIN_EMAIL, PB_ADMIN_PASSWORD
# and PB_ORIGINS, and it never prints a secret value.
#
# Every check below fails with one line and exit code 1. Dockhold shows that
# line on the app page, so the line is the whole error message.
set -eu

# 1. App storage.
#
# PocketBase keeps the database and uploads in one folder. Without App storage
# that folder would be gone after the next restart, so refuse to start empty.
storage_missing() {
  echo "This app keeps its data on App storage. Turn on App storage in the Size tab; the app restarts on its own." >&2
  exit 1
}
[ -n "${DATA_DIR:-}" ] || storage_missing
case "$DATA_DIR" in /*) ;; *) storage_missing ;; esac
[ -d "$DATA_DIR" ] || storage_missing
[ -w "$DATA_DIR" ] || storage_missing
# Permission bits can say "writable" on a folder mounted read-only. Creating
# and removing a file is the only check that cannot be fooled.
probe="$DATA_DIR/.dockhold-write-check.$$"
( : > "$probe" ) 2>/dev/null || storage_missing
rm -f "$probe"

PB_DATA="$DATA_DIR/pb_data"

# 2. Secrets.
#
# Both values must be present and non-empty. This runs before anything listens:
# PocketBase without a superuser prints a setup link that anyone reaching the
# URL first could use, and this script never lets it get that far.
missing=""
verb="is"
[ -n "${PB_ADMIN_EMAIL:-}" ] || missing="PB_ADMIN_EMAIL"
[ -n "${PB_ADMIN_PASSWORD:-}" ] || missing="${missing:+$missing and }PB_ADMIN_PASSWORD"
[ -z "${PB_ADMIN_EMAIL:-}" ] && [ -z "${PB_ADMIN_PASSWORD:-}" ] && verb="are"
if [ -n "$missing" ]; then
  echo "$missing $verb missing or empty. Add PB_ADMIN_EMAIL and PB_ADMIN_PASSWORD as secrets on this app's Variables tab and restart." >&2
  exit 1
fi

# 3. The admin account, before the listener.
#
# "upsert" creates the superuser when the email is new and sets its password
# when it already exists. It runs on every start, so the values stored in
# Dockhold always win. A superuser with a different email is never deleted.
# Flags come first and "--" ends them, so a password starting with "-" is taken
# as a value, never as an option.
/app/pocketbase superuser upsert \
  --dir "$PB_DATA" \
  --hooksDir /app/pb_hooks \
  --migrationsDir /app/pb_migrations \
  --automigrate=false \
  -- "$PB_ADMIN_EMAIL" "$PB_ADMIN_PASSWORD" \
  >/dev/null

# 4. Established-install marker (support/diagnostics only; never wipes data).
version=$(/app/pocketbase --version)
version=${version##* }
mkdir -p "$DATA_DIR/.dockhold"
chmod 0700 "$DATA_DIR/.dockhold"
printf 'agri-planner %s\n' "$version" > "$DATA_DIR/.dockhold/template"

# 5. Hand over to PocketBase.
#
# exec makes PocketBase the main process, so the platform's stop signal reaches
# it directly and it closes the database cleanly. --automigrate=false: schema
# changes made in the admin panel stay in the database on App storage instead
# of being written into the read-only image. Migrations come from
# pb_migrations/ and run on every start; PocketBase remembers applied ones.
# --hooksWatch=false: the hooks folder is a read-only image layer, so there is
# nothing to watch.
#
# PB_ORIGINS is optional. It is assembled as separate argv entries on purpose:
# writing ${PB_ORIGINS:+--origins "$PB_ORIGINS"} inside one expansion would
# pass `--origins a,b` as a single argument.
if [ -n "${PB_ORIGINS:-}" ]; then
  set -- --origins "$PB_ORIGINS"
else
  set --
fi
exec /app/pocketbase serve \
  --http "0.0.0.0:${PORT:-8090}" \
  --dir "$PB_DATA" \
  --hooksDir /app/pb_hooks \
  --hooksWatch=false \
  --migrationsDir /app/pb_migrations \
  --publicDir /app/pb_public \
  --automigrate=false \
  "$@"
