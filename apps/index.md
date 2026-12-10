# Application Knowledge Library Index (Baseline Template)

> **Template Notice:** The repositories listed below (`sds-desktop-api` and `sds-dashboard-web-v2`) are baseline example templates illustrating the Knowledge Library directory structure mounted read-only at `/apps:ro` inside the Hermes container. Replace or extend these folders with your real application documentation, API collections, and Graphify outputs.

## Catalog

| Repository | Purpose | Agent Guide | Docs | API Collection | Code Graph |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `sds-desktop-api` *(example)* | Backend HTTP API service | [`AGENT.md`](./sds-desktop-api/AGENT.md) | [`docs/overview.md`](./sds-desktop-api/docs/overview.md) | [`api/collection.json`](./sds-desktop-api/api/collection.json) | [`graphify-out/README.md`](./sds-desktop-api/graphify-out/README.md) |
| `sds-dashboard-web-v2` *(example)* | Web operations dashboard | [`AGENT.md`](./sds-dashboard-web-v2/AGENT.md) | [`docs/overview.md`](./sds-dashboard-web-v2/docs/overview.md) | N/A (frontend consumer) | [`graphify-out/README.md`](./sds-dashboard-web-v2/graphify-out/README.md) |

## Onboarding a Real Repository

1. Create `/apps/<repo-name>/` on the Ubuntu host.
2. Add `AGENT.md` summarizing stack, run commands, safe inspection entry points, and ownership boundaries.
3. Add `docs/overview.md` (architecture, dependencies, key dashboards/alerts).
4. If the service exposes HTTP endpoints, export a sanitized Postman/collection spec into `api/collection.json` with `{{ENV_VAR}}` placeholders (zero real tokens).
5. Place Graphify structural outputs (`graph.json`, `GRAPH_REPORT.md`) under `graphify-out/` so Hermes can navigate architecture without brute-force repository scans.
6. Register the repository in the catalog table above.
