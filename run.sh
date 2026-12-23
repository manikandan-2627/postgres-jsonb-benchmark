#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1

ROWS="${ROWS:-1000000}"
CHUNK=$((ROWS / 4))
OUT="${OUT:-results/run}"
PG_IMAGE="${PG_IMAGE:-postgres:18}"
SHARED_BUFFERS="${SHARED_BUFFERS:-4GB}"
CACHE="${EFFECTIVE_CACHE_SIZE:-12GB}"
NAME=jsonb-bench-run
SQL_DIR="$(cd "$(dirname "$0")/sql" && (pwd -W 2>/dev/null || pwd))"

mkdir -p "$OUT"
docker rm -f "$NAME" >/dev/null 2>&1 || true
docker run -d --name "$NAME" --shm-size=2g \
  -e POSTGRES_PASSWORD=bench \
  -v "$SQL_DIR:/bench:ro" \
  "$PG_IMAGE" \
  -c shared_buffers="$SHARED_BUFFERS" \
  -c effective_cache_size="$CACHE" \
  -c maintenance_work_mem=1GB \
  -c max_wal_size=4GB \
  -c checkpoint_timeout=30min >/dev/null

until docker exec "$NAME" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; do sleep 2; done

psql() { docker exec -i "$NAME" psql -U postgres -X -v ON_ERROR_STOP=1 "$@"; }

{
  echo "rows requested: $ROWS"
  echo "cpus: $(nproc 2>/dev/null || echo unknown)"
  free -h 2>/dev/null || true
  psql -Atc "SELECT version()"
  psql -Atc "SELECT name || ' = ' || setting || coalesce(unit, '') FROM pg_settings WHERE name IN ('shared_buffers','work_mem','effective_cache_size','maintenance_work_mem','max_parallel_workers_per_gather','jit') ORDER BY 1"
} | tee "$OUT/env.txt"

echo "== setup ($ROWS rows)"
psql -v chunk="$CHUNK" -f /bench/01_setup.sql | tee "$OUT/01_setup.txt"
echo "== read run 1"
psql -f /bench/02_bench.sql | tee "$OUT/02_read_run1.txt"
echo "== read run 2"
psql -f /bench/02_bench.sql | tee "$OUT/02_read_run2.txt"
echo "== explain"
psql -f /bench/03_explain.sql | tee "$OUT/03_explain.txt"
echo "== create statistics"
psql -f /bench/04_create_statistics.sql | tee "$OUT/04_create_statistics.txt"
echo "== write"
psql -f /bench/05_write.sql | tee "$OUT/05_write.txt"

docker rm -f "$NAME" >/dev/null
echo "done: results in $OUT"
