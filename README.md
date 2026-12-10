# Hermes Agentic Workflow - Baseline Docker Compose Stack

Production-oriented, least-privilege Docker Compose baseline for deploying **Hermes Agent** on **Ubuntu 22.04.05 LTS** with Traefik v3 edge routing, read-only Grafana & PostgreSQL MCP integrations, filtered Docker socket control, a read-only Knowledge Library (`/apps`), and cost-efficient LLM/memory discipline.

> **Template Notice:** Sample repository folders under `apps/` (`sds-desktop-api`, `sds-dashboard-web-v2`), SQL diagnostic queries in `config/mcp-toolbox/tools.yaml`, and `CHANGE_ME_*` values in `.env.example` / `hermes-data/.env.example` are baseline templates. Replace placeholders with your real credentials and repositories before production use.

---

## 1. Host Prerequisites

- **OS:** Ubuntu 22.04.05 LTS
- **Compute & Storage:** 4 GB+ RAM, 2+ vCPU cores, 5 GB+ free disk
- **Runtime:** Docker Engine + Docker Compose plugin (`docker compose version`)
- **Log Rotation:** Configured in `docker-compose.yml` via `json-file` (`max-size: "20m"`, `max-file: "5"`) on every service

---

## 2. Architecture & Network Isolation

```mermaid
flowchart LR
  User["Operator / Browser / API Client"] -->|":80 / :443"| Traefik["traefik (v3.3)\nFile Provider Only"]
  subgraph Edge["hermes-edge (172.30.0.0/24)"]
    Traefik -->|"hermes.<domain>"| Hermes["hermes\nWebapp :9120 | API :8642"]
    Traefik -->|"api.<domain>"| Hermes
  end

  subgraph MCP["hermes-mcp (internal: true)"]
    Hermes -->|"/mcp + Bearer token"| McpGrafana["mcp-grafana\n--disable-write (:8000)"]
    Hermes -->|"/mcp"| McpDb["mcp-db-toolbox\nSELECT-only (:5000)"]
  end

  McpGrafana -->|"hermes-mcp-egress / Viewer SA"| ExtGrafana["Existing Grafana\n(External / Host)"]
  McpDb -->|"hermes-mcp-egress / hermes_ro (RO)"| ExtPg["Existing PostgreSQL\n(External / Host)"]

  subgraph DockerCtl["hermes-docker-ctl (internal: true)"]
    Hermes -->|"DOCKER_HOST + /usr/local/bin/docker:ro"| SockProxy["docker-socket-proxy\nFiltered API (:2375)"]
  end

  SockProxy -.->|"/var/run/docker.sock:ro"| HostDocker["Host Docker Daemon"]
```

### Services Overview

| Service | Image | Networks | Host Ports | Key Hardening |
| :--- | :--- | :--- | :--- | :--- |
| `traefik` | `traefik:v3.3` | `hermes-edge` | `80`, `443` | File provider only (no Docker socket), `cap_drop: ALL`, `cap_add: NET_BIND_SERVICE`, `no-new-privileges` |
| `hermes` | `nousresearch/hermes-agent:latest` | `hermes-edge`, `hermes-mcp`, `hermes-docker-ctl` | `127.0.0.1:9120`, `127.0.0.1:8642` | `s6-overlay` UID/GID `10000:10000`, `trusted_proxies: ["172.30.0.0/24"]`, Webapp auth gate, `/usr/local/bin/docker:ro` wrapper, `/apps:ro` |
| `mcp-grafana` | `grafana/mcp-grafana:latest` | `hermes-mcp`, `hermes-mcp-egress` | None | No host ports, `--disable-write`, `--allowed-hosts`, `read_only: true`, `cap_drop: ALL`, Bearer auth, connects to existing external Grafana |
| `mcp-db-toolbox` | `us-central1-docker.pkg.dev/database-toolbox/toolbox/toolbox:latest` | `hermes-mcp`, `hermes-mcp-egress` | None | No host ports, distroless, parameterized SELECT-only `tools.yaml`, `--disable-reload`, `read_only: true`, `cap_drop: ALL`, connects to existing external PostgreSQL |
| `docker-socket-proxy` | `tecnativa/docker-socket-proxy:latest` | `hermes-docker-ctl` | None | Internal only, explicit allowlist (`CONTAINERS`, `NETWORKS`, `IMAGES`, `EXEC`, `LOGS`, `INFO`), `POST=${DOCKER_PROXY_ALLOW_WRITE:-0}` (read-only default `0`), `VOLUMES=0`, `BUILD=0`, `SYSTEM=0`, `SECRETS=0` |

---

## 3. Quick Start on Ubuntu 22.04.05 LTS

### Step 1: Prepare Environment Files & Secrets

```bash
cp .env.example .env
cp hermes-data/.env.example hermes-data/.env
chmod 600 .env hermes-data/.env
```

Generate strong random tokens (`openssl rand -hex 32`) and replace every `CHANGE_ME_*` placeholder in `.env` and `hermes-data/.env`:

- `API_SERVER_KEY`
- `HERMES_DASHBOARD_BASIC_AUTH_PASSWORD` and `HERMES_DASHBOARD_BASIC_AUTH_SECRET`
- `MCP_GRAFANA_SERVER_TOKEN` (must match in `.env` and `hermes-data/.env`)
- `GRAFANA_URL` and `GRAFANA_SERVICE_ACCOUNT_TOKEN` (Viewer role token from your existing Grafana instance)
- `DB_HOST`, `DB_NAME`, `DB_READONLY_USER`, and `DB_READONLY_PASSWORD` (read-only target in your existing PostgreSQL server)
- Add `OPENROUTER_API_KEY` (and optionally `DEEPSEEK_API_KEY` for direct fallback)

### Step 2: Bootstrap Least-Privilege User & Permissions

```bash
sudo ./scripts/setup-ubuntu-least-privilege.sh
```

To also configure UFW (allows SSH before enabling, denies all other inbound traffic; add `--expose-traefik` only when intentionally serving ports 80/443 publicly):

```bash
sudo ./scripts/setup-ubuntu-least-privilege.sh --configure-ufw --expose-traefik
```

> **Docker & UFW Note:** Published ports on `0.0.0.0` bypass UFW via Docker's iptables rules. Keep `BIND_IP=127.0.0.1` in `.env` so direct ports (`9120`, `8642`) stay loopback-only and only Traefik (`80`/`443`) faces external networks.

### Step 3: Validate Compose Syntax & Start the Stack

```bash
# Offline validation against template placeholders
docker compose --env-file .env.example config

# Validate your real .env
docker compose config

# Start baseline stack
docker compose up -d
```

### Step 4: Connect Your Existing Grafana & PostgreSQL

1. **Existing Grafana (`mcp-grafana`):**
   - Sign in to your existing Grafana instance, open **Administration -> Users and access -> Service accounts -> Add service account**, create a service account (for example `hermes-readonly`) with the **Viewer** role (never Editor or Admin), and generate a token.
   - Set `GRAFANA_URL` (for example `https://grafana.company.com`, or `http://host.docker.internal:3000` if Grafana runs on the Docker host and listens on the Docker bridge or `0.0.0.0`) and `GRAFANA_SERVICE_ACCOUNT_TOKEN=...` in `.env`.
2. **Existing PostgreSQL (`mcp-db-toolbox`):**
   - Provision the read-only `hermes_ro` role on your existing PostgreSQL database using `config/postgres/init-readonly-user.sql`:

   ```bash
   DB_READONLY_USER=hermes_ro \
   DB_READONLY_PASSWORD='<strong-password>' \
   POSTGRES_DB='<target_db>' \
   psql -v ON_ERROR_STOP=1 -h <db-host> -U <admin-user> -d <target_db> \
        -f config/postgres/init-readonly-user.sql
   ```

   - Set `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_READONLY_USER`, and `DB_READONLY_PASSWORD` in `.env` (use `host.docker.internal` if PostgreSQL runs on the Docker host and accepts bridge connections).
3. **Apply changes:**

```bash
docker compose up -d mcp-grafana mcp-db-toolbox
```

---

## 4. Security & Least-Privilege Controls

- **No raw Docker socket on Hermes or Traefik:** Traefik uses the static/dynamic file provider (`config/traefik/`). Hermes connects exclusively via `DOCKER_HOST=tcp://docker-socket-proxy:2375` over internal `hermes-docker-ctl`.
- **Dual-layer Docker command restriction:**
  1. `config/hermes/docker-wrapper` is bind-mounted read-only at `/usr/local/bin/docker:ro` (outside writable `/opt/data` and ahead of `/opt/data/.local/bin` and `/usr/bin` on `PATH` while preserving `/opt/hermes/bin:/opt/hermes/.venv/bin` first). It scrubs daemon/compose override env vars, locks `DOCKER_HOST=tcp://docker-socket-proxy:2375`, restricts `docker compose` to canonical `/apps/*` files (scanning against `privileged:`, host namespaces, `docker.sock`, `cap_add:`, `devices:`, and `security_opt:`), restricts `--env-file` to `/apps/*`, and blocks `run`, `build`, `rm`, `--privileged`, `-v`/`--volume`/`--volumes`, `--cap-add`, host namespaces, `-H`/`--context`, and root `exec` (`-u 0` / `-u root`).
  2. `docker-socket-proxy` enforces `POST=${DOCKER_PROXY_ALLOW_WRITE:-0}` (default `0` = read-only `ps`/`inspect`/`logs` at the HTTP proxy layer even if `/usr/bin/docker` were called directly; set `DOCKER_PROXY_ALLOW_WRITE=1` only when enabling `compose up`/`down` and `exec` on `/apps/*` projects) and disables `VOLUMES`, `SWARM`, `SECRETS`, `CONFIGS`, `SYSTEM`, `NODES`, `PLUGINS`, `BUILD`, `COMMIT`, `AUTH`, and `DISTRIBUTION`.
- **Read-only PostgreSQL enforcement:** `config/postgres/init-readonly-user.sql` configures `hermes_ro` with `default_transaction_read_only = on`, `statement_timeout = '15s'`, `lock_timeout = '5s'`, and `SELECT`-only grants. All tools in `config/mcp-toolbox/tools.yaml` are parameterized `SELECT` queries.
- **MCP egress & external target isolation:** `hermes-mcp` remains `internal: true` for `hermes <-> MCP` communication, while `hermes-mcp-egress` (with `host.docker.internal:host-gateway`) gives `mcp-grafana` and `mcp-db-toolbox` outbound reachability to your existing Grafana and PostgreSQL servers without exposing host ports. If your existing Grafana or PostgreSQL runs in another Docker Compose network on the same host (or behind a private bastion), attach that external network or bastion sidecar via an untracked `docker-compose.override.yml`.
- **Trusted reverse proxy subnet:** `hermes-edge` pins `172.30.0.0/24` to match `dashboard.trusted_proxies: ["172.30.0.0/24"]` in `hermes-data/config.yaml` (Hermes rejects `*` and `0.0.0.0/0`). Do **not** use deprecated `HERMES_DASHBOARD=1` or `--insecure`; use the gateway `webapp:` on port `9120` protected by `HERMES_DASHBOARD_BASIC_AUTH_*`.

---

## 5. Production TLS (Traefik Let's Encrypt)

For a real domain (for example `HERMES_DOMAIN=ops.example.com`):

1. Set `HERMES_DOMAIN=ops.example.com` in `.env` and point DNS A/AAAA records for `hermes.ops.example.com` and `api.ops.example.com` at the Ubuntu host.
2. In `config/traefik/traefik.yml`, uncomment `certificatesResolvers.letsencrypt` (set your real ACME email) and uncomment the `web -> websecure` HTTPS redirect.
3. In `config/traefik/dynamic.yml`, uncomment `certResolver: letsencrypt` under each `*-https` router.
4. In `hermes-data/config.yaml`, update `webapp.public_url` to `"https://hermes.ops.example.com"`.
5. Restart Traefik and Hermes: `docker compose up -d traefik hermes`.

---

## 6. Telegram Operational Workflow & Operator Action Items

### Pre-Configured Behavior in This Repo

- **Personal-assistant DM flow (no `/start` required):** In Hermes Agent, `/start` is only Telegram's initial chat handshake (Hermes logs and ignores `/start` without creating or resetting a session). Send normal messages directly in DM and Hermes continues your session automatically. Slash commands (`/new`, `/reset`, `/status`, `/model`, `/resume`, `/compress`, `/sethome`, `/help`) remain available at any time.
- **Manual vs. 8-hour idle session resets (`hermes-data/config.yaml`):**
  - Use `/new` (or `/reset`) whenever you want to start a fresh conversation manually.
  - `session_reset` is pre-configured to `mode: "idle"` and `idle_minutes: 480` (8 hours without a new addressed user turn; slash commands and background/cron turns do not reset or keep the clock alive). Adjust `idle_minutes` in `hermes-data/config.yaml` anytime (for example `240` for 4h or `720` for 12h).
  - **Important:** Upstream Hermes core (`v2026.9.11+`) ignores `session_reset` unless the `hermes-session-reset-policy` catalog plugin is installed (see Action Item 3 below).
- **Authorized group/channel gating with `@bot` mention + zero-token passive observation:**
  - `platforms.telegram.require_mention: true`, `exclusive_bot_mentions: true`, `observe_unmentioned_group_messages: true`, `guest_mode: false`, and `gateway.message_timestamps.enabled: true` are set in `hermes-data/config.yaml`.
  - **Zero-token observation:** In authorized chats where **both** `TELEGRAM_ALLOWED_CHATS` and `TELEGRAM_GROUP_ALLOWED_CHATS` list the chat ID, Hermes silently writes unmentioned messages to the shared chat/topic session transcript (`observed: true`) **without invoking the LLM (0 tokens spent while observing)**. Unmentioned photos, videos, and files are cached locally with a text-only path note (`vision_analyze` / file tools are only called if a later `@bot` turn asks about them).
  - **On-demand context ingestion when tagged:** When someone tags `@your_bot_username` (or replies to the bot / sends `/command@your_bot_username`), Hermes routes to that shared session, prepends the timestamped observed messages under `[Observed Telegram group context - context only, not requests]`, and instructs the model to answer only the current addressed message while consulting observed context if needed.
  - **8-hour observation period behavior & caveat:** Upstream Hermes (`NousResearch/hermes-agent`) does not have a separate rolling-TTL config key for `observed` lines; instead, observed lines live in the active shared session until `/new`, `/reset`, compaction, or a `session_reset` (`idle_minutes: 480` via `hermes-session-reset-policy`). Because unmentioned observed messages do not trigger `pre_gateway_dispatch`, the 8-hour `idle_minutes: 480` timer counts from the last **addressed** (`@bot` / reply) message rather than the last unmentioned chat message. If a group goes >8 hours without tagging `@bot`, the next `@bot` tag starts a fresh session (dropping prior unmentioned lines unless `session_reset.carry_over: { enabled: true }` is added to pass a short redacted excerpt).
- **Default transport & secret hygiene:** Outbound long-polling (no inbound port required; uncomment port `8443` in `docker-compose.yml` only for TLS webhooks). Never paste API keys or passwords into Telegram; edit `.env` and `hermes-data/.env` over SSH on the host instead.

### Post-Deploy Action Items (Telegram, Plugin & Dashboard)

Complete these steps on Telegram and your host/dashboard after copying `.env.example` -> `.env` and `hermes-data/.env.example` -> `hermes-data/.env`:

1. **Configure the Bot in `@BotFather` (Telegram):**
   - Create a bot with `/newbot` (or select yours via `/mybots`) and copy its token for `TELEGRAM_BOT_TOKEN`.
   - **Required for passive group/supergroup observation:** Open `/mybots` -> select your bot -> **Bot Settings -> Group Privacy -> Turn off**, then **remove and re-add** the bot to the group (Telegram caches privacy state on join so bots only see all unmentioned messages after re-adding). *Alternative:* promote the bot to **Group Admin** so Telegram delivers every group message without disabling global privacy.
   - **Optional command menu (`/setcommands`):** Register `/new`, `/reset`, `/status`, `/model`, `/resume`, `/compress`, `/sethome`, and `/help` so Telegram's `/` picker stays organized.
   - **Optional inline command search (`/setinline`):** Enable inline mode to search all Hermes commands and skills by typing `@your_bot_username <query>`.

2. **Authorize Your DM, Group, or Channel IDs (`.env` and `hermes-data/.env`):**
   - **Personal DM access:** Set `TELEGRAM_ALLOWED_USERS` to your numeric Telegram user ID (get it from `@userinfobot` or `@get_id_bot`).
   - **Authorized Group / Supergroup (with passive observation):** Add the bot to the group, find its negative chat ID (e.g., `-1001234567890`), and set **both**:
     - `TELEGRAM_ALLOWED_CHATS=-1001234567890` (restricts non-DM responses to this chat; DMs are never filtered by `TELEGRAM_ALLOWED_CHATS`).
     - `TELEGRAM_GROUP_ALLOWED_CHATS=-1001234567890` (authorizes the shared group session; **required** for `observe_unmentioned_group_messages: true` to record unmentioned chatter—setting `TELEGRAM_GROUP_ALLOWED_USERS` alone leaves passive observation inactive).
   - **Authorized Broadcast Channel:** Add the bot as a **Channel Administrator** (with post/edit message rights; Telegram only delivers `channel_post` updates to admin bots), then set **both** `TELEGRAM_ALLOWED_CHATS=-100...` and `TELEGRAM_GROUP_ALLOWED_CHATS=-100...` (channel posts carry no individual `from_user`, so `TELEGRAM_GROUP_ALLOWED_CHATS` is required). Mention `@your_bot_username` in a post to trigger the bot.
   - Apply env edits with `docker compose up -d hermes`.

3. **Enable the 8-Hour Idle Session Reset Plugin (One-Time on Host):**
   Because `hermes-data` is persisted at `/opt/data`, run this once after starting the stack:

   ```bash
   docker compose exec hermes hermes plugins install hermes-session-reset-policy
   docker compose restart hermes
   docker compose exec hermes hermes plugins list
   docker compose exec hermes hermes doctor
   ```

   - Confirm `hermes-session-reset-policy` is installed and enabled and `hermes doctor` shows no `session_reset` retirement warning.
   - To customize reset behavior later, edit `session_reset` in `hermes-data/config.yaml` (for example `idle_minutes: 480`, `notify: false` to reset silently, or `carry_over: { enabled: true }` to pass a short redacted excerpt across an 8h reset) and run `docker compose restart hermes`.

4. **Hermes Web Dashboard & Home Channel (Webapp `:9120` / `https://hermes.<HERMES_DOMAIN>`):**
   - Sign in to the Hermes Webapp (`HERMES_DASHBOARD_BASIC_AUTH_*`). Under **Messaging -> Telegram**, verify the bot connection shows active (you can also use **Create with QR** / pairing if you did not create the bot manually in `@BotFather`, remembering that non-empty `.env` values take precedence over `config.yaml` / UI writes).
   - Send `/sethome` inside your preferred DM or authorized ops group/channel to bind `TELEGRAM_HOME_CHANNEL` for scheduled cron summaries and alerts.

---

## 7. Cost Discipline, Cron Model-Pinning & External State-Marker Pattern

1. **Primary + Fallback Routing:** `hermes-data/config.yaml` defaults to `openrouter` -> `deepseek/deepseek-chat` with `openrouter.response_cache: true`, failing over to direct `deepseek` (`deepseek-chat`) and then `openrouter` -> `anthropic/claude-sonnet-4` only when upstream errors occur.
2. **Compact Always-Loaded Memory:** Keep `hermes-data/memories/MEMORY.md` under 200 words with a single pointer to `memories/NOTES_INDEX.md` and `/apps/index.md` so the cached system prefix stays small and stable.
3. **Cron Model-Pinning:** For any scheduled Hermes cron job (health summaries, alert digests, log checks), explicitly pin the job's model to the lowest-cost tier (`deepseek/deepseek-chat`) rather than inheriting an interactive reasoning model.
4. **External State-Marker Pattern (Avoid Burning Tokens on Healthy Polls):**
   Run a lightweight deterministic host script on `cron` / `systemd` timer that inspects service health or alert state and compares a hash against a state marker file (for example `/var/tmp/hermes-health.state`). Only call the Hermes API (`http://127.0.0.1:8642`) or trigger an agent run when the marker changes:

   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   MARKER="/var/tmp/hermes-stack-health.sha256"
   CURRENT="$(docker compose -f /opt/hermes-baseline/docker-compose.yml ps --format json | sha256sum | awk '{print $1}')"
   PREVIOUS="$(cat "$MARKER" 2>/dev/null || true)"
   if [ "$CURRENT" != "$PREVIOUS" ]; then
     printf '%s\n' "$CURRENT" > "$MARKER"
     # State changed -> now invoke Hermes triage endpoint/alert
   fi
   ```

---

## 8. Knowledge Library (`/apps`) & API-Runner Skill

- Populate `/apps/index.md` and per-repository folders (`/apps/<repo>/{AGENT.md,docs/,api/collection.json,graphify-out/}`) on the host.
- `./apps` is mounted read-only (`:ro`) inside `hermes` so Hermes can inspect specs, Graphify maps, and approved Compose projects without mutating them.
- Use `hermes-data/skills/api-runner/SKILL.md` for HTTP checks: read-only (`GET`/`HEAD`/`OPTIONS`) checks load tokens silently from `/opt/data/.env`, while `POST`/`PUT`/`PATCH`/`DELETE` calls require explicit operator approval.

---

## 9. Verification Checklist

Run these checks after deployment on Ubuntu 22.04.05 LTS:

```bash
# 1. Offline Compose config rendering
docker compose --env-file .env.example config

# 2. Container status and non-root UID check
docker compose ps
docker compose exec hermes id

# 3. Docker wrapper guardrail checks (inside hermes container)
docker compose exec hermes docker ps                                  # Should succeed
docker compose exec hermes docker run --privileged alpine sh          # Must exit 126 (blocked)
docker compose exec hermes docker compose down -v                     # Must exit 126 (blocked)
docker compose exec hermes docker exec -u 0 hermes id                 # Must exit 126 (blocked)

# 4. Read-only PostgreSQL role verification against your external target
psql -h "<db-host>" -U hermes_ro -d "<target_db>" \
  -c "CREATE TABLE should_fail (id int);"                             # Must fail: read-only transaction

# 5. Internal MCP reachability from hermes container (never exposed on host)
docker compose exec hermes sh -c 'wget -qO- --header="Authorization: Bearer ${MCP_GRAFANA_SERVER_TOKEN}" http://mcp-grafana:8000/mcp || true'
docker compose exec hermes sh -c 'wget -qO- http://mcp-db-toolbox:5000/mcp || true'
```
