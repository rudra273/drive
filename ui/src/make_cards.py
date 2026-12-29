"""Crops the pictures of the menu cards and darkens them where the text stands.
python3 ui/src/make_cards.py <dir of tests/card_shots.gd> <dir with city.png (menu view without buttons)>"""
import sys
from PIL import Image
shots, extra = sys.argv[1], sys.argv[2]

def card(src, box, size, name, dark):
    im = Image.open(src).convert("RGB"); W, H = im.size
    cx, cy, w = box[0] * W, box[1] * H, box[2] * W; h = w * size[1] / size[0]
    im = im.crop([round(cx - w / 2), round(cy - h / 2), round(cx + w / 2), round(cy + h / 2)]).resize(size, 3)
    shade = Image.new("L", (1, size[1]))
    for y in range(size[1]):
        t = max(0.0, (y / size[1] - 0.38) / 0.62)
        shade.putpixel((0, y), int(255 * dark * t ** 1.1))
    im.paste(Image.new("RGB", size, (8, 12, 14)), (0, 0), shade.resize(size)); im.save("ui/cards/%s.jpg" % name, quality=88)

M, R = (640, 336), (336, 202)
card(shots + "/mode_free.png", (.50, .52, .66), M, "free", .88)
card("store/screenshots/2_desert_race.png", (.545, .47, .46), M, "race", .88)
card(extra, (.61, .44, .56), M, "trial", .88)
card(shots + "/mode_journeys.png", (.50, .53, .74), M, "journeys", .88)
card(shots + "/ride_car_f.png", (.53, .60, .66), R, "car", .8)
card(shots + "/ride_buggy_f.png", (.53, .53, .62), R, "buggy", .8)
card(shots + "/ride_bike_f.png", (.52, .47, .52), R, "bike", .8)
card(shots + "/ride_bus_f.png", (.53, .54, .46), R, "bus", .8)
card(shots + "/ride_formula_f.png", (.52, .58, .66), R, "formula", .8)
J = (768, 336)
card(shots + "/mode_journeys.png", (.50, .56, .80), J, "journey_hill_line", .85)
card("store/screenshots/4_forest_bike.png", (.51, .47, .50), J, "journey_viewpoints", .85)
card("store/screenshots/7_desert_buggy.png", (.49, .50, .50), J, "journey_long_way", .85)
card(shots + "/ride_formula_f.png", (.50, .55, .74), J, "journey_race_day", .85)
