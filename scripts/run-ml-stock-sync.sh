#!/usr/bin/env bash
# ============================================================
# DIVINITTYS — Sync stock/precio/status desde Mercado Libre
# Pensado para cron en el VPS (host), no dentro de la imagen app.
#
# Uso manual:
#   bash scripts/run-ml-stock-sync.sh
#
# Crontab recomendado (cada 5 min, como root o usuario con docker):
#   */5 * * * * cd /opt/divinittys && bash scripts/run-ml-stock-sync.sh >> /var/log/divinittys-ml-sync.log 2>&1
#
# Requisitos:
#   - docker compose prod + .env.production
#   - .oauth/ml-tokens.json presente y escribible (refresh de token)
#   - ML_CLIENT_ID / ML_CLIENT_SECRET en .env.production
# ============================================================
set -euo pipefail

APP_DIR="${APP_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
COMPOSE_FILE="${COMPOSE_FILE:-docker-compose.prod.yml}"
ENV_FILE="${ENV_FILE:-.env.production}"
LOG_PREFIX="[ml-stock-sync $(date -u +%Y-%m-%dT%H:%M:%SZ)]"

cd "$APP_DIR"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "$LOG_PREFIX ERROR: falta $ENV_FILE" >&2
  exit 1
fi

if [[ ! -f .oauth/ml-tokens.json ]]; then
  echo "$LOG_PREFIX ERROR: falta .oauth/ml-tokens.json" >&2
  exit 1
fi

COMPOSE=(docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE")

echo "$LOG_PREFIX start"
# --profile tools: servicio importer (target Dockerfile tools = scripts + tsx)
# --rm: no deja contenedor huérfano
# --no-deps: no reinicia postgres/redis solo por el sync
"${COMPOSE[@]}" --profile tools run --rm --no-deps importer \
  npx tsx scripts/sync-ml-stock.ts
status=$?
echo "$LOG_PREFIX end status=$status"
exit $status
