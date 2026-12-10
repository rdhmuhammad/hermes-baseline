# sds-dashboard-web-v2 - Agent Guide (Example Template)

> **Template Notice:** Replace this file with repository-specific guidance for your real frontend dashboard repository.

## Service Summary

- **Role:** Example web dashboard frontend consuming `sds-desktop-api`.
- **Documentation:** `/apps/sds-dashboard-web-v2/docs/overview.md`
- **Structural Code Graph:** `/apps/sds-dashboard-web-v2/graphify-out/`

## Safe Triage Workflow

1. Check `graphify-out/` and `docs/overview.md` before searching source files.
2. Correlate client-reported errors with backend status in `sds-desktop-api` and Grafana dashboards via the `grafana` MCP server.
3. `/apps` is mounted read-only (`:ro`) during investigation; draft code fixes as patches or proposals for operator review.
