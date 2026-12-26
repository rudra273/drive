#!/bin/bash
# Rebuild one open world. usage: worlds/build/build.sh <id> [gen bake import]
cd "$(dirname "$0")/../.."; set -e -o pipefail
ID="$1"; shift; A=("$@"); [ ${#A[@]} = 0 ] && A=(gen bake import)
PY=$(ls -d .tools/blender/Blender.app/Contents/Resources/*/python/bin/python3.* | head -1)   # numpy comes with Blender's Python
for s in "${A[@]}"; do case $s in
 gen) nice -n 5 "$PY" "worlds/build/$ID.py" "${TMPDIR:-/tmp}";;
 bake) HEAVY_MAX=90 tools/heavy.sh godot --headless -s res://worlds/build/bake.gd -- "$ID" 2>&1 | grep -vE "^$|^Godot";;
 import) python3 worlds/build/imports.py "$ID"; HEAVY_MAX=200 tools/heavy.sh godot --headless --import 2>&1 | grep -iE "error" | head || true
  # A picture read while another job writes it is marked invalid and then silently never loads.
  BAD=$(grep -rl "valid=false" worlds --include="*.import" || true); [ -z "$BAD" ] || { echo "FAILED IMPORTS: $BAD (remove the valid=false line and import again)"; exit 1; };;
 *) echo "unknown step $s"; exit 2;; esac; done
