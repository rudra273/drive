extends Control
## The garage page: name, facts and paint of the vehicle that stands behind it in the showroom, and the ways to the next one.
## Tap a picture, swipe, or use the arrow keys. Only reports what was picked; game/main.gd brings the vehicle.

signal picked(id: String)
signal paint_changed(i: int)
signal drive
signal click

const UI := preload("res://ui/apex_ui.gd")
const Parts := preload("res://ui/parts.gd")
const LEFT := 380.0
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
var _rides: HBoxContainer
var _drive: Button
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
	stage.offset_top = 90.0
	stage.offset_bottom = -270.0
	stage.gui_input.connect(swipe)
	add_child(stage)
	# --- what it is
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	col.offset_top = 88.0
	col.custom_minimum_size.x = LEFT
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(col)
	_name = UI.label("", 64, UI.TEXT, 700)
	col.add_child(_name)
	_blurb = UI.label("", 25, Color("c3cdcf"), 500)
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blurb.custom_minimum_size.y = 76
	col.add_child(_blurb)
	_facts = VBoxContainer.new()
	_facts.add_theme_constant_override("separation", 10)
	_facts.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(_facts)
	# --- every vehicle, and Drive
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	row.grow_vertical = GROW_DIRECTION_BEGIN
	row.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(row)
	_rides = HBoxContainer.new()
	_rides.add_theme_constant_override("separation", 12)
	_rides.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(_rides)
	for i in vehicles.size():
		var art := "res://ui/cards/%s.jpg" % vehicles[i].id
		var b := Parts.Card.new(art if ResourceLoader.exists(art) else "res://ui/cards/free.jpg", vehicles[i].name, "", 112.0, 112.0, 26)
		b.custom_minimum_size.x = 160.0 if vehicles.size() >= 5 else 182.0
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			click.emit()
			step(i - _i))
		_rides.add_child(b)
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(gap)
	_drive = _button("Drive", func() -> void: drive.emit(), "Primary", 42, Vector2(214, 112))
	Parts.with_icon(_drive, "drive", 44)
	row.add_child(_drive)
	# --- paint
	var paints := VBoxContainer.new()
	paints.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	paints.grow_horizontal = GROW_DIRECTION_BEGIN
	paints.grow_vertical = GROW_DIRECTION_BEGIN
	paints.offset_bottom = -126.0
	paints.offset_top = paints.offset_bottom
	paints.add_theme_constant_override("separation", 0)
	paints.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(paints)
	_paint = UI.label("", 28)
	_paint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	paints.add_child(_paint)
	_swatches = HBoxContainer.new()
	_swatches.alignment = BoxContainer.ALIGNMENT_END
	_swatches.add_theme_constant_override("separation", 0)
	paints.add_child(_swatches)

func opened() -> void:
	_drive.grab_focus.call_deferred(true)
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
	if d == 0:
		_show() # stays marked
	if _vehicles.size() < 2 or d == 0:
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
	_name.text = v.name
	_blurb.text = v.blurb
	for i in _rides.get_child_count():
		_rides.get_child(i).mark(i == _i)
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
	var b := Parts.Dab.new(c)
	b.pressed.connect(func() -> void:
		click.emit()
		_mark(i)
		paint_changed.emit(i))
	b.tooltip_text = title
	return b

func _mark(now: int) -> void:
	for i in _swatches.get_child_count():
		var b := _swatches.get_child(i) as Button
		b.set_pressed_no_signal(i == now)
		b.queue_redraw()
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
