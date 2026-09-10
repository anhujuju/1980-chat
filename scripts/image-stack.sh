#!/usr/bin/env bash

set -euo pipefail

ACTION="${1:-start}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
COMPOSE_FILE="$PROJECT_ROOT/docker-compose.image.yaml"
ENV_FILE="$PROJECT_ROOT/.env.image"
ENV_EXAMPLE="$PROJECT_ROOT/.env.image.example"

fail() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

random_hex() {
  local byte_length="$1"

  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex "$byte_length"
    return
  fi

  if command -v python3 >/dev/null 2>&1; then
    python3 -c "import secrets; print(secrets.token_hex($byte_length))"
    return
  fi

  fail 'Se necesita openssl o python3 para generar los secretos.'
}

replace_value() {
  local placeholder="$1"
  local value="$2"
  local temporary_file="${ENV_FILE}.tmp"

  sed "s|${placeholder}|${value}|g" "$ENV_FILE" > "$temporary_file"
  mv "$temporary_file" "$ENV_FILE"
}

initialize_environment() {
  if [[ -f "$ENV_FILE" ]]; then
    return
  fi

  cp "$ENV_EXAMPLE" "$ENV_FILE"
  replace_value 'CHANGE_ME_SECRET_KEY_BASE' "$(random_hex 64)"
  replace_value 'CHANGE_ME_ENCRYPTION_PRIMARY_KEY' "$(random_hex 32)"
  replace_value 'CHANGE_ME_ENCRYPTION_DETERMINISTIC_KEY' "$(random_hex 32)"
  replace_value 'CHANGE_ME_ENCRYPTION_SALT' "$(random_hex 32)"
  replace_value 'CHANGE_ME_POSTGRES_PASSWORD' "$(random_hex 24)"
  replace_value 'CHANGE_ME_REDIS_PASSWORD' "$(random_hex 24)"
  printf 'Se creo .env.image con secretos unicos para esta instalacion.\n'
}

configured_port() {
  local port

  if [[ -n "${CHATWOOT_PORT:-}" ]]; then
    printf '%s\n' "$CHATWOOT_PORT"
    return
  fi

  port="$(sed -n 's/^CHATWOOT_PORT=//p' "$ENV_FILE" | head -n 1)"
  port="${port%\"}"
  port="${port#\"}"
  port="${port%\'}"
  port="${port#\'}"
  printf '%s\n' "${port:-3000}"
}

command -v docker >/dev/null 2>&1 || fail 'Docker no esta instalado o no esta disponible en PATH.'
docker info >/dev/null 2>&1 || fail 'Docker Desktop no esta iniciado.'
docker compose version >/dev/null 2>&1 || fail 'Docker Compose v2 no esta disponible.'

initialize_environment
compose=(docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE")
from_source=false
if [[ "$ACTION" == build || "$ACTION" == start-source ]]; then
  from_source=true
  CHATWOOT_SOURCE_COMMIT="$(git -C "$PROJECT_ROOT" rev-parse HEAD)"
  export CHATWOOT_SOURCE_COMMIT
  compose+=(-f "$PROJECT_ROOT/docker-compose.source.yaml")
fi

case "$ACTION" in
  build)
    "${compose[@]}" build rails
    ;;
  pull)
    "${compose[@]}" pull
    ;;
  start|start-source)
    if $from_source; then
      "${compose[@]}" build rails
    else
      "${compose[@]}" pull
    fi
    "${compose[@]}" up -d --wait postgres redis
    local_options=()
    if $from_source; then local_options=(--pull never); fi
    "${compose[@]}" run --rm --no-deps "${local_options[@]}" rails bundle exec rails db:chatwoot_prepare
    "${compose[@]}" up -d --no-build "${local_options[@]}" rails sidekiq
    "${compose[@]}" ps
    printf 'Aplicacion disponible en http://localhost:%s/app/login\n' "$(configured_port)"
    ;;
  stop)
    "${compose[@]}" down
    ;;
  restart)
    "${compose[@]}" restart rails sidekiq
    ;;
  status)
    "${compose[@]}" ps
    ;;
  logs)
    "${compose[@]}" logs --tail 200 -f rails sidekiq
    ;;
  *)
    fail "Accion no valida: $ACTION. Usa build, start-source, start, pull, stop, restart, status o logs."
    ;;
esac
