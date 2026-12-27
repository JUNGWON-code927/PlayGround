#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

PORT="${PORT:-3000}"
OUT="$(pwd)/dist"
META="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}/deployment-output.json"

mkdir -p "$OUT"
cp -f index.html "$OUT/index.html"
mkdir -p "$(dirname "$META")"
printf '{"project":"%s","directory":"%s"}' "$(pwd)" "$OUT" > "$META"

exec python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$OUT"
