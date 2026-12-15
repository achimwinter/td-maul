#!/usr/bin/env bash
# Spielstart-Smoke je Modus (ADR-0019): startet die Main-Szene headless im Solo-Modus des Modus, laesst die Sim
# kurz laufen und schlaegt bei SCRIPT ERROR fehl. Aufruf (aus game/): ../tools/ci/mode_smoke.sh maul|versus|rogue|hero_lines
# Godot: $GODOT (Standard: godot).
set -uo pipefail
MODE="${1:?Modus (maul|versus|rogue|hero_lines)}"
[[ "$MODE" =~ ^(maul|versus|rogue|hero_lines)$ ]] || { echo "Ungueltiger Modus: $MODE"; exit 2; }
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"
timeout 120 "$GODOT" --headless --path . --quit-after 400 -- --solo --mode="$MODE" 2>&1 | tee "$LOG"
RC=${PIPESTATUS[0]}
if [ "$RC" -ne 0 ]; then echo "Smoke $MODE: Godot-Exitcode $RC"; rm -f "$LOG"; exit 1; fi
if grep -q 'SCRIPT ERROR' "$LOG"; then echo "Smoke $MODE: Skriptfehler"; rm -f "$LOG"; exit 1; fi
echo "Smoke $MODE: ok"
rm -f "$LOG"
