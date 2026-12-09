#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
container_name="vetdosis-catalog-$$"
docker run -d --name "$container_name" --network none \
  -e POSTGRES_HOST_AUTH_METHOD=trust \
  -e POSTGRES_DB=catalog_snapshot_test \
  -v "$PWD:/work:ro" \
  postgres:16-alpine >/dev/null
trap 'docker rm -f "$container_name" >/dev/null' EXIT
ready=false
for attempt in {1..30}; do
  if docker exec "$container_name" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; then
    ready=true
    break
  fi
  sleep 1
done
if [ "$ready" != true ]; then
  echo 'PostgreSQL startup failed'
  exit 1
fi
docker exec "$container_name" psql -U postgres -d catalog_snapshot_test \
  -v ON_ERROR_STOP=1 -f /work/supabase/tests/18A_catalog_snapshot_rpc_test.sql
echo 'Catalog snapshot RPC test passed.'
