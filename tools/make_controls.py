"""Draws the on-screen controls (leather wheel, metal pedals, buttons) into one sheet: ui/art/controls.png,
and prints the table of regions for ui/touch_controls.gd. Needs Google Chrome and Pillow.
usage: python3 tools/make_controls.py"""
import math, os, subprocess, tempfile
from PIL import Image
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
S, WIDTH, PAD, Y = 1.5, 1280, 24, '#ffc21a'
F = "font-family=\"'Avenir Next Condensed','DIN Condensed',sans-serif\""
DEFS = '''<defs>
<radialGradient id="leather" cx=".5" cy=".5" r=".5"><stop offset=".74" stop-color="#0b0c0e"/><stop offset=".83" stop-color="#3b3e43"/><stop offset=".90" stop-color="#24262a"/><stop offset="1" stop-color="#050506"/></radialGradient>
<linearGradient id="alu" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#e9edf0"/><stop offset=".45" stop-color="#9aa2a8"/><stop offset=".55" stop-color="#7b838a"/><stop offset="1" stop-color="#cfd5d9"/></linearGradient>
<linearGradient id="brush" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f1f4f6"/><stop offset=".3" stop-color="#a7afb5"/><stop offset=".5" stop-color="#d8dde0"/><stop offset=".75" stop-color="#848c93"/><stop offset="1" stop-color="#b9c0c5"/></linearGradient>
<radialGradient id="hub" cx=".4" cy=".3" r=".8"><stop offset="0" stop-color="#4b5157"/><stop offset="1" stop-color="#0d0f11"/></radialGradient>
<radialGradient id="stud" cx=".38" cy=".32" r=".75"><stop offset="0" stop-color="#5a6167"/><stop offset=".5" stop-color="#1c2023"/><stop offset="1" stop-color="#08090a"/></radialGradient>
<radialGradient id="gas_on" cx=".38" cy=".32" r=".75"><stop offset="0" stop-color="#d9ffe8"/><stop offset=".5" stop-color="#3ddc84"/><stop offset="1" stop-color="#12793f"/></radialGradient>
<radialGradient id="brake_on" cx=".38" cy=".32" r=".75"><stop offset="0" stop-color="#ffe3df"/><stop offset=".5" stop-color="#ff5245"/><stop offset="1" stop-color="#8f1a12"/></radialGradient>
<pattern id="perf" width="7" height="7" patternUnits="userSpaceOnUse"><circle cx="2" cy="2" r="1.1" fill="#000"/><circle cx="5.5" cy="5.5" r="1.1" fill="#000"/></pattern>
<filter id="sh" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="4" stdDeviation="6" flood-color="#000" flood-opacity=".6"/></filter>
<filter id="even" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="0" stdDeviation="7" flood-color="#000" flood-opacity=".6"/></filter>
<filter id="glow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="6"/></filter></defs>'''

def pt(cx, cy, r, a):
    a = math.radians(a - 90); return cx + r * math.cos(a), cy + r * math.sin(a)
def arc(cx, cy, r, a, b, col, w, more=''):
    x, y = pt(cx, cy, r, a); u, v = pt(cx, cy, r, b)
    return f'<path d="M{x:.1f} {y:.1f}A{r} {r} 0 {int(abs(b - a) > 180)} 1 {u:.1f} {v:.1f}" fill="none" stroke="{col}" stroke-width="{w}" {more}/>'
def text(x, y, s, t, fill): return f'<text x="{x}" y="{y}" font-size="{s}" fill="{fill}" font-weight="800" text-anchor="middle" {F}>{t}</text>'

def wheel():
    r = 168; cx = cy = r
    rim = (f'<path fill-rule="evenodd" d="M{cx-100} {cy+134}A{r} {r} 0 1 1 {cx+100} {cy+134}Q{cx} {cy+150} {cx-100} {cy+134}Z'
           f'M{cx-76} {cy+104}Q{cx} {cy+116} {cx+76} {cy+104}A{r-39} {r-39} 0 1 0 {cx-76} {cy+104}Z" fill="url(#leather)" stroke="#000" stroke-width="1.5"/>')
    o = (f'<g filter="url(#even)"><path d="M{cx-134} {cy-16}L{cx-44} {cy-34}H{cx+44}L{cx+134} {cy-16}V{cy+16}L{cx+46} {cy+34}L{cx+20} {cy+112}H{cx-20}L{cx-46} {cy+34}L{cx-134} {cy+16}Z" '
         f'fill="url(#alu)" stroke="#33383d" stroke-width="2"/><path d="M{cx-9} {cy+50}h18l-5 46h-8z" fill="#22272b"/>{rim}</g>')
    for a, b in ((62, 112), (248, 298)): o += arc(cx, cy, r - 19, a, b, 'url(#perf)', 32)
    o += arc(cx, cy, r - 35, -138, 138, '#c9ced2', 1.6, 'stroke-dasharray="6 5" opacity=".75"')
    o += arc(cx, cy, r - 19, -5, 5, Y, 38) + arc(cx, cy, r - 9, -58, -14, '#fff', 5, 'opacity=".16" stroke-linecap="round"')
    return 2 * r, 2 * r, o + (f'<circle cx="{cx}" cy="{cy}" r="46" fill="url(#hub)" stroke="url(#alu)" stroke-width="4"/>'
        f'<path d="M{cx-23} {cy+13}L{cx-8} {cy-15}H{cx+23}L{cx+8} {cy+13}Z" fill="{Y}"/><path d="M{cx-9} {cy+5}l6-12h11l-6 12z" fill="#121518"/>')

def pedal_path(w, h, t, g):
    r = 20 - g * .6
    return (f'M{g+r} {g}H{w-g-r}Q{w-g} {g} {w-g-.5} {g+r}L{w-t-g} {h-g-r}Q{w-t-g} {h-g} {w-t-g-r} {h-g}H{t+g+r}'
            f'Q{t+g} {h-g} {t+g} {h-g-r}L{g+.5} {g+r}Q{g} {g} {g+r} {g}Z')
STUDS = {}
def pedal(name, w, h, label, cols, rows, t):
    p = lambda g: pedal_path(w, h, t, g)
    o = f'<path d="{p(0)}" fill="#0b0d0f" filter="url(#sh)"/><path d="{p(4)}" fill="url(#brush)"/><path d="{p(11)}" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="1.5"/>'
    STUDS[name] = []
    for r in range(rows):
        y = 36 + (h - 98) * r / (rows - 1)
        for c in range(cols):
            x = w / 2 + (c - (cols - 1) / 2) * (w - 2 * t * y / h - 56) / (cols - 1)
            o += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="13.5" fill="#fff" opacity=".45"/><circle cx="{x:.1f}" cy="{y:.1f}" r="12.5" fill="url(#stud)"/>'
            STUDS[name].append((round(x / w, 4), round(y / h, 4)))
    return w, h, o + text(w / 2, h - 19, 22, label, '#14181b')
def pedal_glow(w, h, t, col):
    return w, h, (f'<path d="{pedal_path(w, h, t, -3)}" fill="none" stroke="{col}" stroke-width="12" opacity=".75" filter="url(#glow)"/>'
                  f'<path d="{pedal_path(w, h, t, 4)}" fill="none" stroke="{col}" stroke-width="4"/>')
def stud(kind): return 26, 26, f'<circle cx="13" cy="13" r="12.5" fill="url(#{kind})"/>'
def hand(col, ring):
    o = f'<circle cx="61" cy="61" r="58" fill="url(#hub)" stroke="url(#alu)" stroke-width="6" filter="url(#sh)"/>'
    if ring: o += f'<circle cx="61" cy="61" r="53" fill="#e8402f"/><circle cx="61" cy="61" r="53" fill="none" stroke="#ff9a8f" stroke-width="3"/>'
    return 122, 122, o + f'<circle cx="61" cy="61" r="27" fill="none" stroke="{col}" stroke-width="5"/>' + arc(61, 61, 38, 50, 130, col, 5) + arc(61, 61, 38, 230, 310, col, 5) + text(61, 73, 34, 'P', col)
def key(w, h):
    return w, h, (f'<rect width="{w}" height="{h}" rx="20" fill="#0b0d0f" filter="url(#sh)"/><rect x="3" y="3" width="{w-6}" height="{h-6}" rx="17" fill="url(#alu)"/>'
                  f'<rect x="8" y="8" width="{w-16}" height="{h-16}" rx="13" fill="url(#hub)"/>')
def icon(kind):
    s = 'stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round"'
    g = {'reset': f'<path d="M27 29a15 15 0 1 1-2 16" {s}/><path d="M22 19l3 13 13-2" {s}/>',
         'camera': f'<rect x="22" y="28" width="34" height="24" rx="5" {s}/><circle cx="39" cy="40" r="6" {s}/><path d="M33 27l3-5h6l3 5" {s}/>',
         'pause': f'<path d="M32 27v24M46 27v24" {s}/>'}[kind]
    return 78, 78, f'<circle cx="39" cy="39" r="37.5" fill="#0b1013" fill-opacity=".50" stroke="#fff" stroke-opacity=".55" stroke-width="2"/>' + g

PARTS = [('wheel', wheel()), ('gas', pedal('gas', 146, 294, 'GAS', 3, 6, 8)), ('gas_glow', pedal_glow(146, 294, 8, '#3ddc84')),
    ('brake', pedal('brake', 196, 194, 'BRAKE', 4, 3, 14)), ('brake_glow', pedal_glow(196, 194, 14, '#ff5245')), ('hand', hand('#ff5b4d', False)), ('key_tall', key(136, 166)),
    ('hand_on', hand('#ffffff', True)), ('key_wide', key(144, 96)), ('reset', icon('reset')), ('camera', icon('camera')), ('pause', icon('pause')), ('gas_stud', stud('gas_on')), ('brake_stud', stud('brake_on'))]
x = y = row = 0; body = ''; table = []
for name, (w, h, art) in PARTS:
    pad = 4 if name in ('reset', 'camera', 'pause', 'gas_stud', 'brake_stud') else PAD
    bw, bh = math.ceil((w + 2 * pad) * S), math.ceil((h + 2 * pad) * S)
    if x + bw > WIDTH: x, y, row = 0, y + row, 0
    body += f'<svg x="{x}" y="{y}" width="{bw}" height="{bh}" viewBox="{-pad} {-pad} {bw/S} {bh/S}">{art}</svg>'
    table.append(f'\t"{name}": Rect2({x + pad*S:g}, {y + pad*S:g}, {w*S:g}, {h*S:g}),')
    x += bw; row = max(row, bh)
H = math.ceil((y + row) / 4) * 4
with tempfile.TemporaryDirectory() as t:
    open(t + '/a.html', 'w').write(f'<!DOCTYPE html><style>*{{margin:0}}html,body{{background:transparent;overflow:hidden}}</style><svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{H}">{DEFS}{body}</svg>')
    subprocess.run([CHROME, '--headless=new', '--user-data-dir=' + t + '/p', '--no-first-run', '--hide-scrollbars', '--default-background-color=00000000',
        f'--window-size={WIDTH},{H}', '--screenshot=' + t + '/a.png', 'file://' + t + '/a.html'], check=True, capture_output=True)
    im = Image.open(t + '/a.png').convert('RGBA'); assert im.size == (WIDTH, H) and im.getpixel((WIDTH - 1, H - 1))[3] == 0, im.size
    im.save('ui/art/controls.png', optimize=True)
print('\n'.join(table))
for k, v in STUDS.items(): print(k.upper() + '_STUDS := [' + ', '.join(f'Vector2({a:g}, {b:g})' for a, b in v) + ']')
