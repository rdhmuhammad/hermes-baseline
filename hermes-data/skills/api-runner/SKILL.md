---
name: api-runner
description: Discover repo API collections under /apps/<repo>/api/collection.json, execute read-only checks with tokens loaded silently from /opt/data/.env, and enforce explicit user approval before any write HTTP method.
---

# API-Runner Skill

Use this skill when inspecting or calling an application HTTP API documented in the Knowledge Library (`/apps`).

## Workflow

1. **Discover the target collection.**
   - Read `/apps/index.md` to locate the target repository directory.
   - Read `/apps/<repo>/AGENT.md` and `/apps/<repo>/api/collection.json` to identify the exact endpoint path, HTTP method, required headers, query parameters, and expected environment variable names (for example `{{SDS_DESKTOP_API_BASE_URL}}` and `{{SDS_DESKTOP_API_TOKEN}}`).
   - Never guess undocumented endpoints or invent credentials.

2. **Load secrets safely from `/opt/data/.env`.**
   - Source or read required variables from `/opt/data/.env` (or container environment) inside the execution subshell only.
   - **Never** print, echo, log, or include token values in command summaries, error messages, or chat replies.
   - **Never** pass `-v` / `--verbose` / `--trace*` to `curl` when `Authorization`, `Cookie`, or API-key headers are present.
   - If a required variable is missing or still set to a `CHANGE_ME_*` placeholder, stop and tell the operator which variable name in `/opt/data/.env` needs to be configured on the host (do not ask them to paste the secret in chat).

3. **Enforce method guardrails.**
   - **Read-only methods (`GET`, `HEAD`, `OPTIONS`):** May run directly for triage, health checks, and status verification.
   - **Write / state-changing methods (`POST`, `PUT`, `PATCH`, `DELETE`):** **STOP before execution** and ask the operator for explicit confirmation. Your confirmation prompt must state:
     - Target repository and environment (`base_url`)
     - HTTP method and full path
     - Redacted request body (omit or mask secrets and PII)
     - Expected side effect and whether it is reversible
   - Execute a write method only after receiving an explicit yes for that exact call.

4. **Execute and report cleanly.**
   - Use bounded timeouts (`--connect-timeout 5 --max-time 20`) and capture HTTP status code separately from response body.
   - Summarize the HTTP status code, latency, and relevant response fields (truncating large payloads and redacting any tokens or sensitive fields).
