# Deploy & Multi-Vault Hosting Guide

Guide for deploying this single shared CouchDB 3.5.1 container and hosting **multiple Obsidian vaults** as isolated CouchDB databases behind one URL.

---

## 1. Architecture & Prerequisites

- **One CouchDB container** (`docker-obsidian-livesync-couchdb`) serves all vaults.
- **One public HTTPS endpoint** (`SERVER_URL`, e.g. `https://sync.example.com`) routed through Nginx Proxy Manager (NPM) over the external `proxy_net` Docker network.
- **One CouchDB database per vault** (`vault_main`, `vault_work`, `vault_personal`, etc.), each with its own end-to-end encryption `PASSPHRASE` and (optionally) its own CouchDB user.

Prerequisites:
- Docker + Docker Compose (or Dockge)
- Nginx Proxy Manager (or another TLS reverse proxy) attached to `proxy_net`
- A DNS record pointing `sync.example.com` to your reverse proxy

---

## 2. Initial Deploy

### 2.1 Create the shared Docker network
```bash
docker network create proxy_net
```
*(Optional: if other local stacks will talk to CouchDB internally without going through NPM, also run `docker network create services_net` and uncomment `services_net` in `compose.yaml`.)*

### 2.2 Configure `.env`
```bash
cp .env.example .env
chmod 600 .env
```

Set at minimum:
- `SERVER_URL` — Public HTTPS URL (e.g. `https://sync.example.com`)
- `COUCHDB_USER` / `COUCHDB_PASSWORD` — CouchDB server admin credentials
- `COUCHDB_DATA` — Host path for persistent CouchDB data (default `./data`)
- `COUCHDB_DATABASE` / `PASSPHRASE` — Optional default vault name and E2E encryption passphrase

> **Note:** Docker Compose interpolates `$` in `.env`. Escape any literal `$` in passwords as `$$`.

### 2.3 Build and start
```bash
GIT_HASH=$(git rev-parse --short HEAD) docker compose up -d --build
```
*(In Dockge, add the stack at `/opt/stacks/docker-docker-obsidian-livesync-couchdb` with stack name matching `COMPOSE_PROJECT_NAME=docker-obsidian-livesync-couchdb`; Dockge injects `GIT_HASH` automatically.)*

On first boot, `docker-entrypoint-init.sh` waits for CouchDB, enables single-node mode, creates `_users`, and applies all LiveSync CouchDB settings from `couchdb-init.sh`.

### 2.4 Configure Nginx Proxy Manager
Create a Proxy Host on `proxy_net`:
- **Domain Names:** `sync.example.com` (must match `SERVER_URL`)
- **Scheme:** `http`
- **Forward Hostname / IP:** `docker-obsidian-livesync-couchdb`
- **Forward Port:** `5984`
- **Websockets Support:** Enabled
- **SSL:** Valid TLS certificate + **Force SSL**, **HTTP/2 Support**, **HSTS**
- **Advanced → Custom Nginx Configuration:**
  ```nginx
  client_max_body_size 100m;
  proxy_buffering off;
  proxy_read_timeout 3600s;
  ```

### 2.5 Verify health
```bash
curl -fsS https://sync.example.com/_up
# Expected: {"status":"ok"}
```

---

## 3. Hosting Multiple Vaults (Post-Deploy)

Adding a vault requires **no new containers, ports, proxy rules, or restarts**.

### Database Naming Rules
CouchDB database names must:
- Start with a **lowercase letter** (`a-z`)
- Contain only lowercase letters (`a-z`), digits (`0-9`), and `_ $ ( ) + - /`
- Examples: `vault_main`, `vault_work`, `vault_personal`

---

### Path A: Shared Admin Credentials (Fastest — Single Owner)

Use this when only you own all vaults and devices.

1. **Create the vault database** *(optional — LiveSync can auto-create it with admin credentials, but pre-creating verifies connectivity immediately)*:
   ```bash
   docker exec docker-obsidian-livesync-couchdb sh -c '
     curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" \
       -X PUT "http://127.0.0.1:5984/vault_work"
   '
   ```

2. **Generate a Setup URI for the new vault** (overrides `COUCHDB_DATABASE` and `PASSPHRASE` for this invocation only):
   ```bash
   docker exec \
     -e COUCHDB_DATABASE=vault_work \
     -e PASSPHRASE='separate_strong_e2e_passphrase' \
     docker-obsidian-livesync-couchdb \
     deno run --allow-env --allow-net /scripts/generate_setupuri.ts
   ```

3. Record both:
   - The `obsidian://setuplivesync?settings=...` URI
   - The printed `uri_passphrase` (used once per device to decrypt the Setup URI)
   - Your vault `PASSPHRASE` (in your password manager — needed if you ever reconfigure manually)

---

### Path B: Per-Vault Isolated User (Least Privilege / Shared Vaults)

Use this when you want credentials on one device/vault to be unable to read or modify any other vault on the same CouchDB instance.

1. **Create the vault database:**
   ```bash
   docker exec docker-obsidian-livesync-couchdb sh -c '
     curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" \
       -X PUT "http://127.0.0.1:5984/vault_work"
   '
   ```

2. **Create a dedicated non-admin CouchDB user in `_users`:**
   ```bash
   docker exec docker-obsidian-livesync-couchdb sh -c '
     curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" \
       -X PUT "http://127.0.0.1:5984/_users/org.couchdb.user:vault_work_user" \
       -H "Content-Type: application/json" \
       -d "{\"name\":\"vault_work_user\",\"password\":\"STRONG_USER_PASSWORD\",\"roles\":[],\"type\":\"user\"}"
   '
   ```

3. **Restrict the vault database to that user via `_security`:**
   ```bash
   docker exec docker-obsidian-livesync-couchdb sh -c '
     curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" \
       -X PUT "http://127.0.0.1:5984/vault_work/_security" \
       -H "Content-Type: application/json" \
       -d "{\"admins\":{\"names\":[],\"roles\":[]},\"members\":{\"names\":[\"vault_work_user\"],\"roles\":[]}}"
   '
   ```
   *(Server admins retain full access; `vault_work_user` can only access `vault_work` and cannot list or read other vault databases.)*

4. **Generate a Setup URI scoped to that user and database:**
   ```bash
   docker exec \
     -e COUCHDB_USER=vault_work_user \
     -e COUCHDB_PASSWORD='STRONG_USER_PASSWORD' \
     -e COUCHDB_DATABASE=vault_work \
     -e PASSPHRASE='separate_strong_e2e_passphrase' \
     docker-obsidian-livesync-couchdb \
     deno run --allow-env --allow-net /scripts/generate_setupuri.ts
   ```

---

### Connecting Devices in Obsidian

1. Install and enable the **Self-hosted LiveSync** community plugin in Obsidian.
2. Open **Settings → Self-hosted LiveSync → Setup → Use the copied setup URI**.
3. Paste the `obsidian://setuplivesync?settings=...` URI and enter the `uri_passphrase` printed by `generate_setupuri.ts`.
4. Choose the setup mode:
   - **First device (has your existing notes):** Choose initial setup / **Push (Overwrite remote)** so your local vault uploads to the new empty database.
   - **Additional devices (syncing an existing remote vault):** Apply the same Setup URI (or generate a new one with the exact same `COUCHDB_DATABASE` and `PASSPHRASE`) and choose **Fetch** / **Set up as secondary device** to pull notes down.

> Repeat the database + Setup URI steps for each additional vault (`vault_personal`, `vault_shared`, etc.).

---

## 4. Day-2 Operations

### List all vault databases
```bash
docker exec docker-obsidian-livesync-couchdb sh -c '
  curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" "http://127.0.0.1:5984/_all_dbs"
'
```
*(System databases `_users` and `_replicator` appear alongside your vault databases.)*

### Delete a vault database
```bash
docker exec docker-obsidian-livesync-couchdb sh -c '
  curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" \
    -X DELETE "http://127.0.0.1:5984/vault_old"
'
```

### Backup all vaults
Stop the container briefly for a filesystem-consistent snapshot of `${COUCHDB_DATA}` (default `./data`):
```bash
docker compose stop
tar -czf "couchdb-backup-$(date +%Y%m%d-%H%M%S).tar.gz" ./data
docker compose start
```
*(Replace `./data` with your `COUCHDB_DATA` path if customized in `.env`.)*
