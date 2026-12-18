#!/usr/bin/env bash
# Lokaler Entwicklungs-Stack (PostgreSQL, Keycloak, OpenSearch). Nur fuer Entwicklerrechner.
# Details: docs/guides/LOCAL_STACK.md. Gibt nie Passwoerter oder Secrets aus.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

PROJECT="indooro-dev"
PG_PORT="${STACK_PG_PORT:-5432}"
WAIT_SECONDS="${STACK_WAIT_SECONDS:-180}"
SEED_SCRIPT="${STACK_SEED_SCRIPT:-scripts/dev/seed_readiness_demo.py}"
KEYCLOAK_URL="http://127.0.0.1:8180"
OPENSEARCH_URL="http://127.0.0.1:9200"
BACKEND_URL="http://127.0.0.1:8080"

usage() {
  cat <<'USAGE'
Aufruf: scripts/dev/stack.sh <befehl>

  init            .env aus .env.example mit Zufallswerten anlegen (ueberschreibt nie)
  up              PostgreSQL, Keycloak und OpenSearch starten und auf Bereitschaft warten
  status          Zustand der Dienste anzeigen (Exit 0 nur wenn alle laufen)
  backend         Quarkus-Backend im Dev-Modus starten (./mvnw quarkus:dev)
  seed            Demodaten anlegen (Backend muss laufen)
  down            Container stoppen, Daten bleiben erhalten
  reset --yes     Container UND Volumes des Projekts indooro-dev loeschen

Umgebung: STACK_PG_PORT (5432), STACK_WAIT_SECONDS (180), STACK_SEED_SCRIPT
USAGE
}

die() { echo "Fehler: $*" >&2; exit 1; }

compose() {
  docker compose -p "$PROJECT" -f docker-compose.yml -f docker-compose.dev.yml --env-file .env "$@"
}

need_tool() { command -v "$1" >/dev/null 2>&1 || die "Werkzeug '$1' fehlt (siehe docs/guides/LOCAL_STACK.md)."; }

random_hex() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 16
  else
    python3 -c 'import secrets;print(secrets.token_hex(16))'
  fi
}

# Older .env files lack variables added to .env.example later (e.g. KC_DEMO_VIEWER_PASSWORD).
# Appends a generated value for each missing PASSWORD/SECRET name; existing values stay untouched.
add_missing_generated() {
  [ -f .env.example ] || return 0
  local line name added=()
  while IFS= read -r line || [ -n "$line" ]; do
    name="${line%%=*}"
    if [[ "$line" == *=* && "$line" != \#* && ( "$name" == *PASSWORD* || "$name" == *SECRET* ) ]] \
      && ! grep -q "^${name}=" .env; then
      printf '%s=%s\n' "$name" "$(random_hex)" >> .env
      added+=("$name")
    fi
  done < .env.example
  if [ ${#added[@]} -gt 0 ]; then
    echo ".env ergaenzt, neu erzeugt: ${added[*]}"
  else
    echo ".env ist vorhanden und bleibt unveraendert."
  fi
}

cmd_init() {
  if [ -e .env ]; then
    add_missing_generated
    return 0
  fi
  [ -f .env.example ] || die ".env.example fehlt."
  umask 077
  local created=() line name client_secret=""
  local tmp
  tmp="$(mktemp .env.XXXXXX)"
  trap 'rm -f "$tmp"' EXIT
  while IFS= read -r line || [ -n "$line" ]; do
    name="${line%%=*}"
    if [[ "$line" == *=* && "$line" != \#* && ( "$name" == *PASSWORD* || "$name" == *SECRET* ) ]]; then
      local generated
      generated="$(random_hex)"
      if [ "$name" = "KC_ADMIN_WEB_CLIENT_SECRET" ]; then client_secret="$generated"; fi
      printf '%s=%s\n' "$name" "$generated" >> "$tmp"
      created+=("$name")
    else
      printf '%s\n' "$line" >> "$tmp"
    fi
  done < .env.example
  if [ -n "$client_secret" ] && grep -q '^OIDC_CLIENT_SECRET' "$tmp"; then
    local fixed
    fixed="$(mktemp .env.XXXXXX)"
    while IFS= read -r line || [ -n "$line" ]; do
      if [ "${line%%=*}" = "OIDC_CLIENT_SECRET" ]; then
        printf '%s=%s\n' "${line%%=*}" "$client_secret"
      else
        printf '%s\n' "$line"
      fi
    done < "$tmp" > "$fixed"
    mv "$fixed" "$tmp"
  fi
  chmod 600 "$tmp"
  mv "$tmp" .env
  trap - EXIT
  echo ".env angelegt (Modus 600). Erzeugte Werte fuer: ${created[*]}"
}

check_env_complete() {
  local missing=() line name
  while IFS= read -r line; do
    [[ "$line" == \#* || "$line" != *=* ]] && continue
    name="${line%%=*}"
    grep -q "^${name}=" .env || missing+=("$name")
  done < .env.example
  if [ "${#missing[@]}" -gt 0 ]; then
    die ".env unvollstaendig, es fehlen: ${missing[*]} (siehe .env.example)."
  fi
}

http_code() { curl -s -o /dev/null -w '%{http_code}' --max-time 3 "$1" 2>/dev/null || true; }

ready_postgres() { compose exec -T postgres pg_isready -U indooro -d indooro >/dev/null 2>&1; }
ready_keycloak() { [ "$(http_code "$KEYCLOAK_URL/realms/indooro/.well-known/openid-configuration")" = "200" ]; }
ready_opensearch() {
  local body
  body="$(curl -s --max-time 3 "$OPENSEARCH_URL/_cluster/health" 2>/dev/null || true)"
  [[ "$body" == *'"status"'* && "$body" != *'"status":"red"'* ]]
}

wait_for() {
  local label="$1" service="$2" fn="$3" waited=0
  until "$fn"; do
    if [ "$waited" -ge "$WAIT_SECONDS" ]; then
      echo "Fehler: $label nicht bereit nach ${WAIT_SECONDS}s. Log: docker compose -p $PROJECT logs $service" >&2
      exit 1
    fi
    sleep 2
    waited=$((waited + 2))
  done
  echo "bereit: $label"
}

cmd_up() {
  need_tool docker
  need_tool curl
  cmd_init
  check_env_complete
  compose up -d postgres keycloak opensearch
  wait_for "PostgreSQL (127.0.0.1:$PG_PORT)" postgres ready_postgres
  wait_for "Keycloak ($KEYCLOAK_URL)" keycloak ready_keycloak
  wait_for "OpenSearch ($OPENSEARCH_URL)" opensearch ready_opensearch
  echo "Stack laeuft. Weiter: scripts/dev/stack.sh backend (zweites Terminal), danach seed."
}

cmd_status() {
  need_tool docker
  need_tool curl
  [ -f .env ] || die ".env fehlt, zuerst: scripts/dev/stack.sh init"
  local failed=0
  report() {
    if "$3"; then echo "$1  $2  up"; else echo "$1  $2  down"; failed=1; fi
  }
  report postgres "127.0.0.1:$PG_PORT" ready_postgres
  report keycloak "$KEYCLOAK_URL" ready_keycloak
  report opensearch "$OPENSEARCH_URL" ready_opensearch
  return "$failed"
}

load_env() {
  [ -f .env ] || die ".env fehlt, zuerst: scripts/dev/stack.sh init"
  set -a
  # shellcheck disable=SC1091
  . ./.env
  set +a
}

cmd_backend() {
  load_env
  export DB_PORT="$PG_PORT"
  # Gleicher Keycloak-Host wie beim Seed: Keycloak (start-dev) setzt den Issuer nach dem angefragten Host,
  # localhost und 127.0.0.1 ergeben verschiedene Issuer und damit 401.
  export OIDC_AUTH_SERVER_URL="${OIDC_AUTH_SERVER_URL:-$KEYCLOAK_URL/realms/indooro}"
  cd backend/indooro_server
  exec ./mvnw quarkus:dev
}

cmd_seed() {
  need_tool curl
  need_tool python3
  load_env
  if [ "$(http_code "$BACKEND_URL/q/health/live")" != "200" ]; then
    die "Backend antwortet nicht auf $BACKEND_URL. Zuerst in einem zweiten Terminal: scripts/dev/stack.sh backend"
  fi
  INDOORO_KEYCLOAK_URL="$KEYCLOAK_URL" \
  INDOORO_BACKEND_URL="$BACKEND_URL" \
  INDOORO_OPENSEARCH_URL="$OPENSEARCH_URL" \
  INDOORO_ADMIN_PASSWORD="${KC_DEMO_ADMIN_PASSWORD:-}" \
  INDOORO_CLIENT_SECRET="${KC_ADMIN_WEB_CLIENT_SECRET:-}" \
    python3 "$SEED_SCRIPT" || die "Seed fehlgeschlagen (Meldung siehe oben)."
}

cmd_down() {
  need_tool docker
  [ -f .env ] || die ".env fehlt, nichts zu stoppen."
  compose down
}

cmd_reset() {
  if [ "${1:-}" != "--yes" ]; then
    echo "reset loescht alle Daten des Projekts $PROJECT. Zur Bestaetigung: scripts/dev/stack.sh reset --yes" >&2
    exit 2
  fi
  need_tool docker
  [ -f .env ] || die ".env fehlt, nichts zu loeschen."
  compose down -v --remove-orphans
}

case "${1:-}" in
  init) cmd_init ;;
  up) cmd_up ;;
  status) cmd_status ;;
  backend) cmd_backend ;;
  seed) cmd_seed ;;
  down) cmd_down ;;
  reset) shift; cmd_reset "${1:-}" ;;
  *) usage >&2; exit 2 ;;
esac
