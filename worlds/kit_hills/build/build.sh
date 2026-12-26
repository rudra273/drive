#!/bin/bash
# Rebuilds the hill town kit. build.sh = everything, build.sh mesh = without the texture sheet. Needs system python3 with Pillow and .tools/blender.
set -e
cd "$(dirname "$0")"; ROOT="$(cd ../../.. && pwd)"; PY="$(ls "$ROOT"/.tools/blender/Blender.app/Contents/Resources/*/python/bin/python3.* | head -1)"; export PYTHONDONTWRITEBYTECODE=1
mkdir -p raw ../tex ../mesh
if [ "$1" != "mesh" ]; then python3 atlas.py; fi
"$PY" kit.py
if [ "$1" != "mesh" ]; then HEAVY_MAX=400 "$ROOT/tools/heavy.sh" godot --headless --import | grep -iE "error.*kit_hills" || true; fi
HEAVY_MAX=120 "$ROOT/tools/heavy.sh" godot --headless -s res://worlds/kit_hills/build/bake.gd
