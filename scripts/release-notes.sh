#!/usr/bin/env bash
set -euo pipefail

version="${GITHUB_REF_NAME#v}"
prerelease=false
if [[ "$version" == 0.* || "$version" == *-* ]]; then
  prerelease=true
fi
printf 'prerelease=%s\n' "$prerelease" >> "$GITHUB_OUTPUT"

python3 - "$version" <<'PY' > release_notes.md
import pathlib
import re
import sys

version = sys.argv[1]
changelog = pathlib.Path("CHANGELOG.md").read_text(encoding="utf-8")
notes = re.search(rf"^## \[{re.escape(version)}\][^\n]*\n(.*?)(?=^## \[|\Z)", changelog, re.M | re.S)
print(notes.group(1).strip() if notes else f"Release v{version}.")
print()
print("---")
print(f"**Docker Image:** `ghcr.io/bokk3/chamfer:{version}` (or `ghcr.io/bokk3/chamfer:latest`)")
PY
