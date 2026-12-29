"""Lettering of the Formula GP car: names on the body (all places from this game, no real brands) and the ring on the tyre wall.
Run: python3 formula/src/make_tex.py   (needs Pillow) -> formula/tex_decals.png, 1024 x 512, one channel."""
import os
from PIL import Image, ImageDraw, ImageFont
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
F = os.path.join(ROOT, "ui/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
im = Image.new("L", (1024, 512), 0); d = ImageDraw.Draw(im)
def word(s, x, y, w, h, pad=12):
    """fills the cell, keeping a black edge so the smaller sizes do not bleed into each other"""
    f = ImageFont.truetype(F, 200); b = f.getbbox(s); t = Image.new("L", (b[2] - b[0], b[3] - b[1]), 0)
    ImageDraw.Draw(t).text((-b[0], -b[1]), s, 255, f); im.paste(t.resize((w - 2 * pad, h - 2 * pad), Image.LANCZOS), (x + pad, y + pad))
word("ODYSSEY", 0, 0, 512, 128); word("APEX GP", 512, 0, 512, 128)
word("HILL LINE", 0, 128, 512, 128); word("PALM BEACH", 512, 128, 512, 128)
word("FORMULA GP", 0, 256, 512, 128); word("LONG WAY", 512, 256, 512, 128)
# half the tyre wall, repeated twice round: two words and the coloured bars between them; row 384..512, rim at the bottom
word("ODYSSEY", 60, 408, 300, 84, 0); word("GP SOFT", 620, 408, 240, 84, 0)
for a, b in ((400, 580), (900, 1024), (0, 20)): d.rectangle((a, 436, b, 464), fill=255)
im.save(os.path.join(ROOT, "formula/tex_decals.png")); print("tex_decals.png")
