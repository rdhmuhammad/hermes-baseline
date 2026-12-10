# sds-dashboard-web-v2 Overview (Example Template)

> **Template Notice:** Baseline placeholder documentation. Replace with real frontend stack, build pipeline, routing, and backend dependency notes.

## Architecture

- **Type:** Single-page / web operations dashboard
- **Upstream API:** `sds-desktop-api`
- **Observability:** Frontend error rate and latency metrics tracked in Grafana

## Common Triage Checks

- Verify upstream `sds-desktop-api` health (`GET /health`) before attributing failures to the UI layer.
- Inspect recent container logs via restricted `docker compose logs` or Grafana panels.
