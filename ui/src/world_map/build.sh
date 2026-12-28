#!/bin/bash
# Draws the land of the world picker: ui/art/world_map.png and ui/art/world_map_border.png.
set -e; cd "$(dirname "$0")/../../.."; export OUT="${TMPDIR:-/tmp}"
"$(ls -d .tools/blender/Blender.app/Contents/Resources/*/python/bin/python3.* | head -1)" ui/src/world_map/land.py   # numpy comes with Blender's Python
python3 -c "
from PIL import Image; import os; o = os.environ['OUT']
Image.frombytes('RGB', (2400, 1080), open(o + '/land.raw', 'rb').read()).save('ui/art/world_map.png', optimize=True)
Image.frombytes('L', (1200, 1350), open(o + '/border.raw', 'rb').read()).save('ui/art/world_map_border.png', optimize=True)"
rm -f "$OUT/land.raw" "$OUT/border.raw"
