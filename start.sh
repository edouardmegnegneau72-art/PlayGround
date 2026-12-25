#!/usr/bin/env bash
set -euo pipefail

cd "$(/usr/bin/dirname "$0")"
PROJECT_DIR="$PWD"
PORT="${PORT:-3000}"
DIST_DIR="$PROJECT_DIR/dist"

mkdir -p "$PROJECT_DIR"
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"
cp -a public/. "$DIST_DIR/"

META_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
mkdir -p "$META_DIR"
printf '{"project":"%s","directory":"%s"}\n' "$PROJECT_DIR" "$DIST_DIR" > "$META_DIR/deployment-output.json"

printf 'Built static app: %s\n' "$DIST_DIR"
printf 'Serving on http://127.0.0.1:%s\n' "$PORT"
exec python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$DIST_DIR"
