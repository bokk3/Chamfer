#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

status=0
git grep -nIF -e $'\xe2\x80\x94' -- || status=$?
case "$status" in
  0)
    echo "Remove em dashes (Unicode U+2014) from the files listed above." >&2
    exit 1
    ;;
  1) exit 0 ;;
  *) exit "$status" ;;
esac
