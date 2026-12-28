#!/bin/bash
# Rebuilds the forest conifers. Needs the scans fir_sapling_medium, fir_tree_01 and pine_tree_01 (Poly Haven, CC0) in $TREE_SRC, by default ../drive_cinematic/models/ph.
set -e
cd "$(dirname "$0")/../../.."; mkdir -p worlds/kit_trees/build/raw worlds/kit_trees/tex
HEAVY_MAX=170 tools/heavy.sh blender -P worlds/kit_trees/build/trees.py 2>&1 | grep -vE "Saved:|Deprec|use_nodes|^$"
HEAVY_MAX=60 tools/heavy.sh godot --headless -s res://worlds/kit_trees/build/bake.gd 2>&1 | grep -E "mesh/|ERROR"
python3 -c "import sys; sys.dont_write_bytecode = True; sys.path.insert(0, 'worlds/build'); import imports; [imports.preset('kit_trees/tex/' + n) for n in ('trees', 'imp', 'imp_n')]"
HEAVY_MAX=100 tools/heavy.sh godot --headless --import 2>&1 | grep -iE "error" || true
