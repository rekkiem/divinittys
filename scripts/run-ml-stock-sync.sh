#!/usr/bin/env bash
# ============================================================
# DIVINITTYS — Sync stock/precio/status desde Mercado Libre
# Pensado para cron en el VPS (host), no dentro de la imagen app.
#
# Uso manual (recomendado tras git pull de cambios en scripts/):
#   bash scripts/run-ml-stock-sync.sh
#   # reconstruye importer por defecto
#
# Tras el primer build en el host, el cron puede saltar el rebuild:
#   ML_SYNC_SKIP_BUILD=1 bash scripts/run-ml-stock-sync.sh
#
# Crontab recomendado (cada 5 min; skip build para no recompilar):
#   */5 * * * * cd /opt/divinittys && ML_SYNC_SKIP_BUILD=1 bash scripts/run-ml-stock-sync.sh >> /var/log/divinittys-ml-sync.log 2>&1
#
# Tras pull de cambios en scripts/ o src/lib/mercadolibre/:
#   bash scripts/run-ml-stock-sync.sh   # sin SKIP → build importer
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

GIT_SHA="unknown"
if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  GIT_SHA=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
  GIT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)
else
  GIT_BRANCH=unknown
fi

echo "$LOG_PREFIX start host_git=${GIT_SHA} branch=${GIT_BRANCH}"

# La imagen tools (importer) COPIA scripts/ al build. Un git pull no actualiza
# el filesystem del contenedor: hay que rebuild. En cron estable se puede
# exportar ML_SYNC_SKIP_BUILD=1 para no pagar ~60s de build cada 5 min.
if [[ "${ML_SYNC_SKIP_BUILD:-0}" != "1" ]]; then
  echo "$LOG_PREFIX building importer (target tools) — set ML_SYNC_SKIP_BUILD=1 to skip"
  "${COMPOSE[@]}" --profile tools build importer
else
  echo "$LOG_PREFIX skip build (ML_SYNC_SKIP_BUILD=1) — asegurate de haber buildado tras el último pull de scripts/"
fi

echo "$LOG_PREFIX run sync ML_SYNC_GIT_SHA=${GIT_SHA}"
# --profile tools: servicio importer (target Dockerfile tools = scripts + tsx)
# --rm: no deja contenedor huérfano
# --no-deps: no reinicia postgres/redis solo por el sync
"${COMPOSE[@]}" --profile tools run --rm --no-deps \
  -e ML_SYNC_GIT_SHA="${GIT_SHA}" \
  -e ML_SYNC_GIT_BRANCH="${GIT_BRANCH}" \
  importer \
  npx tsx scripts/sync-ml-stock.ts
status=$?
echo "$LOG_PREFIX end status=$status host_git=${GIT_SHA}"
exit $status
