"""Builds the store icon, launcher icons and store banner from renders of the game (icon: tests/hero_shots.gd, desert, camera i).
usage: python3 tools/make_art.py <icon render 1024x1024> <icon brightness, e.g. 1.38> [banner render 2048x1000 [its brightness] [file name]]"""
import sys, os
from PIL import Image, ImageDraw, ImageEnhance, ImageFont, ImageFilter
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
def pop(im, sat, con): return ImageEnhance.Contrast(ImageEnhance.Color(im).enhance(sat)).enhance(con)
art = ImageEnhance.Brightness(pop(Image.open(sys.argv[1]).convert('RGB'), 1.3, 1.12)).enhance(float(sys.argv[2]))
L = Image.LANCZOS
# launchers mask the adaptive icon down to about its middle two thirds
art.resize((432, 432), L).save('ui/icon/adaptive_bg_432.png')
Image.new('RGBA', (432, 432), (0, 0, 0, 0)).save('ui/icon/adaptive_fg_432.png')
m = round(1024 * 66 / 432); mid = art.crop((m, m, 1024 - m, 1024 - m))
mid.resize((512, 512), L).save('store/icon_512.png')
mask = Image.new('L', (768, 768), 0); ImageDraw.Draw(mask).rounded_rectangle((0, 0, 767, 767), 160, fill=255)
r = mid.resize((192, 192), L).convert('RGBA'); r.putalpha(mask.resize((192, 192), L)); r.save('ui/icon/icon_192.png')
if len(sys.argv) < 4: sys.exit()
b = ImageEnhance.Brightness(pop(Image.open(sys.argv[3]).convert('RGB'), 1.12, 1.05)).enhance(float((sys.argv + ['1'] * 2)[4]))
W, H = b.size
shade = Image.new('L', (W, 1)); shade.putdata([int(150 * max(0, 1 - x / (W * .55)) ** 1.2) for x in range(W)])
b.paste(Image.new('RGB', b.size, (8, 20, 28)), (0, 0), shade.resize(b.size))
F = '/System/Library/Fonts/Avenir Next Condensed.ttc'
idx = next(i for i in range(20) if ImageFont.truetype(F, 10, index=i).getname()[1] == 'Heavy')
def word(t, size, xy, col):
    f = ImageFont.truetype(F, size, index=idx); lay = Image.new('L', b.size, 0); d = ImageDraw.Draw(lay); x = xy[0]
    for ch in t: d.text((x, xy[1]), ch, font=f, fill=255); x += f.getlength(ch) + size * .035
    b.paste((4, 14, 20), (0, 0), lay.filter(ImageFilter.GaussianBlur(14)).point(lambda v: v // 2)); b.paste(col, (0, 0), lay); return x
print('text ends at', word('DRIVE', 190, (110, 90), (246, 247, 245)), word('ODYSSEY', 190, (110, 260), (255, 194, 26)), 'of', W)
b.resize((1024, 500), L).save('store/' + (sys.argv[5] if len(sys.argv) > 5 else 'feature_graphic_1024x500.png'))
