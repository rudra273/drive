#!/bin/bash
# Rebuilds the city kit: art, atlas, meshes, kit.json. Needs system python3 with Pillow and .tools/blender (numpy).
set -e
cd "$(dirname "$0")"; ROOT="$(cd ../../.. && pwd)"; PY="$(ls "$ROOT"/.tools/blender/Blender.app/Contents/Resources/*/python/bin/python3.* | head -1)"
mkdir -p raw ../tex ../mesh
if [ "$1" != "mesh" ]; then python3 signs.py; "$PY" atlas.py; python3 imports.py; fi
"$PY" kit.py
if [ "$1" != "mesh" ]; then HEAVY_MAX=400 "$ROOT/tools/heavy.sh" godot --headless --import; fi
HEAVY_MAX=120 "$ROOT/tools/heavy.sh" godot --headless -s res://worlds/kit_city/build/bake.gd
