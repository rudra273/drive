"""Lettering of the boards round the race track: names from this game only, no real brands.
Run: python3 worlds/build/circuit_boards.py   (needs Pillow) -> worlds/circuit/boards.png, 8 rows of 1024 x 128, one channel. circuit.py numbers the rows from the top."""
import os
from PIL import Image, ImageDraw, ImageFont
R = os.path.dirname(os.path.abspath(__file__)); f = ImageFont.truetype(os.path.join(R, "../../ui/fonts/BarlowCondensed-ExtraBoldItalic.ttf"), 200); im = Image.new("L", (1024, 1024), 0)
for i, s in enumerate(("DRIVE ODYSSEY", "APEX GP", "HILL LINE", "PALM BEACH", "GRAND PRIX", "LONG WAY", "GP SOFT TYRES", "RACE CONTROL")):
    b = f.getbbox(s); t = Image.new("L", (b[2] - b[0], b[3] - b[1]), 0); ImageDraw.Draw(t).text((-b[0], -b[1]), s, 255, f); w = min(int(t.width * 84 / t.height * 1.25), 930); im.paste(t.resize((w, 84), Image.LANCZOS), ((1024 - w) // 2, i * 128 + 22))
im.save(os.path.join(R, "../circuit/boards.png"))
