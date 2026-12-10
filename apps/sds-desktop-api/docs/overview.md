# sds-desktop-api Overview (Example Template)

> **Template Notice:** Baseline placeholder documentation. Replace with real architecture, SLA, dependency, and runbook details.

## Architecture

- **Runtime:** HTTP API service behind reverse proxy
- **Primary Datastore:** PostgreSQL (read-only diagnostics available through `mcp-db-toolbox` using `hermes_ro`)
- **Observability:** Metrics and alerts surfaced in Grafana (`grafana` MCP server)

## Key Endpoints (Example)

| Method | Path | Access Policy | Purpose |
| :--- | :--- | :--- | :--- |
| `GET` | `/health` | Read-only (auto-allowed) | Liveness and dependency check |
| `GET` | `/api/v1/status` | Read-only (auto-allowed) | Service version and queue depth |
| `POST` | `/api/v1/jobs/sync` | Write (requires explicit approval) | Trigger asynchronous reconciliation job |

## Environment Variables Referenced by `api-runner`

- `SDS_DESKTOP_API_BASE_URL` (defined in `/opt/data/.env`)
- `SDS_DESKTOP_API_TOKEN` (defined in `/opt/data/.env`; never printed or logged)
