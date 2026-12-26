#!/bin/bash
# Rebuilds the forest kit: kit.py -> raw/ -> bake.gd -> mesh/*.res. It uses the nature kit's texture sheet (village.tres).
set -e
cd "$(dirname "$0")"; ROOT="$(cd ../../.. && pwd)"; PY="$(ls "$ROOT"/.tools/blender/Blender.app/Contents/Resources/*/python/bin/python3.* | head -1)"; export PYTHONDONTWRITEBYTECODE=1
mkdir -p raw ../mesh
"$PY" kit.py
HEAVY_MAX=120 "$ROOT/tools/heavy.sh" godot --headless -s res://worlds/kit_forest/build/bake.gd
