#!/usr/bin/env bash
set -euo pipefail

image="${IMAGE:?Missing container image}"
digest="${IMAGE_DIGEST:?Missing verified digest}"
version="${RELEASE_VERSION:?Missing release version}"
[[ "$digest" =~ ^sha256:[a-f0-9]{64}$ ]]
[[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]

inspect_digest() {
  docker buildx imagetools inspect "$1" --format '{{json .Manifest}}' | jq -er .digest
}

version_ref="$image:$version"
latest_ref="$image:latest"
if existing=$(inspect_digest "$version_ref" 2>&1); then
  if [[ "$existing" != "$digest" ]]; then
    echo "$version_ref already points to $existing." >&2
    exit 1
  fi
elif [[ "$existing" != *"not found"* && "$existing" != *"manifest unknown"* ]]; then
  printf '%s\n' "$existing" >&2
  exit 1
else
  docker buildx imagetools create --prefer-index=false --tag "$version_ref" "$image@$digest"
  [[ "$(inspect_digest "$version_ref")" == "$digest" ]]
fi

# Expose latest only after the immutable version resolves to the attested digest.
docker buildx imagetools create --prefer-index=false --tag "$latest_ref" "$image@$digest"
[[ "$(inspect_digest "$latest_ref")" == "$digest" ]]
