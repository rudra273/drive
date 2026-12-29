#!/bin/bash
# Rebuilds the cars, bikes and people that move: game/traffic/traffic.res
cd "$(dirname "$0")/../.."; set -e -o pipefail
PY=$(ls -d .tools/blender/Blender.app/Contents/Resources/*/python/bin/python3.* | head -1)
"$PY" worlds/build/traffic.py
HEAVY_MAX=60 tools/heavy.sh godot --headless -s res://worlds/build/bake_traffic.gd 2>&1 | grep -vE "^$|^Godot"
