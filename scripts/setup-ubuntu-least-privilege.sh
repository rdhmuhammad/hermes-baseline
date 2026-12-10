#!/usr/bin/env bash
# =============================================================================
# Hermes Agentic Workflow - Ubuntu 22.04.05 LTS Least-Privilege Host Bootstrap
# =============================================================================
# Idempotent setup script that:
#   1. Creates a dedicated non-login `hermes` system user/group (UID/GID 10000)
#      WITHOUT adding it to the `docker` group.
#   2. Applies least-privilege ownership and permissions to `./hermes-data`,
#      `./apps` (read-only to Hermes), `.env` files, and `config/hermes/docker-wrapper`.
#   3. Optionally configures UFW firewall rules (opt-in via `--configure-ufw`).
#
# Usage:
#   sudo ./scripts/setup-ubuntu-least-privilege.sh
#   sudo ./scripts/setup-ubuntu-least-privilege.sh --configure-ufw --expose-traefik
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="${PROJECT_DIR:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
HERMES_USER="${HERMES_USER:-hermes}"
HERMES_UID="${HERMES_UID:-10000}"
HERMES_GID="${HERMES_GID:-10000}"
ENABLE_UFW="${ENABLE_UFW:-false}"
EXPOSE_TRAEFIK_PUBLIC="${EXPOSE_TRAEFIK_PUBLIC:-false}"
SSH_PORT="${SSH_PORT:-22}"

usage() {
    cat <<'EOF'
Usage: sudo ./scripts/setup-ubuntu-least-privilege.sh [OPTIONS]

Options:
  --project-dir DIR     Path to hermes-baseline repository (default: repo root)
  --configure-ufw       Configure and enable UFW (allows SSH first, denies inbound)
  --expose-traefik      With --configure-ufw, allow public TCP 80 and 443 for Traefik
  --ssh-port PORT       SSH port to allow in UFW (default: 22)
  -h, --help            Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --project-dir)
            [ "$#" -ge 2 ] || { echo "Error: --project-dir requires a path" >&2; exit 2; }
            PROJECT_DIR="$2"
            shift 2
            ;;
        --configure-ufw)
            ENABLE_UFW="true"
            shift
            ;;
        --expose-traefik)
            EXPOSE_TRAEFIK_PUBLIC="true"
            shift
            ;;
        --ssh-port)
            [ "$#" -ge 2 ] || { echo "Error: --ssh-port requires a port number" >&2; exit 2; }
            SSH_PORT="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: unknown option '$1'" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "Error: run this script as root (for example: sudo $0)" >&2
    exit 1
fi

if [ ! -f "${PROJECT_DIR}/docker-compose.yml" ]; then
    echo "Error: docker-compose.yml not found in '${PROJECT_DIR}'" >&2
    exit 1
fi

echo "[1/5] Checking host prerequisites..."
if [ -r /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    echo "  OS: ${PRETTY_NAME:-unknown}"
fi

if ! command -v docker >/dev/null 2>&1; then
    echo "  Warning: 'docker' binary not found on PATH. Install Docker Engine + Compose plugin before starting the stack."
elif ! docker compose version >/dev/null 2>&1; then
    echo "  Warning: 'docker compose' plugin not available. Install docker-compose-plugin."
else
    echo "  Docker Compose: $(docker compose version)"
fi

echo "[2/5] Ensuring least-privilege system account ${HERMES_USER} (${HERMES_UID}:${HERMES_GID})..."
if getent group "${HERMES_USER}" >/dev/null 2>&1; then
    EXISTING_GID="$(getent group "${HERMES_USER}" | cut -d: -f3)"
    if [ "${EXISTING_GID}" != "${HERMES_GID}" ]; then
        echo "Error: group '${HERMES_USER}' exists with GID ${EXISTING_GID}, expected ${HERMES_GID}. Set HERMES_GID=${EXISTING_GID} or reconcile manually." >&2
        exit 1
    fi
else
    if getent group "${HERMES_GID}" >/dev/null 2>&1; then
        CONFLICT_GROUP="$(getent group "${HERMES_GID}" | cut -d: -f1)"
        echo "Error: GID ${HERMES_GID} is already assigned to group '${CONFLICT_GROUP}'. Override HERMES_GID in .env and re-run." >&2
        exit 1
    fi
    groupadd --system --gid "${HERMES_GID}" "${HERMES_USER}"
    echo "  Created system group '${HERMES_USER}' (GID ${HERMES_GID})"
fi

if id -u "${HERMES_USER}" >/dev/null 2>&1; then
    EXISTING_UID="$(id -u "${HERMES_USER}")"
    if [ "${EXISTING_UID}" != "${HERMES_UID}" ]; then
        echo "Error: user '${HERMES_USER}' exists with UID ${EXISTING_UID}, expected ${HERMES_UID}. Set HERMES_UID=${EXISTING_UID} or reconcile manually." >&2
        exit 1
    fi
else
    if getent passwd "${HERMES_UID}" >/dev/null 2>&1; then
        CONFLICT_USER="$(getent passwd "${HERMES_UID}" | cut -d: -f1)"
        echo "Error: UID ${HERMES_UID} is already assigned to user '${CONFLICT_USER}'. Override HERMES_UID in .env and re-run." >&2
        exit 1
    fi
    useradd \
        --system \
        --uid "${HERMES_UID}" \
        --gid "${HERMES_GID}" \
        --no-create-home \
        --shell /usr/sbin/nologin \
        --comment "Hermes Agent Least-Privilege Service Account" \
        "${HERMES_USER}"
    echo "  Created system user '${HERMES_USER}' (UID ${HERMES_UID}, nologin)"
fi

if id -nG "${HERMES_USER}" | tr ' ' '\n' | grep -qx 'docker'; then
    echo "  Warning: '${HERMES_USER}' is in the 'docker' group. Remove it for least privilege: sudo gpasswd -d ${HERMES_USER} docker"
fi

echo "[3/5] Applying permissions on ${PROJECT_DIR}/hermes-data and ${PROJECT_DIR}/apps..."
mkdir -p \
    "${PROJECT_DIR}/hermes-data/memories" \
    "${PROJECT_DIR}/hermes-data/skills" \
    "${PROJECT_DIR}/apps"

# Hermes state directory: owned by hermes (10000:10000), private to user/group.
chown -R "${HERMES_UID}:${HERMES_GID}" "${PROJECT_DIR}/hermes-data"
find "${PROJECT_DIR}/hermes-data" -type d -exec chmod 750 {} +
find "${PROJECT_DIR}/hermes-data" -type f -exec chmod 640 {} +


if [ -f "${PROJECT_DIR}/hermes-data/.env" ]; then
    chown "${HERMES_UID}:${HERMES_GID}" "${PROJECT_DIR}/hermes-data/.env"
    chmod 600 "${PROJECT_DIR}/hermes-data/.env"
else
    echo "  Note: ${PROJECT_DIR}/hermes-data/.env does not exist yet (copy from hermes-data/.env.example)."
fi

# Knowledge Library (/apps): readable by hermes (UID/GID 10000), non-writable by hermes.
chown -R "root:${HERMES_GID}" "${PROJECT_DIR}/apps"
find "${PROJECT_DIR}/apps" -type d -exec chmod 755 {} +
find "${PROJECT_DIR}/apps" -type f -exec chmod 644 {} +

# Static Compose configs & read-only Docker CLI wrapper: root-owned, readable by non-root containers.
if [ -d "${PROJECT_DIR}/config" ]; then
    chown -R root:root "${PROJECT_DIR}/config"
    find "${PROJECT_DIR}/config" -type d -exec chmod 755 {} +
    find "${PROJECT_DIR}/config" -type f -exec chmod 644 {} +
fi
if [ -f "${PROJECT_DIR}/config/hermes/docker-wrapper" ]; then
    chown root:root "${PROJECT_DIR}/config/hermes/docker-wrapper"
    chmod 755 "${PROJECT_DIR}/config/hermes/docker-wrapper"
fi

echo "[4/5] Hardening root .env and script permissions..."
if [ -f "${PROJECT_DIR}/.env" ]; then
    chmod 600 "${PROJECT_DIR}/.env"
else
    echo "  Note: ${PROJECT_DIR}/.env does not exist yet (copy from .env.example and replace CHANGE_ME_* values)."
fi
chmod 755 "${PROJECT_DIR}/scripts/setup-ubuntu-least-privilege.sh"

echo "[5/5] Firewall (UFW) configuration..."
if [ "${ENABLE_UFW}" = "true" ]; then
    if ! command -v ufw >/dev/null 2>&1; then
        echo "Error: --configure-ufw requested, but 'ufw' is not installed (run: sudo apt-get install -y ufw)." >&2
        exit 1
    fi
    echo "  Allowing SSH on TCP/${SSH_PORT} before enabling UFW..."
    ufw allow "${SSH_PORT}/tcp" comment 'SSH'
    ufw default deny incoming
    ufw default allow outgoing
    if [ "${EXPOSE_TRAEFIK_PUBLIC}" = "true" ]; then
        ufw allow 80/tcp comment 'Traefik HTTP'
        ufw allow 443/tcp comment 'Traefik HTTPS'
    else
        echo "  Public ports 80/443 left closed (re-run with --expose-traefik to open them)."
    fi
    ufw --force enable
    ufw status verbose
    echo "  Reminder: Keep BIND_IP=127.0.0.1 in .env so Docker does not bypass UFW on direct service ports."
else
    echo "  Skipped UFW changes (pass --configure-ufw to enable opt-in host firewall rules)."
fi

echo "Done. Next steps:"
echo "  1. Populate ${PROJECT_DIR}/.env and ${PROJECT_DIR}/hermes-data/.env (chmod 600)."
echo "  2. Validate config: docker compose config"
echo "  3. Start baseline:  docker compose up -d"
