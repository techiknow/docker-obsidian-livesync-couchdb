#!/bin/bash
set -euo pipefail

: "${COUCHDB_INIT_URL:?COUCHDB_INIT_URL is required}"
: "${COUCHDB_USER:?COUCHDB_USER is required}"
: "${COUCHDB_PASSWORD:?COUCHDB_PASSWORD is required}"

COUCHDB_NODE="${COUCHDB_NODE:-_local}"
json='Content-Type: application/json'

_curl() {
  curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" "$@"
}

_echo() { echo "[${INSTANCE_NAME:-livesync}] $*"; }

_echo "-- Configuring CouchDB by REST APIs -->"

attempt=0
until _curl "${COUCHDB_INIT_URL}/_cluster_setup" > /dev/null 2>&1; do
  attempt=$((attempt + 1))
  if [[ $attempt -ge 60 ]]; then
    _echo "ERROR: CouchDB admin auth not ready after 60 attempts"
    exit 1
  fi
  _echo "Waiting for admin auth... (attempt ${attempt}/60)"
  sleep 2
done

setup_payload=$(printf '{"action":"enable_single_node","username":"%s","password":"%s","bind_address":"0.0.0.0","port":5984,"singlenode":true}' \
  "${COUCHDB_USER}" "${COUCHDB_PASSWORD}")

attempt=0
while true; do
  attempt=$((attempt + 1))
  response=$(curl -sS -w "\n%{http_code}" -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" -X POST "${COUCHDB_INIT_URL}/_cluster_setup" \
    -H "${json}" -d "${setup_payload}" 2>&1) || true
  http_code=$(echo "${response}" | tail -n1)
  body=$(echo "${response}" | sed '$d')

  if [[ "${http_code}" == "200" || "${http_code}" == "201" ]]; then
    _echo "Cluster setup OK (HTTP ${http_code})"
    break
  fi
  if echo "${body}" | grep -qiE 'already|enabled|finished'; then
    _echo "Cluster already set up (HTTP ${http_code}): ${body}"
    break
  fi
  if [[ $attempt -ge 30 ]]; then
    _echo "ERROR: _cluster_setup failed after 30 attempts (HTTP ${http_code}): ${body}"
    exit 1
  fi
  _echo "Cluster setup retry ${attempt}/30 (HTTP ${http_code}): ${body}"
  sleep 5
done

attempt=0
until _curl "${COUCHDB_INIT_URL}/_users" > /dev/null 2>&1; do
  attempt=$((attempt + 1))
  if [[ $attempt -ge 30 ]]; then
    _echo "ERROR: _users database still missing after cluster setup"
    exit 1
  fi
  _echo "Waiting for _users database... (attempt ${attempt}/30)"
  sleep 2
done
_echo "_users database is present"

_put_config() {
  local key="$1"
  local value="$2"
  local attempt=0
  until _curl -X PUT "${COUCHDB_INIT_URL}/_node/${COUCHDB_NODE}/_config/${key}" -H "${json}" -d "${value}" > /dev/null; do
    attempt=$((attempt + 1))
    if [[ $attempt -ge 30 ]]; then
      _echo "ERROR: failed to set config ${key} on node ${COUCHDB_NODE}"
      exit 1
    fi
    sleep 5
  done
}

_put_config "chttpd/require_valid_user" '"true"'
_put_config "chttpd_auth/require_valid_user" '"true"'
_put_config "httpd/WWW-Authenticate" '"Basic realm=\"couchdb\""'
_put_config "httpd/enable_cors" '"true"'
_put_config "chttpd/enable_cors" '"true"'
_put_config "chttpd/max_http_request_size" '"4294967296"'
_put_config "couchdb/max_document_size" '"50000000"'
_put_config "cors/credentials" '"true"'
_put_config "cors/origins" '"app://obsidian.md,capacitor://localhost,http://localhost"'

_echo "<-- Configuring CouchDB by REST APIs Done!"
