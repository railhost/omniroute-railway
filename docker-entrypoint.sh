#!/bin/sh
# Starts OmniRoute on $PORT with its data on the Railway volume, as the
# unprivileged `node` user. OmniRoute saves INITIAL_PASSWORD as the dashboard
# password on the first boot, so nobody can claim a fresh instance.
set -eu

DATA_DIR="${DATA_DIR:-/data}"
APP_USER=node

log() { echo "[railway-entrypoint] $*"; }

# Railway mounts volumes as root. Fix ownership once, then drop privileges.
if [ "$(id -u)" = 0 ]; then
  mkdir -p "$DATA_DIR"
  rm -rf "$DATA_DIR/lost+found"
  if [ "$(stat -c %U "$DATA_DIR")" != "$APP_USER" ]; then
    log "Giving $APP_USER ownership of $DATA_DIR"
    chown -R "$APP_USER:$APP_USER" "$DATA_DIR"
  fi
  exec setpriv --reuid="$APP_USER" --regid="$APP_USER" --init-groups "$0" "$@"
fi

# Links and OAuth callbacks in the dashboard use the public URL.
if [ -z "${NEXT_PUBLIC_BASE_URL:-}" ] && [ -n "${RAILWAY_PUBLIC_DOMAIN:-}" ]; then
  export NEXT_PUBLIC_BASE_URL="https://$RAILWAY_PUBLIC_DOMAIN"
fi

# Without a password a fresh OmniRoute waits for someone to finish its setup
# wizard. Refuse to start a fresh instance that way.
if [ -z "${INITIAL_PASSWORD:-}" ] && [ ! -f "$DATA_DIR/storage.sqlite" ]; then
  log "ERROR: INITIAL_PASSWORD is empty. Set it so the first boot locks the dashboard."
  exit 1
fi

log "Starting OmniRoute $(node -p 'require("/app/package.json").version' 2>/dev/null || echo '?') on port ${PORT:-8080}"
# The upstream entrypoint applies OMNIROUTE_MEMORY_MB and checks the data folder.
exec /app/check-permissions.sh "$@"
