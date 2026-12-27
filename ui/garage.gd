extends Control
## The garage page: name, facts and paint of the vehicle that stands behind it in the showroom, and the ways to the next one.
## Swipe, arrow buttons or arrow keys. Only reports what was picked; game/main.gd brings the vehicle.

signal picked(id: String)
signal paint_changed(i: int)
signal done
signal click

const UI := preload("res://ui/apex_ui.gd")
const LEFT := 470.0
const SWIPE := 70.0

## Covers the showroom while one vehicle leaves and the next one is loaded. Lies behind the page's own texts.
var veil := ColorRect.new()

var _vehicles: Array[Dictionary] = []
var _i := 0
var _name: Label
var _blurb: Label
var _facts: VBoxContainer
var _paint: Label
var _swatches: HBoxContainer
var _count: Label
var _left: Button
var _right: Button
var _done: Button
var _from := Vector2.INF
var _fade: Tween

func _init() -> void:
	veil.color = UI.INK
	veil.modulate.a = 0.0
	veil.mouse_filter = MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(PRESET_FULL_RECT)

func build(vehicles: Array[Dictionary]) -> void:
	_vehicles = vehicles
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	# --- the open part of the picture: swipe here
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	stage.offset_left = LEFT + 20.0
	stage.offset_bottom = -150.0
	stage.gui_input.connect(swipe)
	add_child(stage)
	_left = _button("‹", func() -> void: step(-1), "", 60, Vector2(92, 132))
	_right = _button("›", func() -> void: step(1), "", 60, Vector2(92, 132))
	_left.tooltip_text = "Previous vehicle"
	_right.tooltip_text = "Next vehicle"
	_left.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	_right.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
	stage.add_child(_left)
	stage.add_child(_right)
	# --- what it is
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	col.custom_minimum_size.x = LEFT
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(col)
	_count = UI.label("", 26, UI.MUTED)
	col.add_child(_count)
	_name = UI.label("", 62, UI.TEXT, 700)
	col.add_child(_name)
	_blurb = UI.label("", 26, UI.MUTED)
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blurb.custom_minimum_size.y = 72
	col.add_child(_blurb)
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(gap)
	_facts = VBoxContainer.new()
	_facts.add_theme_constant_override("separation", 12)
	_facts.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(_facts)
	var low := gap.duplicate() as Control
	col.add_child(low)
	_done = _button("Done", func() -> void: done.emit(), "Primary", 36, Vector2(0, 104))
	col.add_child(_done)
	# --- paint
	var paints := VBoxContainer.new()
	paints.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	paints.grow_horizontal = GROW_DIRECTION_BEGIN
	paints.grow_vertical = GROW_DIRECTION_BEGIN
	paints.add_theme_constant_override("separation", 8)
	add_child(paints)
	_paint = UI.label("", 26)
	_paint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	paints.add_child(_paint)
	_swatches = HBoxContainer.new()
	_swatches.alignment = BoxContainer.ALIGNMENT_END
	_swatches.add_theme_constant_override("separation", 6)
	paints.add_child(_swatches)

func opened() -> void:
	_done.grab_focus.call_deferred()
	_show()

## The vehicle that is now in the showroom.
func set_vehicle(entry: Dictionary, paints: PackedStringArray, colors: Array[Color]) -> void:
	for i in _vehicles.size():
		if _vehicles[i].id == entry.id:
			_i = i
	_show()
	for c in _swatches.get_children():
		_swatches.remove_child(c)
		c.queue_free()
	for i in paints.size():
		_swatches.add_child(_swatch(paints[i], colors[i], i))
	if not paints.is_empty():
		_mark(clampi(Settings.paint_of(entry.id), 0, paints.size() - 1))

func step(d: int) -> void:
	if _vehicles.size() < 2:
		return
	_i = posmod(_i + d, _vehicles.size())
	_show()
	picked.emit(_vehicles[_i].id)

## Fades the showroom out or in, only as a blink when the next vehicle is ready. Awaitable.
func cover(on: bool, quick: bool = false) -> void:
	var t := (0.05 if on else 0.12) if quick else (0.13 if on else 0.3)
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(veil, "modulate:a", 1.0 if on else 0.0, t)
	await get_tree().create_timer(t).timeout

func _button(text: String, cb: Callable, variation: String, fs: int, ms: Vector2) -> Button:
	return UI.button(text, func() -> void:
		click.emit()
		cb.call(), variation, fs, ms)

func _show() -> void:
	var v := _vehicles[_i]
	_count.text = "Garage   %d of %d" % [_i + 1, _vehicles.size()]
	_name.text = v.name
	_blurb.text = v.blurb
	_left.visible = _vehicles.size() > 1
	_right.visible = _left.visible
	for c in _facts.get_children():
		_facts.remove_child(c)
		c.queue_free()
	for f: Array in v.facts:
		_facts.add_child(_fact(f))

func _fact(f: Array) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(row)
	var l := UI.label(f[0], 25, UI.MUTED)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(UI.label(_amount(f[1], f[2]), 27, UI.TEXT, 700))
	var rail := ColorRect.new()
	rail.color = Color(1, 1, 1, 0.14)
	rail.custom_minimum_size.y = 6
	rail.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(rail)
	var bar := ColorRect.new()
	bar.color = UI.ACCENT
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.anchor_right = clampf(f[3], 0.0, 1.0)
	bar.anchor_bottom = 1.0
	rail.add_child(bar)
	return box

static func _amount(n: float, unit: String) -> String:
	if unit == "km/h" and not Settings.values["units_kmh"]:
		n = roundf(n * 0.621371)
		unit = "mph"
	var t := str(n) if n != roundf(n) else str(int(n))
	if n >= 1000.0:
		t = "%d,%03d" % [int(n) / 1000, int(n) % 1000]
	return t + " " + unit

func _swatch(title: String, c: Color, i: int) -> Button:
	var b := _button("", func() -> void:
		_mark(i)
		paint_changed.emit(i), "", 20, Vector2(72, 88))
	b.tooltip_text = title
	b.set_meta("color", c)
	return b

func _mark(now: int) -> void:
	for i in _swatches.get_child_count():
		var b := _swatches.get_child(i) as Button
		var c: Color = b.get_meta("color")
		var s := UI.box(c, 6, Vector2(4, 4))
		s.set_border_width_all(5 if i == now else 2)
		s.border_color = UI.ACCENT if i == now else Color(UI.TEXT, 0.28)
		for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, s)
		if i == now:
			_paint.text = b.tooltip_text

## Also for the menu. Changes as soon as the finger has gone far enough, not when it lifts.
func swipe(e: InputEvent) -> void:
	# touches arrive here as mouse events too
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_from = e.position if e.pressed else Vector2.INF
	elif e is InputEventMouseMotion and _from.is_finite():
		var d: Vector2 = e.position - _from
		if absf(d.x) > SWIPE and absf(d.x) > absf(d.y) * 1.4:
			_from = Vector2.INF
			click.emit()
			step(-1 if d.x > 0.0 else 1)

func _unhandled_key_input(e: InputEvent) -> void:
	if is_visible_in_tree() and (e.is_action_pressed("ui_page_up") or e.is_action_pressed("ui_page_down")):
		step(-1 if e.is_action_pressed("ui_page_up") else 1)
