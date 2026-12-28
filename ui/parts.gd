extends RefCounted
## Building blocks of the menus: icons, picture cards, the bar of tabs at the top.

const UI := preload("res://ui/apex_ui.gd")

const ICONS := {
	"drive": '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="2.4"/><path d="M3.4 10.5h6.4M14.2 10.5h6.4M12 14.4V21"/>',
	"garage": '<path d="M3 20V9l9-5 9 5v11M7 20v-8h10v8M7 16h10"/>',
	"world": '<path d="M9 4 3 6.5v13L9 17l6 3 6-2.5v-13L15 7 9 4zM9 4v13M15 7v13"/>',
	"settings": '<path d="M4 7h9M19 7h1M4 17h1M11 17h9"/><circle cx="16" cy="7" r="2.8"/><circle cx="8" cy="17" r="2.8"/>',
	"left": '<path d="M15 5l-7 7 7 7"/>',
	"wheel": '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="2.4"/><path d="M3.4 10.5h6.4M14.2 10.5h6.4M12 14.4V21"/>',
	"car": '<path d="M3 16v-3.5l2-1 2.2-4.2A2 2 0 0 1 9 6.2h6a2 2 0 0 1 1.8 1.1L19 11.5l2 1V16M3 16h18M5 16v2.3M19 16v2.3M7 12.6h10"/>',
	"display": '<rect x="3" y="4.5" width="18" height="12.5" rx="2"/><path d="M9 20.5h6"/>',
	"sound": '<path d="M4 9.5v5h3.5L12 18.5v-13L7.5 9.5zM15.5 9a4.2 4.2 0 0 1 0 6M18 6.5a7.8 7.8 0 0 1 0 11"/>',
	"info": '<circle cx="12" cy="12" r="9"/><path d="M12 11v5.5M12 7.4v.2"/>',
	"shield": '<path d="M12 3l7.5 2.8v5.4c0 4.6-3 8-7.5 9.8-4.5-1.8-7.5-5.2-7.5-9.800V5.800zM8.8 12l2.3 2.3 4.2-4.3"/>',
	"route": '<circle cx="6" cy="18.5" r="2.5"/><circle cx="18" cy="5.5" r="2.5"/><path d="M8.5 18.500H15a3.2 3.2 0 0 0 0-6.500H9a3.2 3.2 0 0 1 0-6.500h6.5"/>',
	"pin": '<path d="M12 21c-4.5-5-6.5-8-6.5-11a6.5 6.5 0 0 1 13 0c0 3-2 6-6.5 11z"/><circle cx="12" cy="10" r="2.3"/>',
	"play": '<path d="M7 4.5v15l12-7.5z"/>',
	"again": '<path d="M4 12a8 8 0 1 0 2.6-5.9M4 4.5v4.2h4.2"/>',
	"road": '<path d="M8 4 4.5 20M16 4l3.5 16M12 5v2.5M12 11v2.5M12 17v2.5"/>',
	"flag": '<path d="M5 21V4h13l-2.5 4.5L18 13H5"/>',
	"home": '<path d="M3.5 11.5 12 4l8.5 7.5M6 10v10h12V10M10 20v-5.5h4V20"/>',
	"right": '<path d="M9 5l7 7-7 7"/>',
}
static var _icons := {}

## White line icon; tint it with the control's colour.
static func icon(id: String, px: int = 30) -> Texture2D:
	var key := "%s%d" % [id, px]
	if not _icons.has(key):
		var img := Image.new()
		img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % ICONS[id], px * 2.0 / 24.0)
		var t := ImageTexture.create_from_image(img)
		t.set_size_override(Vector2i(px, px))
		_icons[key] = t
	return _icons[key]

static func with_icon(b: Button, id: String, px: int = 30) -> Button:
	b.icon = icon(id, px)
	b.add_theme_constant_override("h_separation", 12)
	return b

## Wordmark, Drive, Garage, World and Settings. go: what to do with "menu", "garage", "worlds" or "settings". Returns the tabs by that name.
static func top_bar(parent: Control, mark: Control, now: String, go: Callable) -> Dictionary:
	var tabs := {}
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	h.offset_top = -10.0
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 6)
	parent.add_child(h)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(mark)
	var gap := Control.new()
	gap.custom_minimum_size.x = 14
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(gap)
	for t: Array in [["menu", "Drive", "drive"], ["garage", "Garage", "garage"], ["worlds", "World", "world"], ["settings", "Settings", "settings"]]:
		if t[0] == "settings":
			var far := gap.duplicate() as Control
			far.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(far)
		var b := UI.button(t[1], func() -> void: go.call(t[0]), "Tab", 30, Vector2(0, 80))
		with_icon(b, t[2], 32)
		if t[0] == now:
			for st: String in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, b.get_theme_stylebox("on", "Tab") if b.has_theme_stylebox("on", "Tab") else UI.theme().get_stylebox("on", "Tab"))
			for c: String in ["font_color", "icon_normal_color"]:
				b.add_theme_color_override(c, UI.TEXT)
		h.add_child(b)
		tabs[t[0]] = b
	return tabs

## Back arrow and the name of the page, top left.
static func header(parent: Control, title: String, back: Callable) -> Button:
	var b := UI.button(title, back, "Tab", 46, Vector2(0, 80))
	b.add_theme_font_override("font", UI.font(700))
	for c: String in ["font_color", "icon_normal_color"]:
		b.add_theme_color_override(c, UI.TEXT)
	with_icon(b, "left", 40)
	b.tooltip_text = "Back"
	b.position = Vector2(-18, -10)
	parent.add_child(b)
	return b

## Small icon with a line of text.
static func line(id: String, l: Label) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := TextureRect.new()
	t.texture = icon(id, 24)
	t.stretch_mode = TextureRect.STRETCH_KEEP
	t.modulate = UI.MUTED
	t.custom_minimum_size = Vector2(24, 30)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(t)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h

## On or off.
class Switch extends Button:
	var _k := 0.0
	func _init(on: bool) -> void:
		toggle_mode = true
		custom_minimum_size = Vector2(112, 76)
		set_pressed_no_signal(on)
		_k = 1.0 if on else 0.0
		var none := StyleBoxEmpty.new()
		for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, none)
		toggled.connect(func(now: bool) -> void:
			var t := create_tween()
			t.tween_method(func(v: float) -> void:
				_k = v
				queue_redraw(), _k, 1.0 if now else 0.0, 0.12))
	func _draw() -> void:
		var r := Rect2(size.x - 96.0, size.y * 0.5 - 25.0, 92, 50)
		var s := UI.box(Color(1, 1, 1, 0.2).lerp(UI.ACCENT, _k), 25)
		if has_focus(true):
			s.set_border_width_all(3)
			s.border_color = UI.TEXT
		draw_style_box(s, r)
		draw_circle(Vector2(lerpf(r.position.x + 25.0, r.end.x - 25.0, _k), size.y * 0.5), 19.0, UI.TEXT.lerp(UI.INK, _k), true, -1.0, true)

## A button that is a picture with its name on it. The pictures are dark at the bottom already.
class Card extends Button:
	const R := 12.0
	var title := "":
		set(v):
			title = v
			_title.text = v
	var note := "":
		set(v):
			note = v
			_note.text = v
			_note.visible = not v.is_empty()
	var _title := UI.label("", 34, UI.TEXT, 700)
	var _note := UI.label("", 22, Color("d3dadb"), 500)
	var _tex: Texture2D
	var _line := StyleBoxFlat.new()

	func _init(picture: String, text: String, about: String, low: float, tall: float, title_px: int = 34) -> void:
		_tex = load(picture)
		custom_minimum_size.y = low
		set_meta("heights", Vector2(low, tall))
		size_flags_vertical = SIZE_SHRINK_END
		var none := StyleBoxEmpty.new()
		for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, none)
		_line.draw_center = false
		_line.set_corner_radius_all(int(R))
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 0)
		v.offset_left = 16
		v.offset_right = -8
		v.offset_bottom = -10
		v.alignment = BoxContainer.ALIGNMENT_END
		v.add_theme_constant_override("separation", -4)
		v.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(v)
		for l: Label in [_title, _note]:
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			v.add_child(l)
		_title.add_theme_font_size_override("font_size", title_px)
		title = text
		note = about

	## The chosen one is taller, framed and has a yellow name.
	func mark(on: bool) -> void:
		set_pressed_no_signal(on)
		custom_minimum_size.y = (get_meta("heights") as Vector2)[1 if on else 0]
		_title.add_theme_color_override("font_color", UI.ACCENT if on else UI.TEXT)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var t := _tex.get_size()
		var k := maxf(size.x / t.x, size.y / t.y)
		var part := size / k
		var from := (t - part) * Vector2(0.5, 1.0)
		UI.rounded(self, r.grow(-0.5), R, _tex, Rect2(from, part), Color(0.42, 0.42, 0.42) if disabled else Color(0.8, 0.8, 0.8) if is_pressed() and not toggle_mode else Color.WHITE)
		var on := toggle_mode and button_pressed
		_line.set_border_width_all(4 if on or has_focus(true) else 2)
		_line.border_color = UI.ACCENT if on else UI.TEXT if has_focus(true) else Color(1, 1, 1, 0.22)
		draw_style_box(_line, r)

## A round dab of paint.
class Dab extends Button:
	var paint := Color.WHITE
	func _init(c: Color) -> void:
		paint = c
		custom_minimum_size = Vector2(72, 80)
		toggle_mode = true
		var none := StyleBoxEmpty.new()
		for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, none)
	func _draw() -> void:
		var m := size * 0.5
		if button_pressed or has_focus(true):
			draw_circle(m, 33.0, UI.ACCENT if button_pressed else UI.TEXT, false, 4.0, true)
		draw_circle(m, 26.0, paint, true, -1.0, true)
		draw_circle(m + Vector2(-8, -9), 7.0, Color(1, 1, 1, 0.25), true, -1.0, true)
		draw_circle(m, 26.0, Color(1, 1, 1, 0.3), false, 2.0, true)
