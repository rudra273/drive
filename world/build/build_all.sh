#!/bin/bash
# Rebuild the whole world offline. usage: world/build/build_all.sh [track terrain roadmesh scatter maps export_small veg tex sky bake import]
cd "$(dirname "$0")/../.."; set -e
A=("$@"); [ $# = 0 ] && A=(track terrain roadmesh scatter maps export_small veg tex sky bake import)
for s in "${A[@]}"; do case $s in
 bake) tools/heavy.sh godot --headless -s res://world/build/bake.gd 2>&1 | grep -v "^$" | tail -9;;
 import) python3 world/build/imports.py; tools/heavy.sh godot --headless --import 2>&1 | grep -iE "error" | head || true;;
 *) tools/heavy.sh blender --python-exit-code 1 -P world/build/$s.py -- "${TMPDIR:-/tmp}/apex_$s.png" 2>&1 | grep -vE "^Blender|^$|Deprec|use_nodes|Saved" ;; esac; done
