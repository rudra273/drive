extends RefCounted
## Buttons that show a world: a big one with its picture for the picker and a small one for the menu.

const UI := preload("res://ui/apex_ui.gd")

static func big(w: Dictionary, action: Callable) -> Button:
	var b := _button(action)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(300, 200)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var pic := Picture.new()
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.show_world(w)
	v.add_child(pic)
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 18)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 12)
	v.add_child(m)
	var t := VBoxContainer.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_theme_constant_override("separation", -2)
	m.add_child(t)
	t.add_child(UI.label(w.name, 32, UI.TEXT, 700))
	var blurb := UI.label(w.blurb, 23, UI.MUTED)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.max_lines_visible = 2
	blurb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	blurb.custom_minimum_size.y = 72
	t.add_child(blurb)
	var tag := UI.label("Here now", 22, UI.INK, 700)
	tag.name = "Tag"
	tag.add_theme_stylebox_override("normal", UI.box(UI.ACCENT, 3, Vector2(12, 3)))
	tag.position = Vector2(14, 14)
	b.add_child(tag)
	var edge := Panel.new()
	edge.name = "Edge"
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var s := UI.box(Color.TRANSPARENT)
	s.draw_center = false
	s.set_border_width_all(4)
	s.border_color = UI.ACCENT
	edge.add_theme_stylebox_override("panel", s)
	b.add_child(edge)
	return b

static func mark(b: Button, current: bool) -> void:
	(b.get_node("Tag") as Control).visible = current
	(b.get_node("Edge") as Control).visible = current

static func small(action: Callable) -> Button:
	var b := _button(action)
	b.custom_minimum_size = Vector2(440, 116)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var pic := Picture.new()
	pic.name = "Picture"
	pic.custom_minimum_size = Vector2(176, 116)
	h.add_child(pic)
	var t := VBoxContainer.new()
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_theme_constant_override("separation", -2)
	h.add_child(t)
	t.add_child(UI.label("World", 22, UI.MUTED))
	var n := UI.label("", 29, UI.TEXT, 700)
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.clip_text = true
	t.add_child(n)
	b.set_meta("name", n)
	b.set_meta("picture", pic)
	var arrow := UI.label("›  ", 44)
	h.add_child(arrow)
	return b

static func fill(b: Button, w: Dictionary) -> void:
	(b.get_meta("name") as Label).text = w.name
	(b.get_meta("picture") as Picture).show_world(w)

static func _button(action: Callable) -> Button:
	var b := Button.new()
	b.clip_contents = true
	# The labels inside stay light, so pressing must not turn the card white like a plain button.
	b.add_theme_stylebox_override("pressed", UI.box(UI.RAISED.lightened(0.16)))
	b.add_theme_stylebox_override("hover_pressed", UI.box(UI.RAISED.lightened(0.16)))
	b.pressed.connect(action)
	return b

## Hue of the drawn landscape; any other world gets one from its id.
const HUES := {"coast": 0.56, "desert": 0.05, "city": 0.70, "snow": 0.60, "island": 0.47, "country": 0.27}

## The world's photo, cropped to fill. Without one: a drawn landscape in colours of its own.
class Picture extends Control:
	var _tex: Texture2D
	var _seed := 0
	var _hue := 0.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		clip_contents = true
		resized.connect(queue_redraw)

	func show_world(w: Dictionary) -> void:
		_seed = str(w.id).hash()
		_hue = HUES.get(w.id, fposmod(_seed * 0.618034, 1.0))
		_tex = load(w.preview) as Texture2D if not str(w.preview).is_empty() else null
		queue_redraw()

	func _draw() -> void:
		if _tex:
			var t := _tex.get_size()
			var k := maxf(size.x / t.x, size.y / t.y)
			var part := size / k
			draw_texture_rect_region(_tex, Rect2(Vector2.ZERO, size), Rect2((t - part) * Vector2(0.5, 0.2), part)) # keep the horizon
			return
		var sky := Color.from_hsv(_hue, 0.34, 0.52)
		var land := Color.from_hsv(fposmod(_hue + 0.05, 1.0), 0.42, 0.16)
		var w := size.x
		var h := size.y
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), size, Vector2(0, h)]), PackedColorArray([sky.darkened(0.45), sky.darkened(0.45), sky.lightened(0.25), sky.lightened(0.25)]))
		for layer in 3:
			var pts := PackedVector2Array()
			var base := h * (0.50 + 0.13 * layer)
			for i in 25:
				var x := i / 24.0
				var a := x * (5.0 + layer * 2.3) + float((_seed >> (layer * 5)) % 100)
				pts.append(Vector2(x * w, base - h * (0.17 - 0.045 * layer) * (sin(a) + 0.45 * sin(a * 2.7))))
			pts.append(size)
			pts.append(Vector2(0, h))
			draw_colored_polygon(pts, sky.lerp(land, 0.45 + 0.25 * layer))
		var far := Vector2(w * 0.56, h * 0.76)
		draw_colored_polygon(PackedVector2Array([far + Vector2(-1.5, 0), far + Vector2(1.5, 0), Vector2(w * 0.60, h), Vector2(w * 0.32, h)]), UI.INK)
		draw_colored_polygon(PackedVector2Array([far, far + Vector2(0.6, 0), Vector2(w * 0.467, h), Vector2(w * 0.453, h)]), UI.ACCENT)
