# Obsidian LiveSync — Shared CouchDB Stack

Single shared CouchDB 3.5.1 container configured for [Obsidian LiveSync](https://github.com/vrtmrz/docker-obsidian-livesync), designed to host **multiple Obsidian vaults as separate databases** on one instance without duplicating database containers.

---

## 1. Host & Dockge Setup (`/opt/stacks/docker-docker-obsidian-livesync-couchdb`)

1. Ensure the shared external Docker network exists:
   ```bash
   docker network create proxy_net
   ```
   *(Optional: if other stacks on this host will connect to CouchDB internally without going through NPM, also run `docker network create services_net` and uncomment `services_net` in `compose.yaml`.)*

2. Clone or add the stack in Dockge at `/opt/stacks/docker-docker-obsidian-livesync-couchdb` (stack name must match `COMPOSE_PROJECT_NAME=docker-obsidian-livesync-couchdb`).

3. Create and lock down `.env`:
   ```bash
   cp .env.example .env
   chmod 600 .env
   ```
   Edit `.env` and set `SERVER_URL`, `COUCHDB_USER`, `COUCHDB_PASSWORD`, and (optionally) your default `COUCHDB_DATABASE` and `PASSPHRASE`.

4. Build and start the stack:
   ```bash
   GIT_HASH=$(git rev-parse --short HEAD) docker compose up -d --build
   ```
   *(Dockge injects `GIT_HASH` automatically on Start/Restart.)*

---

## 2. Nginx Proxy Manager (NPM) Proxy Host

Create a Proxy Host in NPM on `proxy_net`:

- **Domain Names**: `sync.example.com` (must match `SERVER_URL` in `.env`)
- **Scheme**: `http`
- **Forward Hostname / IP**: `docker-obsidian-livesync-couchdb`
- **Forward Port**: `5984`
- **Websockets Support**: Enabled
- **SSL**: Request/assign TLS certificate + enable **Force SSL**, **HTTP/2 Support**, and **HSTS**
- **Advanced → Custom Nginx Configuration** (recommended for Obsidian LiveSync attachments and `_changes` continuous feeds):
  ```nginx
  client_max_body_size 100m;
  proxy_buffering off;
  proxy_read_timeout 3600s;
  ```

---

## 3. Multi-Vault Setup (One Shared CouchDB Container)

All vaults share the same `SERVER_URL` and CouchDB container, isolated by **database name** (`COUCHDB_DATABASE`) and **end-to-end encryption passphrase** (`PASSPHRASE`).

### Create a Vault Database
*(Obsidian LiveSync can auto-create the database when using admin credentials, or you can pre-create it explicitly inside the container:)*
```bash
docker exec docker-obsidian-livesync-couchdb \
  curl -fsS -u "${COUCHDB_USER}:${COUCHDB_PASSWORD}" -X PUT "http://127.0.0.1:5984/vault_work"
```

### Generate an Obsidian Setup URI per Vault
Default vault (reads `COUCHDB_DATABASE` and `PASSPHRASE` from `.env`):
```bash
docker exec docker-obsidian-livesync-couchdb \
  deno run --allow-env --allow-net /scripts/generate_setupuri.ts
```

Additional vault (override database name and passphrase without restarting CouchDB):
```bash
docker exec \
  -e COUCHDB_DATABASE=vault_work \
  -e PASSPHRASE=another_strong_passphrase \
  docker-obsidian-livesync-couchdb \
  deno run --allow-env --allow-net /scripts/generate_setupuri.ts
```

*(Optional least-privilege isolation: you can also create dedicated CouchDB users in `_users` and assign per-database `_security` members, then pass `-e COUCHDB_USER=... -e COUCHDB_PASSWORD=...` when generating that vault's Setup URI.)*

---

## 4. Uptime Kuma Monitoring

- **Monitor Type**: HTTP(s)
- **URL**: `https://sync.example.com/_up`
- **Expected Status Code**: `200` (returns `{"status":"ok"}`)
- **Interval**: `60s`
