#!/usr/bin/env bash
set -euo pipefail

image="${1:?Usage: smoke-test-image.sh IMAGE}"
container=$(docker run --detach --read-only \
  --tmpfs /tmp:rw,nosuid,nodev,size=128m \
  --tmpfs /app/data:rw,nosuid,nodev,size=256m,mode=1777 \
  --publish 127.0.0.1::8000 --env DEEPSEEK_MOCK=true "$image")
cleanup() {
  local status=$?
  if (( status != 0 )); then docker logs "$container"; fi
  docker rm --force "$container" >/dev/null
}
trap cleanup EXIT
address=$(docker port "$container" 8000/tcp)
base="http://$address"

healthy=false
for _ in {1..30}; do
  if curl --fail --silent --max-time 2 "$base/api/health" |
    jq -e --arg version "${CHAMFER_EXPECTED_VERSION:-}" \
      '.status == "ok" and .services.optional.frontend_spa.status == "ok" and ($version == "" or .version == $version)' >/dev/null; then
    healthy=true
    break
  fi
  sleep 2
done
if [[ "$healthy" != true ]]; then
  echo 'Chamfer did not become healthy.' >&2
  exit 1
fi

job_id=$(curl --fail --silent --show-error --max-time 10 "$base/api/jobs/blank" \
  --header 'Content-Type: application/json' --data '{"length_x":50,"width_y":40,"thickness_z":10}' | jq -er .job_id)
for _ in {1..60}; do
  job=$(curl --fail --silent --show-error --max-time 5 "$base/api/jobs/$job_id")
  case "$(jq -er .status <<< "$job")" in
    ready)
      curl --fail --silent --show-error --max-time 10 "$base/api/jobs/$job_id/artifacts/model.step" |
        awk '/ISO-10303-21/ { found = 1 } END { exit !found }'
      echo 'Chamfer started with a read-only filesystem and exported a native STEP model.'
      exit 0 ;;
    failed|cancelled)
      jq . <<< "$job"
      exit 1 ;;
  esac
  sleep 2
done
echo 'The CAD smoke job did not finish.' >&2
exit 1
