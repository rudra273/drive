#!/bin/bash
# Rebuilds the nature kit. build.sh = everything, build.sh mesh = only buildings, props, kit.json and the bake.
# Needs system python3 with Pillow and .tools/blender. Heavy steps go through tools/heavy.sh.
set -e
cd "$(dirname "$0")"; ROOT="$(cd ../../.. && pwd)"; PY="$(ls "$ROOT"/.tools/blender/Blender.app/Contents/Resources/*/python/bin/python3.* | head -1)"; export PYTHONDONTWRITEBYTECODE=1
mkdir -p raw ../tex ../mesh
if [ "$1" != "mesh" ]; then python3 prep.py; "$PY" atlas.py; HEAVY_MAX=280 "$ROOT/tools/heavy.sh" blender -P "$PWD/veg.py" | grep -E "Error|Traceback|line|done" || true; python3 imports.py; fi
"$PY" kit.py
if [ "$1" != "mesh" ]; then HEAVY_MAX=400 "$ROOT/tools/heavy.sh" godot --headless --import | grep -iE "error.*kit_nature" || true; fi
HEAVY_MAX=120 "$ROOT/tools/heavy.sh" godot --headless -s res://worlds/kit_nature/build/bake.gd
