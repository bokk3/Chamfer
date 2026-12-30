#!/usr/bin/env bash
set -euo pipefail

remote_main=$(git ls-remote --heads origin main | cut -f1)
if [[ "$remote_main" != "$(git rev-parse HEAD)" ]]; then
  echo 'Dispatch the release from the current main commit.' >&2
  exit 1
fi
if [[ "${1:-}" == '--head-only' ]]; then
  exit 0
fi

version="${RELEASE_VERSION:?Missing release version}"
image="${IMAGE:?Missing container image}"
if [[ ! "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  echo "Expected a stable version, received $version." >&2
  exit 1
fi

existing_tag=$(git ls-remote --tags origin "refs/tags/v$version")
if [[ -n "$existing_tag" ]]; then
  echo "Git tag v$version already exists. Review the existing release." >&2
  exit 1
fi

# GHCR releases are public. Treat lookup failures other than a missing manifest as errors.
if result=$(docker buildx imagetools inspect "${image,,}:$version" 2>&1); then
  echo "Image $image:$version already exists. Use its digest for recovery." >&2
  exit 1
fi
if [[ "$result" != *"not found"* && "$result" != *"manifest unknown"* ]]; then
  printf '%s\n' "$result" >&2
  exit 1
fi
