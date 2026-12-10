# Hermes Baseline Memory

- Host runs Docker Compose baseline on Ubuntu 22.04.05 LTS with isolated `hermes-edge` (`172.30.0.0/24`), `hermes-mcp`, and `hermes-docker-ctl` networks.
- Primary LLM is `deepseek/deepseek-chat` via OpenRouter with response caching enabled; fallbacks are direct DeepSeek and `anthropic/claude-sonnet-4`.
- MCP integrations are read-only by default: `grafana` (Viewer SA, `--disable-write`) and `database` (Google MCP Toolbox using `hermes_ro`).
- Docker CLI access is filtered by `/usr/local/bin/docker` (read-only mount) and `docker-socket-proxy`.
- Keep this file concise (<200 words) to protect prompt cache efficiency.
- Load detailed references on demand from `memories/NOTES_INDEX.md` and `/apps/index.md`.
