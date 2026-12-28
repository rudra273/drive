extends RefCounted
## Shared look of every Drive Odyssey screen: colours, type, control theme and dp sizing.

const INK := Color("0b1013")
const PLATE := Color(0.043, 0.063, 0.075, 0.80)
const SOLID := Color("12191d")
const RAISED := Color("1d272c")
const LINE := Color(1, 1, 1, 0.16)
const TEXT := Color("f4f6f3")
const MUTED := Color("aebabd")
const ACCENT := Color("ffc21a")
const GOOD := Color("3ddc84")
const BAD := Color("ff5245")
const RIVAL := Color(0.7, 0.92, 1.0)
## Corner kept for the rev ring, in canvas units from the safe edge.
const GAUGE := Vector2(274, 300)

static var _theme: Theme

## Barlow Condensed on every phone. slant: the italic of the wordmark. Signs it lacks come from the system.
const FACES := {500: preload("res://ui/fonts/BarlowCondensed-Medium.ttf"), 600: preload("res://ui/fonts/BarlowCondensed-SemiBold.ttf"),
	700: preload("res://ui/fonts/BarlowCondensed-Bold.ttf"), 800: preload("res://ui/fonts/BarlowCondensed-ExtraBold.ttf")}
const ITALIC := preload("res://ui/fonts/BarlowCondensed-ExtraBoldItalic.ttf")

static func font(weight: int = 600, slant: float = 0.0) -> Font:
	return ITALIC if slant != 0.0 else FACES[clampi(weight, 500, 800)]

## Canvas units per dp, clamped so controls stay reachable on odd densities.
static func dp(tree: SceneTree) -> float:
	var h := float(tree.root.size.y)
	var units := tree.root.get_visible_rect().size.y / maxf(h, 1.0)
	if OS.has_feature("mobile"):
		return clampf(float(DisplayServer.screen_get_dpi()) / 160.0 * units, 1.45, 2.05)
	return 1.75

## Usable canvas rectangle after notches and rounded corners.
static func safe_rect(tree: SceneTree) -> Rect2:
	var full := tree.root.get_visible_rect()
	var out := full
	if OS.has_feature("mobile"):
		var px := Rect2(DisplayServer.get_display_safe_area())
		var k := full.size.y / maxf(float(tree.root.size.y), 1.0)
		if px.size.x > 0.0:
			out = full.intersection(Rect2(px.position * k, px.size * k))
	return out.grow_individual(-24, -18, -24, -18)

static func box(bg: Color, radius: int = 10, pad: Vector2 = Vector2(22, 10)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(600)
	t.default_font_size = 26
	t.set_color("font_color", "Label", TEXT)
	var focus := box(Color.TRANSPARENT)
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.border_color = ACCENT
	t.set_stylebox("normal", "Button", box(RAISED))
	t.set_stylebox("hover", "Button", box(RAISED.lightened(0.07)))
	t.set_stylebox("pressed", "Button", box(TEXT))
	t.set_stylebox("hover_pressed", "Button", box(TEXT))
	t.set_stylebox("disabled", "Button", box(Color(RAISED, 0.4)))
	t.set_stylebox("focus", "Button", focus)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", TEXT)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_hover_pressed_color", "Button", INK)
	t.set_type_variation("Primary", "Button")
	for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(st, "Primary", box(ACCENT if st != "pressed" else ACCENT.darkened(0.2), 12, Vector2(30, 12)))
	for c: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		t.set_color(c, "Primary", INK)
	var white_focus := focus.duplicate() as StyleBoxFlat
	white_focus.border_color = TEXT
	t.set_stylebox("focus", "Primary", white_focus)
	t.set_font("font", "Primary", font(700))
	t.set_type_variation("Quiet", "Button")
	t.set_stylebox("normal", "Quiet", box(Color(INK, 0.0)))
	t.set_stylebox("hover", "Quiet", box(Color(1, 1, 1, 0.08)))
	t.set_type_variation("Tab", "Button")
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "on"]:
		var line := box(Color(1, 1, 1, 0.0), 0, Vector2(18, 10))
		if st == "on":
			line.border_color = ACCENT
			line.border_width_bottom = 5
			line.expand_margin_left = -14
			line.expand_margin_right = -14
		t.set_stylebox(st, "Tab", line)
	for c: String in ["font_color", "icon_normal_color"]:
		t.set_color(c, "Tab", Color("cdd5d6"))
	for c: String in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "Tab", TEXT)
	t.set_type_variation("Side", "Button")
	for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var bar := box(Color(1, 1, 1, 0.09 if "pressed" in st else 0.0), 10, Vector2(18, 10))
		t.set_stylebox(st, "Side", bar)
	t.set_type_variation("Seg", "Button")
	for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(st, "Seg", box(TEXT if "pressed" in st else Color(1, 1, 1, 0.0), 9, Vector2(18, 8)))
	for v: String in ["Side", "Seg"]:
		var lit := ACCENT if v == "Side" else INK
		for c: String in ["font_color", "font_hover_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_focus_color"]:
			t.set_color(c, v, Color("cdd5d6"))
		for c: String in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
			t.set_color(c, v, lit)
	for c: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		t.set_color(c, "Primary", INK)
	var track := box(Color(1, 1, 1, 0.2), 3, Vector2(0, 4))
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, 3, Vector2(0, 4)))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, 3, Vector2(0, 4)))
	var knob := _disc(44, TEXT)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	_theme = t
	return t

static func _disc(d: int, c: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d * 0.5
	for y in d:
		for x in d:
			var a := clampf(r - Vector2(x + 0.5 - r, y + 0.5 - r).length(), 0.0, 1.0)
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)

## Part of a picture in a rectangle with round corners.
static func rounded(on: CanvasItem, r: Rect2, radius: float, tex: Texture2D, part: Rect2, tone: Color = Color.WHITE) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var lo := r.position + Vector2.ONE * radius
	var hi := r.end - Vector2.ONE * radius
	for c in 4:
		var mid := Vector2(lo.x if c in [0, 3] else hi.x, lo.y if c < 2 else hi.y)
		for i in 7:
			var p := mid + Vector2.from_angle(PI + PI * 0.5 * (c + i / 6.0)) * radius
			pts.append(p)
			uvs.append((part.position + (p - r.position) / r.size * part.size) / tex.get_size())
	on.draw_colored_polygon(pts, tone, uvs, tex)

static func label(text: String, size: int = 26, color: Color = TEXT, weight: int = 600, slant: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight, slant))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func button(text: String, action: Callable, variation: String = "", size: int = 28, min_size: Vector2 = Vector2(0, 88)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	if not variation.is_empty():
		b.theme_type_variation = variation
	b.pressed.connect(action)
	return b

static func lap_text(t: float) -> String:
	if t <= 0.0:
		return "-:--.---"
	var ms := int(round(t * 1000.0))
	return "%d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]

static func place_text(p: int) -> String:
	return "%d%s" % [p, ["th", "st", "nd", "rd"][p] if p < 4 else "th"]

static func delta_text(d: float) -> String:
	return "%s%.2f" % ["+" if d >= 0.0 else "−", absf(d)]

## Draws digits in fixed cells so running clocks do not jitter. Returns the end x.
static func draw_mono(ci: CanvasItem, f: Font, pos: Vector2, text: String, size: int, color: Color) -> float:
	var cell := f.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x
	for i in text.length():
		var ch := text[i]
		var w := cell if ch >= "0" and ch <= "9" or ch == "-" else cell * 0.55 if ch in ":." else cell
		var cw := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		ci.draw_char(f, Vector2(x + (w - cw) * 0.5, pos.y), ch, size, color)
		x += w
	return x

static func mono_width(f: Font, text: String, size: int) -> float:
	var cell := f.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := 0.0
	for i in text.length():
		x += cell * 0.55 if text[i] in ":." else cell
	return x
