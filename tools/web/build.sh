#!/usr/bin/env bash
# Web-Export nach build/ (Release) oder build-debug/ (Debug, mit ?nettest-Hook fuer tools/net/browser_e2e.mjs).
# Aufruf: tools/web/build.sh [release|debug]     Godot: $GODOT (Standard: godot, lokal ~/tools/godot/godot)
# Schreibt game/build_id.txt (Git-Hash, gitignored) und kopiert das OG-Bild neben den Export.
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
MODE="${1:-release}"
OUT=build; FLAG=--export-release
if [ "$MODE" = debug ]; then OUT=build-debug; FLAG=--export-debug; fi
mkdir -p "$OUT"
printf '%s' "${GITHUB_SHA:-$(git rev-parse HEAD 2>/dev/null || echo dev)}" | cut -c1-8 > game/build_id.txt
( cd game && "$GODOT" --headless --import || true )
( cd game && "$GODOT" --headless "$FLAG" Web "../$OUT/index.html" )
cp game/web/og.png "$OUT/og.png"
test -s "$OUT/index.pck" && test -s "$OUT/index.wasm"
ls -l "$OUT"
