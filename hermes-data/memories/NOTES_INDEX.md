# On-Demand Notes Index

Read these references only when the current task needs them so `memories/MEMORY.md` remains compact and cache-friendly:

- **Application Knowledge Library:** `/apps/index.md` (catalog of repos, docs, API collections, and Graphify outputs)
- **Operational Guardrails:** `/opt/data/SOUL.md`
- **API-Runner Procedure:** `/opt/data/skills/api-runner/SKILL.md`
- **Observability MCP (`grafana`):** `http://mcp-grafana:8000/mcp` (read-only dashboards, alerts, and metrics via Viewer service account)
- **Database MCP (`database`):** `http://mcp-db-toolbox:5000/mcp` (read-only parameterized SQL diagnostics via `hermes_ro`, 15s statement timeout)
- **Docker Wrapper Policy:** `/usr/local/bin/docker` (`:ro`) (permits `docker compose up|down|ps|logs|exec|config` and `docker ps|inspect|exec|logs|version`; blocks privileged flags, host mounts, root exec, and volume deletion)
- **Cost Controls:** Pin scheduled/cron tasks to `deepseek/deepseek-chat` and check an external deterministic state marker before invoking LLM reasoning; start fresh Telegram threads with `/new`.
