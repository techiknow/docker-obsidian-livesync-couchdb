#!/bin/bash
set -euo pipefail

COUCHDB_PORT_INTERNAL="${COUCHDB_PORT_INTERNAL:-5984}"
export COUCHDB_INIT_URL="${COUCHDB_INIT_URL:-http://127.0.0.1:${COUCHDB_PORT_INTERNAL}}"

_log() { echo "[${INSTANCE_NAME:-livesync}] $*"; }

/docker-entrypoint.sh "$@" &
couchdb_pid=$!

_log "Waiting for CouchDB to be ready..."
max_attempts="${COUCHDB_INIT_MAX_ATTEMPTS:-30}"
attempt=0
until curl -fsS "${COUCHDB_INIT_URL}/_up" > /dev/null 2>&1; do
  attempt=$((attempt + 1))
  if [[ $attempt -ge $max_attempts ]]; then
    _log "ERROR: CouchDB failed to start after ${max_attempts} attempts"
    kill "${couchdb_pid}" 2>/dev/null || true
    exit 1
  fi
  _log "CouchDB is not ready yet, waiting... (attempt ${attempt}/${max_attempts})"
  sleep 2
done

_log "CouchDB is up, checking _users database..."

_users_ok() {
  curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" "${COUCHDB_INIT_URL}/_users" > /dev/null 2>&1
}

if ! _users_ok; then
  _log "_users missing — running initialization (${COUCHDB_INIT_URL}, node=${COUCHDB_NODE:-_local})..."
  if [[ -z "${COUCHDB_USER:-}" || -z "${COUCHDB_PASSWORD:-}" ]]; then
    _log "ERROR: COUCHDB_USER and COUCHDB_PASSWORD are required for initialization"
    kill "${couchdb_pid}" 2>/dev/null || true
    exit 1
  fi
  /scripts/couchdb-init.sh

  if ! _users_ok; then
    _log "ERROR: initialization finished but _users is still missing"
    _log "If this is a broken first install, stop the stack and remove ${COUCHDB_DATA:-the data volume}, then start again"
    kill "${couchdb_pid}" 2>/dev/null || true
    exit 1
  fi
  _log "Initialization successful — _users is present"
else
  _log "_users already exists, skipping initialization"
fi

wait "${couchdb_pid}"
