"""Import presets for a world's textures. python3 worlds/build/imports.py <id>"""
import os, sys
W = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def preset(rel, hq=False, mip=True, mode=2, normal=0):
    p = os.path.join(W, rel + ".png"); q = p + ".import"
    if not os.path.exists(p): return
    s = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://worlds/%s.png"\n\n[params]\n\ncompress/mode=%d\ncompress/high_quality=%s\ncompress/normal_map=%d\nmipmaps/generate=%s\ndetect_3d/compress_to=0\nprocess/fix_alpha_border=false\nroughness/mode=1\n' % (rel, mode, str(hq).lower(), normal, str(mip).lower())
    old = open(q).read() if os.path.exists(q) else ""
    if not all(l in old for l in s.split("[params]")[1].splitlines() if l): open(q, "w").write(s); print("preset", rel)
if __name__ == "__main__":
    i = sys.argv[1]
    preset(i + "/macro"); preset(i + "/control", hq=True, mip=False); preset(i + "/light", hq=True, mip=False); preset(i + "/pools", mip=False); preset(i + "/water", mode=0, mip=False); preset(i + "/reflect", hq=True); preset(i + "/boards")
    for n in ("signs",): preset("shared/" + n)
