extends Control
## The world picker: one map on which every world is a region. Tap a region or its name to choose it, then "Drive here" (or tap it again).
## The picture comes from ui/src/world_map. A world it has no region for takes one of the lands still empty.

signal picked(id: String)
signal click
signal road_map ## the map of the roads between the worlds

const UI := preload("res://ui/apex_ui.gd")
const Parts := preload("res://ui/parts.gd")
const WorldCard := preload("res://ui/world_card.gd")
const Atlas := preload("res://game/atlas.gd")
const LAND := "res://ui/art/world_map.png"
const BORDER := "res://ui/art/world_map_border.png"
const SHAPE := Vector2(2400, 1080)
## In the order of land.py. Where the name stands, in heights of the map.
const REGIONS: Array[Dictionary] = [
	{"id": "snow", "at": Vector2(0.42, 0.24)}, {"id": "desert", "at": Vector2(0.32, 0.66)}, {"id": "hills", "at": Vector2(0.84, 0.44)},
	{"id": "country", "at": Vector2(0.87, 0.69)}, {"id": "forest", "at": Vector2(1.14, 0.19)}, {"id": "coast", "at": Vector2(1.30, 0.68)},
	{"id": "city", "at": Vector2(1.86, 0.40)}, {"id": "", "at": Vector2(1.55, 0.20)}, {"id": "circuit", "at": Vector2(1.66, 0.77)}, {"id": "island", "at": Vector2(2.04, 0.84)}]
## Places in the sea for more worlds than there are lands.
const SPARE: Array[Vector2] = [Vector2(0.68, 0.62), Vector2(1.46, 0.92), Vector2(0.80, 0.08), Vector2(1.42, 0.40)]
## Which way a road bends between two worlds, else it is straight.
const BENDS := {"country-desert": Vector2(0.58, 0.82), "country-hills": Vector2(0.77, 0.59), "hills-snow": Vector2(0.66, 0.31), "forest-snow": Vector2(0.80, 0.29), "city-forest": Vector2(1.52, 0.25), "city-island": Vector2(2.05, 0.62), "circuit-city": Vector2(1.73, 0.56)}
const NAME_SIZE := 27
const PIN := 9.0

var tags: Array[Button] = [] ## one for each world, in the order of the list
var chosen := ""
var _worlds: Array[Dictionary] = []
var _here := ""
var _spots := {} ## world id -> {at, region}
var _roads: Array[PackedVector2Array] = [] ## in heights of the map
var _map := Rect2()
var _back := ColorRect.new()
var _marks := Control.new()
var _shade := ShaderMaterial.new()
var _border: Image
var _panel := PanelContainer.new()
var _pic := WorldCard.Picture.new()
var _name: Label
var _blurb: Label
var _go: Button
var _safe := Rect2()
var _pulse := 0.0
var _since := 0 ## when the choice changed, ms
const CALM := 600 ## a double tap by accident only chooses

func build(worlds: Array[Dictionary]) -> void:
	_worlds = worlds
	mouse_filter = MOUSE_FILTER_STOP
	_shade.shader = load("res://ui/world_select.gdshader")
	_back.material = _shade
	_back.mouse_filter = MOUSE_FILTER_IGNORE
	_back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_back)
	_marks.mouse_filter = MOUSE_FILTER_IGNORE
	_marks.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	var spare := 0
	for w in worlds:
		var r := -1
		for i in REGIONS.size():
			if REGIONS[i].id == w.id:
				r = i
		if r < 0: # a new world: the first empty land
			for i in REGIONS.size():
				if r < 0 and REGIONS[i].id == "" and not _spots.values().any(func(s: Dictionary) -> bool: return s.region == i):
					r = i
		var at: Vector2 = REGIONS[r].at if r >= 0 else SPARE[spare % SPARE.size()]
		spare += int(r < 0)
		_spots[w.id] = {"at": at, "region": r}
		var b := Button.new()
		b.text = w.name
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_override("font", UI.font(700))
		b.add_theme_font_size_override("font_size", NAME_SIZE)
		b.pressed.connect(_tap.bind(str(w.id)))
		b.focus_entered.connect(func() -> void: if _by_keys(): choose(w.id)) # with a gamepad or keys the choice follows the focus
		tags.append(b)
		add_child(b)
	_panel.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.92), 14, Vector2(12, 10)))
	_panel.custom_minimum_size = Vector2(960, 0)
	add_child(_panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	_panel.add_child(h)
	_pic.custom_minimum_size = Vector2(150, 84)
	h.add_child(_pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -4)
	h.add_child(v)
	_name = UI.label("", 32, UI.TEXT, 700)
	_blurb = UI.label("", 22, Color("c3cdcf"), 500)
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blurb.custom_minimum_size = Vector2(340, 54)
	_blurb.max_lines_visible = 2
	_blurb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_blurb.add_theme_constant_override("line_spacing", -2)
	v.add_child(_name)
	v.add_child(_blurb)
	var roads := UI.button("Travel map", func() -> void: road_map.emit(), "", 28, Vector2(170, 84))
	Parts.with_icon(roads, "route", 28)
	h.add_child(roads)
	_go = UI.button("Drive here", func() -> void: _start(), "Primary", 32, Vector2(196, 84))
	h.add_child(_go)
	resized.connect(_place)
	visibility_changed.connect(_shown)
	set_process(false)

## The world that is open now.
func set_here(id: String) -> void:
	_here = id
	choose(id)

## Loads the pictures only while the page is open.
func _shown() -> void:
	var on := is_visible_in_tree()
	set_process(on)
	if on == (_border != null):
		return
	if on:
		_shade.set_shader_parameter("land", load(LAND))
		var t := load(BORDER) as Texture2D
		_shade.set_shader_parameter("border", t)
		_border = t.get_image()
		_roads.clear()
		for r in Atlas.roads(_spots.keys()):
			if r.open:
				_roads.append(_road(r.a, r.b))
		choose(_here if _spots.has(_here) else str(_worlds[0].id))
		_place()
	else:
		_shade.set_shader_parameter("land", null)
		_shade.set_shader_parameter("border", null)
		_border = null

func focus_choice() -> void:
	for i in _worlds.size():
		if _worlds[i].id == chosen:
			tags[i].grab_focus()

func _road(a: String, b: String) -> PackedVector2Array:
	var p: Vector2 = _spots[a].at
	var q: Vector2 = _spots[b].at
	var names := [a, b]
	names.sort()
	var m: Vector2 = BENDS.get("-".join(names), (p + q) * 0.5)
	var o := PackedVector2Array()
	for i in 49:
		o.append(p.bezier_interpolate(p.lerp(m, 2.0 / 3.0), q.lerp(m, 2.0 / 3.0), q, i / 48.0))
	return o

## safe: the part of the page without notch and corners.
func fit(safe: Rect2) -> void:
	_safe = safe
	_place()

func _place() -> void:
	if size.x < 1.0 or tags.is_empty():
		return
	var k := minf(size.x / SHAPE.x, size.y / SHAPE.y)
	_map = Rect2((size - SHAPE * k) * 0.5, SHAPE * k)
	_shade.set_shader_parameter("page", size)
	_shade.set_shader_parameter("at", Vector4(_map.position.x, _map.position.y, _map.size.x, _map.size.y))
	for i in tags.size():
		var b := tags[i]
		b.size = b.get_combined_minimum_size()
		var p := _on_page(_spots[_worlds[i].id].at) + Vector2(-b.size.x * 0.5, 15)
		b.position = p.clamp(_safe.position, _safe.end - b.size) if _safe.has_area() else p
	_panel.reset_size()
	_panel.position = Vector2(_safe.position.x, _safe.end.y - _panel.size.y) if _safe.has_area() else Vector2(20, size.y - _panel.size.y - 10)
	_marks.queue_redraw()

func _on_page(p: Vector2) -> Vector2:
	return _map.position + p * _map.size.y

func choose(id: String) -> void:
	if not _spots.has(id):
		return
	if id != chosen:
		_since = Time.get_ticks_msec()
	chosen = id
	_shade.set_shader_parameter("region", _spots[id].region)
	for i in _worlds.size():
		var on: bool = _worlds[i].id == id
		var bg := UI.box(UI.ACCENT if on else Color(UI.INK, 0.80), 9, Vector2(14, 2))
		for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			tags[i].add_theme_stylebox_override(st, bg)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			tags[i].add_theme_color_override(c, UI.INK if on else UI.TEXT)
		if on:
			_name.text = _worlds[i].name
			_pic.show_world(_worlds[i])
			_blurb.text = _worlds[i].blurb
	_go.text = "You are here" if id == _here else "Drive here"
	_pulse = 0.0
	_place()

func _tap(id: String) -> void:
	if id == chosen:
		if Time.get_ticks_msec() - _since > CALM:
			_start()
	else:
		click.emit()
		choose(id)

func _start() -> void:
	click.emit()
	picked.emit(chosen)

func _by_keys() -> bool:
	return Input.is_action_pressed("ui_left") or Input.is_action_pressed("ui_right") or Input.is_action_pressed("ui_up") or Input.is_action_pressed("ui_down") or Input.is_action_pressed("ui_focus_next") or Input.is_action_pressed("ui_focus_prev")

## The world whose land lies under a point of the page, or "". Fingers may miss the shore a little.
func world_at(p: Vector2) -> String:
	var uv := (p - _map.position) / _map.size
	if _border == null or not Rect2(0, 0, 1, 1).has_point(uv):
		return ""
	var best := ""
	var most := 0.18
	for id: String in _spots:
		var r: int = _spots[id].region
		if r < 0:
			continue
		var v := _border.get_pixel((r % 2) * 600 + mini(int(uv.x * 600.0), 599), (r / 2) * 270 + mini(int(uv.y * 270.0), 269)).r
		if v > most:
			most = v
			best = id
	return best

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b == null or b.pressed or b.button_index != MOUSE_BUTTON_LEFT:
		return
	var id := world_at(b.position)
	if id != "":
		accept_event()
		_tap(id)

func _process(dt: float) -> void:
	_pulse += dt
	_shade.set_shader_parameter("glow", 0.72 + 0.28 * cos(_pulse * 3.0))

func _draw_marks() -> void:
	for road in _roads:
		for pass_ in 2:
			for i in range(2, road.size() - 3, 3):
				_marks.draw_line(_on_page(road[i]), _on_page(road[i + 1]).lerp(_on_page(road[i + 2]), 0.6), Color(UI.INK, 0.75) if pass_ == 0 else Color.WHITE, 6.5 if pass_ == 0 else 3.2, true)
	for id: String in _spots:
		var p := _on_page(_spots[id].at)
		var on := id == chosen
		_marks.draw_circle(p, PIN + (6.0 if on else 3.0), UI.INK, true, -1.0, true)
		_marks.draw_circle(p, PIN + (3.0 if on else 0.0), UI.ACCENT if on else UI.TEXT, true, -1.0, true)
		_marks.draw_circle(p, 3.6, UI.GOOD.darkened(0.45) if id == _here else UI.INK, true, -1.0, true)
	var f := UI.font(600)
	for i in REGIONS.size():
		if REGIONS[i].id == "" and not _spots.values().any(func(s: Dictionary) -> bool: return s.region == i):
			var p := _on_page(REGIONS[i].at)
			_marks.draw_style_box(UI.box(Color(UI.INK, 0.45), 9), Rect2(p - Vector2(70, 17), Vector2(140, 34)))
			_marks.draw_string(f, p + Vector2(-70, 7), "Coming later", HORIZONTAL_ALIGNMENT_CENTER, 140, 21, Color(UI.TEXT, 0.88))
