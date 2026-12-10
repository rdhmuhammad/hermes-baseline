# sds-desktop-api - Agent Guide (Example Template)

> **Template Notice:** Replace this file with repository-specific guidance for your real backend service.

## Service Summary

- **Role:** Example backend REST API serving desktop and web dashboard clients.
- **Documentation:** `/apps/sds-desktop-api/docs/overview.md`
- **API Collection:** `/apps/sds-desktop-api/api/collection.json` (use with the `api-runner` skill)
- **Structural Code Graph:** `/apps/sds-desktop-api/graphify-out/`

## Safe Triage Workflow

1. Check Grafana dashboards and alerts via the `grafana` MCP server first.
2. Run read-only database diagnostics (`list-tables`, `inspect-active-queries`, `inspect-table-row-estimates`) via the `database` MCP server.
3. Verify API health using read-only endpoints (`GET /health`, `GET /api/v1/status`) from `api/collection.json` with variables loaded silently from `/opt/data/.env`.
4. **Never** execute `POST`, `PUT`, `PATCH`, or `DELETE` endpoints (such as `POST /api/v1/jobs/sync`) without explicit operator confirmation.
