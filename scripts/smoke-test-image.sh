#!/usr/bin/env bash
set -euo pipefail

image="${1:?Usage: smoke-test-image.sh IMAGE}"
container=$(docker run --detach --publish 127.0.0.1::8000 --env DEEPSEEK_MOCK=true "$image")
trap 'docker rm --force "$container" >/dev/null' EXIT
address=$(docker port "$container" 8000/tcp)

for _ in {1..30}; do
  if curl --fail --silent --max-time 2 "http://$address/api/health" |
    jq -e '.status == "ok" and .services.optional.frontend_spa.status == "ok"'; then
    exit 0
  fi
  sleep 2
done

docker logs "$container"
exit 1
