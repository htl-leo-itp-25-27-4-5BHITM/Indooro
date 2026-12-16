#!/usr/bin/env bash
# Starts the Indooro MCP adapter (stdio) against the LOCAL stack. Prints nothing to stdout except MCP messages.
#
# Credentials come from the repository's local .env (never committed) or from a file named in INDOORO_ENV_FILE.
# Values are loaded into the adapter's environment only; they are not printed or logged.
#   KC_ADMIN_WEB_CLIENT_SECRET  ->  INDOORO_MCP_CLIENT_SECRET
#   KC_DEMO_ADMIN_PASSWORD      ->  INDOORO_MCP_PASSWORD   (user indooro-admin unless INDOORO_MCP_USERNAME is set)
# Set INDOORO_MCP_ALLOW_PREPARE=true to list the gated tool prepare_product_import.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(git -C "$here" rev-parse --show-toplevel)"
env_file="${INDOORO_ENV_FILE:-$root/.env}"
if [ ! -f "$env_file" ]; then
  echo "indooro-mcp: no env file at the expected place; set INDOORO_ENV_FILE." >&2
  exit 1
fi

# Read only the three names we need; do not source the file (no code execution, no leaking of other values).
read_var() { grep -E "^$1=" "$env_file" | tail -n 1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'\$//"; }
secret="$(read_var KC_ADMIN_WEB_CLIENT_SECRET)"
password="$(read_var KC_DEMO_ADMIN_PASSWORD)"

export INDOORO_MCP_BACKEND_URL="${INDOORO_MCP_BACKEND_URL:-http://127.0.0.1:8080}"
export INDOORO_MCP_KEYCLOAK_URL="${INDOORO_MCP_KEYCLOAK_URL:-http://127.0.0.1:8180}"
export INDOORO_MCP_USERNAME="${INDOORO_MCP_USERNAME:-indooro-admin}"
export INDOORO_MCP_CLIENT_SECRET="${INDOORO_MCP_CLIENT_SECRET:-$secret}"
export INDOORO_MCP_PASSWORD="${INDOORO_MCP_PASSWORD:-$password}"
unset secret password

jar="$here/target/indooro-mcp-0.1.0-SNAPSHOT-runner.jar"
if [ ! -f "$jar" ]; then
  echo "indooro-mcp: jar missing, building (mvn -B -q -DskipTests package)." >&2
  (cd "$here" && mvn -B -q -DskipTests package >&2)
fi
exec java -jar "$jar"
