#!/usr/bin/env bash
# Prueft, dass alle Workflows denselben Container-Digest (barichello/godot-ci) nutzen.
# GitHub erlaubt in `container.image` keine Composite-Action; Variablen waeren eine Repo-Einstellung.
# Daher: Pflege an einer Stelle (EXPECTED unten) + diese Pruefung in der CI.
set -euo pipefail
cd "$(dirname "$0")/../.."
EXPECTED="barichello/godot-ci:4.4@sha256:595e61738f9119c7c0c30facb9fbc07920681c8eab7df5d5ccf3e08d04788510"
rc=0; n=0
for f in .github/workflows/*.yml; do
  while IFS= read -r line; do
    img="$(echo "$line" | sed -E 's/^[[:space:]]*image:[[:space:]]*//; s/[[:space:]]+#.*$//')"
    n=$((n+1))
    if [ "$img" != "$EXPECTED" ]; then echo "Abweichender Container in $f: $img"; rc=1; fi
  done < <(grep -E '^[[:space:]]*image:[[:space:]]*barichello/godot-ci' "$f" || true)
done
# Fremde Images auffangen.
if grep -En '^[[:space:]]*image:' .github/workflows/*.yml | grep -v 'barichello/godot-ci'; then echo "Unbekanntes Container-Image"; rc=1; fi
[ "$n" -gt 0 ] || { echo "Kein Container-Image gefunden"; exit 1; }
[ "$rc" -eq 0 ] && echo "OK: $n Workflow-Container nutzen $EXPECTED"
exit $rc
