extends Control
## All full-screen pages: loading, showroom menu, settings, countdown lights, pause and results.
## Only builds controls and reports choices; game/main.gd decides what they do.

signal start_requested(mode: String)
signal resume_requested
signal restart_requested
signal menu_requested
signal finish_requested
signal reset_requested
signal paint_changed(i: int)
signal time_changed(i: int)
signal world_picked(id: String)
signal vehicle_picked(id: String)
signal travel_requested(place: int)
signal map_opened
signal point_picked(at: Vector2)
signal point_cleared
signal atlas_opened
signal depart_requested(id: String)
signal journey_picked(id: String, afresh: bool)
signal click
## First start: the choices are made and stored.
signal welcome_done

const Quality := preload("res://game/quality.gd")
const UI := preload("res://ui/apex_ui.gd")
const Parts := preload("res://ui/parts.gd")
const WorldSelect := preload("res://ui/world_select.gd")
const WorldMap := preload("res://ui/world_map.gd")
const JourneyList := preload("res://ui/journey_list.gd")
const TravelMap := preload("res://ui/travel_map.gd")
const Garage := preload("res://ui/garage.gd")
const Worlds := preload("res://game/worlds.gd")
const TOUCH := preload("res://ui/touch_controls.gd")
const CREDITS := """Car model based on "Car Concept" by Eric Chadwick, (c) 2024 Darmstadt Graphics Group GmbH, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Based on a public domain (CC0) model by Unity Fan. Modified: logos removed, geometry optimised, materials replaced. Source: Khronos glTF Sample Assets.

Textures, skies, rocks and plants: Poly Haven, CC0. Typeface: Barlow Condensed, (c) 2017 The Barlow Project Authors, SIL Open Font License 1.1.

Made with Godot Engine, MIT licence. Copyright (c) 2014-present Godot Engine contributors; (c) 2007-2014 Juan Linietsky, Ariel Manzur. Physics: Jolt Physics, MIT licence.

All sound is synthesised for Drive Odyssey."""
## The same as store/PRIVACY_POLICY.md and the page below. Change all three together.
const PRIVACY := """Drive Odyssey does not collect, share or sell any personal data.

The game has no accounts, ads or analytics, and it does not ask for internet access.

Your settings, best laps and ghost laps are saved only on your device. Uninstalling the game or clearing its data deletes them.

If you turn on tilt steering, the game reads your phone's motion sensor to steer. The readings are not saved or sent anywhere.

The game can vibrate your phone. You can turn this off under Sound.

Google Play may collect its own information when you download the game, under Google's privacy policy.

Developer: ROSMOX. Contact: admin@rosmox.com"""
const PRIVACY_PAGE := "https://www.rosmox.com/products/drive-odyssey/privacy-policy"

var page := ""
var _pages := {}
var _time_names := PackedStringArray()
var _bar: Panel
var _bar_text: Label
var _lights: Array[Panel] = []
var _light_box: Control
var _go: Label
var _best: Label
var _tabs := {}
var _tab_btns := {}
var _settings_from := "menu"
var _results_box: VBoxContainer
var _start: Button
var _mode_btns := {}
var _place: Label
var _ride: Label
var _levels: Control
var _worlds: Array[Dictionary] = []
var _world := {}
var _open_world := false
var _trial := false
var _select := WorldSelect.new()
var _world_btn: Button
var _notice: Label
var _notice_t := 0.0
var _time_paint: Callable
var _map := WorldMap.new()
var _map_btn: Button
var _travel := TravelMap.new()
var _travel_from := "worlds"
var _journeys := JourneyList.new()
var _touring := false
var _vehicles: Array[Dictionary] = []
var _map_title: Button
var _map_hint: Label
var _map_from := "pause"
var _point_box: VBoxContainer
var _point_text: Label
var _place_grid: GridContainer
var _restart_btn: Button
var _vehicle := {}
var _vehicle_btn: Button
var _garage := Garage.new()
const TALL := 196.0 ## height of the row of cards

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UI.theme()
	process_mode = PROCESS_MODE_ALWAYS
	_build_loading()
	_build_welcome()
	_fit()
	get_tree().root.size_changed.connect(_fit)

func build(worlds: Array[Dictionary], vehicles: Array[Dictionary]) -> void:
	_worlds = worlds
	_vehicles = vehicles
	_build_menu()
	_build_garage(vehicles)
	_build_worlds()
	_build_travel()
	_build_journeys()
	_build_settings()
	_build_countdown()
	_build_pause()
	_build_map()
	_build_results()
	_fit()

## Called for every world that opens. places: names in the order of the map pins.
func set_world(entry: Dictionary, times: PackedStringArray, is_open: bool, places: PackedStringArray) -> void:
	_world = entry
	_time_names = times
	_open_world = is_open
	_time_paint.call()
	_mode_btns["free"].title = "Free Roam" if is_open else "Free Drive"
	_place.text = entry.name
	_select.set_here(entry.id)
	for c in _place_grid.get_children():
		_place_grid.remove_child(c)
		c.queue_free()
	for i in places.size():
		var b := _btn(places[i], func() -> void: travel_requested.emit(i), "", 27, Vector2(272, 84))
		for st: String in ["normal", "hover", "pressed"]: # room for the number, which looks like its pin on the map
			var room := UI.theme().get_stylebox(st, "Button").duplicate() as StyleBoxFlat
			room.content_margin_left = 66
			b.add_theme_stylebox_override(st, room)
		var n := UI.label(str(i + 1), 24, UI.INK, 700)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.add_theme_stylebox_override("normal", UI.box(UI.ACCENT, 18, Vector2.ZERO))
		n.position = Vector2(16, 24)
		n.size = Vector2(36, 36)
		b.add_child(n)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.clip_text = true
		_place_grid.add_child(b)
	set_trial(_trial, false, _touring)

## Called for every vehicle that is chosen.
func set_vehicle(entry: Dictionary, paints: PackedStringArray, colors: Array[Color]) -> void:
	_vehicle = entry
	_garage.set_vehicle(entry, paints, colors)
	if page == "menu":
		_refresh_menu()

func garage() -> Control:
	return _garage

func world_map() -> Control:
	return _map

func travel_map() -> Control:
	return _travel

func open(p: String) -> void:
	if p == "settings" and page != "settings":
		_settings_from = page
	if p == "travel" and page != "travel":
		_travel_from = page
	if p == "map" and page != "map":
		_map_from = page
	page = p
	for k: String in _pages:
		(_pages[k] as Control).visible = k == p
	match p:
		"menu":
			_refresh_menu()
			_start.grab_focus.call_deferred(true) # for keys and gamepads; no frame until one is used
		"garage":
			_garage.opened()
		"settings":
			show_tab("Controls")
		"pause":
			_pause_at.text = "%s in %s" % [_vehicle.get("name", ""), _world.get("name", "")]
		"map":
			_map_title.text = _world.name
			map_opened.emit()
		"travel":
			atlas_opened.emit()
		"journeys":
			_journeys.refresh(_worlds, _vehicles)
		"worlds":
			_select.focus_choice.call_deferred()

## Back button or Esc. True when a page used it.
func go_back() -> bool:
	if page == "settings":
		click.emit()
		open(_settings_from)
		return true
	if page == "travel":
		click.emit()
		open(_travel_from)
		return true
	if page == "map" and _map_from != "pause": # opened by a tap on the small map
		click.emit()
		resume_requested.emit()
		return true
	if page == "worlds" or page == "map" or page == "garage" or page == "journeys":
		click.emit()
		open("pause" if page == "map" else "menu")
		return true
	return false

func _page(p: String) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.visible = false
	add_child(c)
	_pages[p] = c
	return c

## Every page keeps its content in a "Safe" child that follows the notch-free area.
func _safe(parent: Control) -> Control:
	var c := Control.new()
	c.name = "Safe"
	c.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

func _fit() -> void:
	var r := UI.safe_rect(get_tree()).grow_individual(-20, -10, -20, -10)
	for p: Control in _pages.values():
		var s := p.get_node_or_null("Safe") as Control
		if s:
			s.position = r.position
			s.size = r.size
	_select.fit(r)

func _btn(text: String, cb: Callable, variation: String = "", fs: int = 28, ms: Vector2 = Vector2(0, 88)) -> Button:
	return UI.button(text, func() -> void:
		click.emit()
		cb.call(), variation, fs, ms)

func _shade(parent: Control, from: Color, to: Color, horizontal: bool, anchors: Rect2) -> void:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	tex.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = MOUSE_FILTER_IGNORE
	t.anchor_left = anchors.position.x
	t.anchor_top = anchors.position.y
	t.anchor_right = anchors.end.x
	t.anchor_bottom = anchors.end.y
	parent.add_child(t)

func _wordmark(size_px: int) -> Control:
	var b := HBoxContainer.new()
	b.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_theme_constant_override("separation", int(size_px * 0.22))
	b.add_child(UI.label("DRIVE", size_px, UI.TEXT, 800, 0.18))
	b.add_child(UI.label("ODYSSEY", size_px, UI.ACCENT, 800, 0.18))
	return b

# --- loading ---------------------------------------------------------------------------------------------

const PHOTO := "res://ui/loading/1.jpg"
const PHOTOS := "res://ui/loading/%d.jpg" ## taken by tests/hero_shots.gd
const PHOTO_WORLDS: Array[String] = ["city", "city", "desert", "desert", "circuit", "forest", "hills", "snow", "country"] ## where each was taken
const PHOTO_TIME := 2000 ## ms by the clock: game time runs slower while loading blocks frames
var _photo_order: Array[int] = [0]
var _photo_i := 0 ## the next one in that order
var _photo_from := 0

## Before the loading page opens: the pictures of the world that gets ready come first, then the others.
func loading_for(world: String) -> void:
	if (_pages["loading"] as Control).visible:
		return
	var own: Array[int] = []
	var rest: Array[int] = []
	for k in PHOTO_WORLDS.size():
		var i := (_photo_from + k) % PHOTO_WORLDS.size()
		(own if PHOTO_WORLDS[i] == world else rest).append(i)
	_photo_order = own + rest
	_photo_from = _photo_order[0] + 1 # another one next time
	_photo_i = 0

## A picture over the whole page, in memory only while the page is open.
func _photo(p: Control, dark: float) -> void:
	var bg := ColorRect.new()
	bg.color = UI.INK
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	p.add_child(bg)
	var t := TextureRect.new()
	t.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.modulate = Color.WHITE.darkened(dark)
	t.mouse_filter = MOUSE_FILTER_IGNORE
	p.add_child(t)
	p.visibility_changed.connect(func() -> void: t.texture = load(PHOTO) if p.visible else null)

## Pictures over the whole page that change every two seconds. Only two at a time are in memory, none while the page is closed.
func _slides(p: Control) -> void:
	var bg := ColorRect.new()
	bg.color = UI.INK
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	p.add_child(bg)
	var two: Array[TextureRect] = []
	for i in 2:
		var t := TextureRect.new()
		t.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.mouse_filter = MOUSE_FILTER_IGNORE
		p.add_child(t)
		two.append(t)
	var clock := Timer.new()
	clock.wait_time = 0.05
	var since := [0]
	clock.process_mode = PROCESS_MODE_ALWAYS
	p.add_child(clock)
	var after := func() -> String: return PHOTOS % (_photo_order[_photo_i % _photo_order.size()] + 1)
	clock.timeout.connect(func() -> void:
		var path: String = after.call()
		if Time.get_ticks_msec() - int(since[0]) < PHOTO_TIME or ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
			return # still busy: the picture stays a little longer
		since[0] = Time.get_ticks_msec()
		two[0].texture = two[1].texture
		two[1].texture = ResourceLoader.load_threaded_get(path)
		two[1].modulate.a = 0.0
		var w := clock.create_tween()
		w.tween_property(two[1], "modulate:a", 1.0, 0.45)
		_photo_i += 1
		ResourceLoader.load_threaded_request(after.call()))
	p.visibility_changed.connect(func() -> void:
		if p.visible == not clock.is_stopped():
			return
		if p.visible:
			two[1].texture = load(after.call())
			two[1].modulate.a = 1.0
			_photo_i += 1
			ResourceLoader.load_threaded_request(after.call())
			since[0] = Time.get_ticks_msec()
			clock.start()
		else:
			clock.stop()
			if ResourceLoader.load_threaded_get_status(after.call()) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				ResourceLoader.load_threaded_get(after.call()) # asked for but not shown: let go of it
			two[0].texture = null
			two[1].texture = null)

func _build_loading() -> void:
	var p := _page("loading")
	_slides(p)
	_shade(p, Color(UI.INK, 0.0), Color(UI.INK, 0.92), false, Rect2(0, 0.5, 1, 0.5))
	var low := VBoxContainer.new()
	low.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	low.grow_vertical = GROW_DIRECTION_BEGIN
	low.add_theme_constant_override("separation", 12)
	_safe(p).add_child(low)
	low.add_child(_wordmark(92))
	_bar_text = UI.label("Loading", 28, Color("d3dadb"))
	low.add_child(_bar_text)
	var rail := Panel.new()
	rail.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.2), 4))
	rail.custom_minimum_size.y = 8
	low.add_child(rail)
	_bar = Panel.new()
	_bar.add_theme_stylebox_override("panel", UI.box(UI.ACCENT, 4))
	_bar.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	_bar.anchor_right = 0.0
	_bar.offset_right = 0.0
	rail.add_child(_bar)

func set_progress(p: float, text: String) -> void:
	_bar.anchor_right = clampf(p, 0.0, 1.0)
	_bar_text.text = text

# --- first start -----------------------------------------------------------------------------------------

func _build_welcome() -> void:
	var p := _page("welcome")
	_photo(p, 0.3)
	_shade(p, Color(UI.INK, 0.62), Color(UI.INK, 0.92), false, Rect2(0, 0, 1, 1))
	var mid := VBoxContainer.new()
	mid.set_anchors_and_offsets_preset(PRESET_CENTER)
	mid.grow_horizontal = GROW_DIRECTION_BOTH
	mid.grow_vertical = GROW_DIRECTION_BOTH
	mid.add_theme_constant_override("separation", 22)
	_safe(p).add_child(mid)
	mid.add_child(_wordmark(64))
	mid.add_child(UI.label("Welcome. How should the worlds get ready?", 36, UI.TEXT, 700))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	mid.add_child(row)
	var group := ButtonGroup.new()
	for o: Array in [["start", "Everything at the start", "Recommended", "One longer wait now. After that worlds open faster, and nothing has to get ready while you play."],
			["menu", "Quietly in the menu", "Start sooner", "The other worlds get ready while you are in the menu. If you drive off early, you may have to wait."]]:
		row.add_child(_choice(o[1], o[2], o[3], group, Settings.values["prepare"] == o[0], func() -> void: Settings.set_value("prepare", o[0])))
	mid.add_child(UI.label("You can change this later in Settings, under Display.", 26, Color("c3cdcf"), 500))
	var go := _btn("Continue", func() -> void: welcome_done.emit(), "Primary", 36, Vector2(300, 96))
	go.size_flags_horizontal = SIZE_SHRINK_BEGIN
	mid.add_child(go)

## A large option with an explanation; the chosen one has a bright frame.
func _choice(title: String, tag: String, text: String, group: ButtonGroup, on: bool, cb: Callable) -> Button:
	var b := _btn("", cb, "", 28, Vector2(500, 236))
	b.toggle_mode = true
	b.button_group = group
	b.set_pressed_no_signal(on)
	for st: String in ["normal", "hover"]:
		b.add_theme_stylebox_override(st, UI.box(Color(UI.SOLID, 0.9), 14))
	var frame := UI.box(UI.SOLID, 14)
	frame.set_border_width_all(4)
	frame.border_color = UI.ACCENT
	for st: String in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, frame)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 26)
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 8)
	b.add_child(v)
	v.add_child(UI.label(tag, 24, UI.ACCENT))
	v.add_child(UI.label(title, 36, UI.TEXT, 700))
	var l := UI.label(text, 25, Color("c3cdcf"), 500)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return b

# --- showroom menu ---------------------------------------------------------------------------------------

func _tab(t: String) -> void:
	click.emit()
	open(t)

func _build_menu() -> void:
	var p := _page("menu")
	_shade(p, Color(UI.INK, 0.86), Color(UI.INK, 0.0), false, Rect2(0, 0, 1, 0.2))
	_shade(p, Color(UI.INK, 0.0), Color(UI.INK, 0.92), false, Rect2(0, 0.42, 1, 0.58))
	var s := _safe(p)
	# The open part of the picture changes the vehicle by swiping, as in the garage.
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	stage.offset_top = 90.0
	stage.offset_bottom = -310.0
	stage.gui_input.connect(_garage.swipe)
	s.add_child(stage)
	var tabs := Parts.top_bar(s, _wordmark(44), "menu", _tab)
	_vehicle_btn = tabs["garage"]
	_world_btn = tabs["worlds"]
	# --- at the bottom: what to drive for, and Drive
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	row.grow_vertical = GROW_DIRECTION_BEGIN
	row.custom_minimum_size.y = TALL
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	s.add_child(row)
	for m: Array in [["free", "Free Roam"], ["race", "Race"], ["trial", "Time Trial"], ["journeys", "Journeys"]]:
		var b := Parts.Card.new("res://ui/cards/%s.jpg" % m[0], m[1], "Trips across worlds" if m[0] == "journeys" else "", TALL - 24.0, TALL)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.0
		row.add_child(b)
		if m[0] == "journeys":
			b.pressed.connect(_tab.bind("journeys"))
			continue
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			click.emit()
			_pick_mode(m[0]))
		_mode_btns[m[0]] = b
	_start = _btn("", func() -> void: start_requested.emit(Settings.values["mode"]), "Primary", 46, Vector2(224, TALL))
	var face := VBoxContainer.new()
	face.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.add_theme_constant_override("separation", 4)
	face.mouse_filter = MOUSE_FILTER_IGNORE
	var wheel := TextureRect.new()
	wheel.texture = Parts.icon("drive", 60)
	wheel.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	wheel.modulate = UI.INK
	wheel.mouse_filter = MOUSE_FILTER_IGNORE
	face.add_child(wheel)
	var word := UI.label("Drive", 48, UI.INK, 700)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	face.add_child(word)
	_start.add_child(face)
	row.add_child(_start)
	# --- above it: vehicle and place on the left, choices on the right
	var name_box := VBoxContainer.new()
	name_box.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	name_box.grow_vertical = GROW_DIRECTION_BEGIN
	name_box.offset_bottom = -TALL - 16.0
	name_box.offset_top = name_box.offset_bottom
	name_box.add_theme_constant_override("separation", -6)
	name_box.mouse_filter = MOUSE_FILTER_IGNORE
	s.add_child(name_box)
	_place = UI.label("", 28, Color("d3dadb"))
	name_box.add_child(_place)
	_ride = UI.label("", 62, UI.TEXT, 700)
	name_box.add_child(_ride)
	_best = UI.label("", 24, Color("c3cdcf"), 500)
	name_box.add_child(_best)
	var right := HBoxContainer.new()
	right.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	right.grow_horizontal = GROW_DIRECTION_BEGIN
	right.grow_vertical = GROW_DIRECTION_BEGIN
	right.offset_bottom = -TALL - 18.0
	right.offset_top = right.offset_bottom
	right.add_theme_constant_override("separation", 18)
	s.add_child(right)
	_levels = _segment("race_level", ["Easy", "Normal", "Hard"], [0, 1, 2], _refresh_menu, 106.0)
	right.add_child(_levels)
	var time: Array = _stepper(func() -> PackedStringArray: return _time_names, _time_now, func(i: int) -> void:
		Settings.set_time_of(_world.id, i)
		time_changed.emit(i))
	_time_paint = time[1]
	right.add_child(time[0])
	_notice = UI.label("", 26)
	_notice.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, 0.92), 10, Vector2(24, 14)))
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size.x = 440
	_notice.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_notice.grow_horizontal = GROW_DIRECTION_BEGIN
	_notice.offset_top = 90
	_notice.hide()
	s.add_child(_notice)

func _time_now() -> int:
	return Settings.time_of(_world.id, Worlds.default_time(_world, _time_names)) if not _world.is_empty() else 0

## Something the player should know, shown on the menu for a while.
func notice(text: String, seconds: float = 8.0) -> void:
	_notice.text = text
	_notice.visible = not text.is_empty()
	_notice_t = seconds

func _process(dt: float) -> void:
	if _notice_t > 0.0 and page == "menu":
		_notice_t -= dt
		if _notice_t <= 0.0:
			_notice.hide()

func _pick_mode(m: String) -> void:
	Settings.set_value("mode", m)
	_refresh_menu()

func _refresh_menu() -> void:
	var can_race: bool = _vehicle.get("trial", true)
	var rivals: bool = _world.get("race") != null
	var free: Button = _mode_btns["free"]
	var race: Button = _mode_btns["race"]
	var lap: Button = _mode_btns["trial"]
	lap.disabled = not can_race
	race.disabled = not rivals
	free.note = "Go anywhere, no clock" if _open_world else "Learn the road, no clock"
	race.note = "Up to five rivals" if rivals else "Not in this world"
	lap.note = "Beat your own ghost" if can_race else "Not with this vehicle"
	var m: String = Settings.values["mode"]
	if (m == "trial" and not can_race) or (m == "race" and not rivals):
		m = "free"
	_levels.visible = m == "race"
	for k: String in _mode_btns:
		_mode_btns[k].mark(k == m)
	_place.text = _world.get("name", "")
	_ride.text = _vehicle.get("name", "")
	if m == "race":
		var r := Settings.race_best(_world.id, _vehicle.get("id", "car"), Settings.values["race_level"])
		_best.text = "Best race  %s in %s" % [UI.place_text(int(r.place)), UI.lap_text(r.time)] if not r.is_empty() else "No race finished yet"
		return
	var b := Settings.best_of(_world.id, _vehicle.get("id", "car")) if not _world.is_empty() else 0.0
	_best.text = "Best lap  " + UI.lap_text(b) if b > 0.0 else "No lap time set yet"

## [the control, a Callable that shows the current value again]. now() gives the index, pick(i) stores a new one.
func _stepper(names: Callable, now: Callable, pick: Callable) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.74), 12, Vector2(0, 0)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	p.add_child(h)
	var name_l := UI.label("", 28)
	name_l.custom_minimum_size = Vector2(168, 76)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	var show := func() -> void:
		var all: PackedStringArray = names.call()
		var i := clampi(now.call(), 0, maxi(all.size() - 1, 0))
		name_l.text = all[i] if i < all.size() else "-"
	var move := func(d: int) -> void:
		pick.call(posmod(int(now.call()) + d, maxi((names.call() as PackedStringArray).size(), 1)))
		show.call()
	for d: int in [-1, 1]:
		var b := _btn("", func() -> void: move.call(d), "Tab", 28, Vector2(72, 76))
		Parts.with_icon(b, "left" if d < 0 else "right", 32)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = "Earlier time of day" if d < 0 else "Later time of day"
		h.add_child(b)
		if d < 0:
			h.add_child(name_l)
	show.call()
	return [p, show]

# --- garage ----------------------------------------------------------------------------------------------

func _build_garage(vehicles: Array[Dictionary]) -> void:
	var p := _page("garage")
	p.add_child(_garage.veil)
	_shade(p, Color(UI.INK, 0.86), Color(UI.INK, 0.0), false, Rect2(0, 0, 1, 0.2))
	_shade(p, Color(UI.INK, 0.86), Color(UI.INK, 0.0), true, Rect2(0, 0, 0.46, 1))
	_shade(p, Color(UI.INK, 0.0), Color(UI.INK, 0.92), false, Rect2(0, 0.55, 1, 0.45))
	var s := _safe(p)
	_garage.build(vehicles)
	s.add_child(_garage)
	Parts.top_bar(s, _wordmark(44), "garage", _tab)
	_garage.click.connect(func() -> void: click.emit())
	_garage.drive.connect(func() -> void: start_requested.emit(Settings.values["mode"]))
	_garage.picked.connect(func(id: String) -> void: vehicle_picked.emit(id))
	_garage.paint_changed.connect(func(i: int) -> void:
		Settings.set_paint_of(_vehicle.id, i)
		paint_changed.emit(i))

# --- world picker ----------------------------------------------------------------------------------------

func _build_worlds() -> void:
	var p := _page("worlds")
	_select.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_select.build(_worlds)
	_select.click.connect(func() -> void: click.emit())
	_select.picked.connect(func(id: String) -> void: world_picked.emit(id))
	p.add_child(_select)
	_shade(p, Color(UI.INK, 0.9), Color(UI.INK, 0.0), false, Rect2(0, 0, 1, 0.2))
	var s := _safe(p)
	Parts.top_bar(s, _wordmark(44), "worlds", _tab)
	_select.road_map.connect(_tab.bind("travel"))

# --- travel map ------------------------------------------------------------------------------------------

func _build_travel() -> void:
	var p := _page("travel")
	var bg := ColorRect.new()
	bg.color = Color(UI.INK, 0.95)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	p.add_child(bg)
	var s := _safe(p)
	Parts.header(s, "Travel map", go_back)
	_travel.build(_worlds)
	_travel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_travel.offset_top = 88
	_travel.click.connect(func() -> void: click.emit())
	_travel.start_requested.connect(func(id: String) -> void: depart_requested.emit(id))
	s.add_child(_travel)

# --- journeys --------------------------------------------------------------------------------------------

func _build_journeys() -> void:
	var p := _page("journeys")
	var bg := ColorRect.new()
	bg.color = Color(UI.INK, 0.95)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	p.add_child(bg)
	var s := _safe(p)
	Parts.header(s, "Journeys", go_back)
	_journeys.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_journeys.offset_top = 88
	_journeys.click.connect(func() -> void: click.emit())
	_journeys.picked.connect(func(id: String, afresh: bool) -> void: journey_picked.emit(id, afresh))
	s.add_child(_journeys)

func journey_list() -> Control:
	return _journeys

# --- settings --------------------------------------------------------------------------------------------

func _build_settings() -> void:
	var p := _page("settings")
	var bg := ColorRect.new()
	bg.color = Color(UI.INK, 0.95)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	p.add_child(bg)
	var s := _safe(p)
	var side := VBoxContainer.new()
	side.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	side.offset_top = 96
	side.custom_minimum_size.x = 250
	side.add_theme_constant_override("separation", 6)
	s.add_child(side)
	Parts.header(s, "Settings", go_back)
	for t: Array in [["Controls", "wheel"], ["Driving", "car"], ["Display", "display"], ["Sound", "sound"], ["Credits", "info"], ["Privacy", "shield"]]:
		var b := _btn(t[0], func() -> void: show_tab(t[0]), "Side", 30, Vector2(0, 78))
		Parts.with_icon(b, t[1], 30)
		b.add_theme_constant_override("h_separation", 16)
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		side.add_child(b)
		_tab_btns[t[0]] = b
	for t: String in _tab_btns:
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		v.offset_left = 290
		v.add_theme_constant_override("separation", 8)
		s.add_child(v)
		_tabs[t] = v
	var k: VBoxContainer = _tabs["Controls"]
	var tilt_row := _row("Tilt centre", _btn("Set current angle as straight", func() -> void: Settings.set_value("tilt_zero", TOUCH.tilt_angle()), "", 26, Vector2(420, 84)))
	var turn_row := _row("Tilt direction", _segment("tilt_invert", ["Normal", "Reversed"], [false, true], func() -> void: Settings.set_value("tilt_zero", 0.0)))
	var tilt_only := func() -> void:
		tilt_row.visible = Settings.values["control"] == "tilt"
		turn_row.visible = tilt_row.visible
	k.add_child(_row("Steering", _segment("control", ["Wheel", "Arrows", "Tilt"], ["wheel", "buttons", "tilt"], tilt_only)))
	k.add_child(_row("Steering side", _segment("steer_side", ["Left", "Right"], ["left", "right"])))
	k.add_child(_row("Steering sensitivity", _slider("steer_sens", 0.6, 1.6)))
	k.add_child(tilt_row)
	k.add_child(turn_row)
	tilt_only.call()
	var d: VBoxContainer = _tabs["Driving"]
	d.add_child(_row("Gearbox", _segment("auto_gears", ["Automatic", "Manual"], [true, false]), "Manual gives you gear buttons"))
	d.add_child(_row("Anti-lock brakes", _switch("abs"), "Keeps the wheels turning when you brake hard"))
	d.add_child(_row("Traction control", _switch("tc"), "Less wheelspin when you pull away"))
	d.add_child(_row("Stability control", _switch("esc"), "Helps to catch a slide"))
	d.add_child(_row("Traffic", _switch("traffic"), "Other cars and bikes in Free Roam and journeys"))
	var g: VBoxContainer = _tabs["Display"]
	g.add_child(_row("Graphics quality", _segment("quality", ["Auto", "Low", "Medium", "High"] + (["Ultra"] if Quality.can_ultra() else []), [-1, 0, 1, 2, 3]), "Auto picks the best level for your phone"))
	g.add_child(_row("Frame rate", _segment("fps", Quality.rates().map(func(r: int) -> String: return "%d fps" % r), Quality.rates()), "Higher is smoother, but warms the phone"))
	g.add_child(_row("Prepare worlds", _segment("prepare", ["At the start", "In the menu"], ["start", "menu"]), "When the other worlds get ready"))
	g.add_child(_row("Speed units", _segment("units_kmh", ["km/h", "mph"], [true, false])))
	g.add_child(_row("Frame rate counter", _switch("show_fps")))
	g.add_child(_row("Camera shake", _switch("camera_shake")))
	g.add_child(_row("Keep vehicle clean", _switch("keep_clean"), "No dust or mud on the paint"))
	var a: VBoxContainer = _tabs["Sound"]
	a.add_child(_row("Volume", _slider("master_vol", 0.0, 1.0)))
	a.add_child(_row("Engine level", _slider("engine_vol", 0.0, 1.0)))
	a.add_child(_row("Vibration", _switch("haptics"), "Bumps and kerbs you can feel"))
	var c := UI.label(CREDITS, 26, UI.TEXT, 500)
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	c.add_theme_stylebox_override("normal", UI.box(Color(1, 1, 1, 0.055), 12, Vector2(24, 18)))
	(_tabs["Credits"] as VBoxContainer).add_child(c)
	var policy := UI.label(PRIVACY, 24, UI.TEXT, 500)
	policy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	policy.size_flags_horizontal = SIZE_EXPAND_FILL
	policy.add_theme_stylebox_override("normal", UI.box(Color(1, 1, 1, 0.055), 12, Vector2(24, 18)))
	(_tabs["Privacy"] as VBoxContainer).add_child(policy)
	# opens in the phone's browser; the game itself stays offline
	var web := _btn("Read it online", func() -> void: OS.shell_open(PRIVACY_PAGE), "", 26, Vector2(300, 80))
	web.size_flags_horizontal = SIZE_SHRINK_BEGIN
	(_tabs["Privacy"] as VBoxContainer).add_child(web)

func show_tab(t: String) -> void:
	for k: String in _tabs:
		(_tabs[k] as Control).visible = k == t
		(_tab_btns[k] as Button).set_pressed_no_signal(k == t)

func _row(title: String, control: Control, note: String = "") -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.055), 12, Vector2(22, 0)))
	p.custom_minimum_size.y = 86
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -4)
	h.add_child(v)
	v.add_child(UI.label(title, 30))
	if not note.is_empty():
		v.add_child(UI.label(note, 22, UI.MUTED, 500))
	control.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(control)
	return p

func _switch(key: String) -> Control:
	var b := Parts.Switch.new(Settings.values[key])
	b.toggled.connect(func(on: bool) -> void:
		click.emit()
		Settings.set_value(key, on))
	return b

## One choice of several, side by side. wide: least width of each.
func _segment(key: String, names: Array, vals: Array, after: Callable = Callable(), wide: float = 116.0) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.74), 12, Vector2(4, 4)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	p.add_child(h)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := _btn(names[i], func() -> void:
			Settings.set_value(key, vals[i])
			if after.is_valid():
				after.call(), "Seg", 27, Vector2(wide, 68))
		b.toggle_mode = true
		b.button_group = group
		b.set_pressed_no_signal(Settings.values[key] == vals[i])
		h.add_child(b)
	return p

func _slider(key: String, lo: float, hi: float) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.custom_minimum_size = Vector2(440, 76)
	s.set_value_no_signal(Settings.values[key])
	var l := UI.label("%d%%" % roundi(s.value * 100.0), 28)
	l.custom_minimum_size.x = 84
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		l.text = "%d%%" % roundi(v * 100.0)
		Settings.set_value(key, v))
	h.add_child(s)
	h.add_child(l)
	return h

# --- countdown -------------------------------------------------------------------------------------------

func _build_countdown() -> void:
	var p := _page("countdown")
	_light_box = PanelContainer.new()
	_light_box.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.86), 24, Vector2(26, 18)))
	_light_box.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_light_box.grow_horizontal = GROW_DIRECTION_BOTH
	_light_box.offset_top = 126 # over the cars on the grid, under the buttons
	p.add_child(_light_box)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	_light_box.add_child(h)
	for i in 5:
		var l := Panel.new()
		l.custom_minimum_size = Vector2(66, 66)
		h.add_child(l)
		_lights.append(l)
	_go = UI.label("GO", 130, UI.TEXT, 800, 0.18)
	_go.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_go.grow_horizontal = GROW_DIRECTION_BOTH
	_go.offset_top = 170
	_go.add_theme_constant_override("outline_size", 14)
	_go.add_theme_color_override("font_outline_color", Color(UI.INK, 0.8))
	p.add_child(_go)

## n = 0..5 red lights; 6 = lights out.
func set_lights(n: int) -> void:
	_light_box.visible = n < 6
	_go.visible = n >= 6
	for i in 5:
		_lights[i].add_theme_stylebox_override("panel", UI.box(UI.BAD if i < n else UI.RAISED, 33))

# --- pause and results -----------------------------------------------------------------------------------

var _finish_btn: Button
var _pause_at: Label

func _build_pause() -> void:
	var p := _page("pause")
	_shade(p, Color(UI.INK, 0.94), Color(UI.INK, 0.35), true, Rect2(0, 0, 1, 1))
	var s := _safe(p)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	v.custom_minimum_size.x = 580
	v.add_theme_constant_override("separation", 12)
	s.add_child(v)
	v.add_child(UI.label("Paused", 60, UI.TEXT, 700))
	_pause_at = UI.label("", 27, Color("c3cdcf"), 500)
	v.add_child(_pause_at)
	var go := _btn("Resume", func() -> void: resume_requested.emit(), "Primary", 40, Vector2(0, 100))
	go.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(Parts.with_icon(go, "play", 38))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	_map_btn = _tile("Map", "pin", func() -> void: open("map"))
	_restart_btn = _tile("Restart", "again", func() -> void: restart_requested.emit())
	_finish_btn = _tile("Finish session", "flag", func() -> void: finish_requested.emit())
	for b: Button in [_map_btn, _tile("Travel map", "route", func() -> void: open("travel")), _restart_btn,
			_tile("Reset to road", "road", func() -> void: reset_requested.emit()), _finish_btn,
			_tile("Settings", "settings", func() -> void: open("settings")), _tile("Main menu", "home", func() -> void: menu_requested.emit())]:
		grid.add_child(b)

func _tile(text: String, icon: String, cb: Callable) -> Button:
	var b := Parts.with_icon(_btn(text, cb, "", 29, Vector2(284, 88)), icon, 32)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_constant_override("h_separation", 16)
	return b

func set_trial(on: bool, race: bool = false, journey: bool = false) -> void:
	_trial = on
	_touring = journey
	_finish_btn.visible = on
	on = on or race
	_restart_btn.text = "Back to the last stop" if journey else "Restart race" if race else "Back to the start" if _open_world and not on else "Restart"
	_place_grid.visible = _open_world and not on and not journey
	_map_hint.text = "Tap the map to set a point and drive there." + (" The journey goes on meanwhile." if journey else (" The race goes on: the marked road is its route." if race else " The marked road is the Time Trial route.") if on else " Or press a place to be there at once." if _open_world else "")

# --- full map --------------------------------------------------------------------------------------------

func _build_map() -> void:
	var p := _page("map")
	var bg := ColorRect.new()
	bg.color = Color(UI.INK, 0.95)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	p.add_child(bg)
	var s := _safe(p)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	v.offset_top = 88
	v.custom_minimum_size.x = 554
	v.add_theme_constant_override("separation", 14)
	s.add_child(v)
	_map_title = Parts.header(s, "Map", go_back)
	_map_hint = UI.label("", 26, Color("c3cdcf"), 500)
	_map_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_map_hint)
	_place_grid = GridContainer.new()
	_place_grid.columns = 2
	_place_grid.add_theme_constant_override("h_separation", 10)
	_place_grid.add_theme_constant_override("v_separation", 10)
	v.add_child(_place_grid)
	_point_box = VBoxContainer.new()
	_point_box.add_theme_constant_override("separation", 10)
	_point_text = UI.label("", 28, UI.ACCENT, 700)
	_point_text.clip_text = true
	_point_box.add_child(_point_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var go := Parts.with_icon(_btn("Drive there", func() -> void: resume_requested.emit(), "Primary", 32, Vector2(352, 84)), "play", 32)
	row.add_child(go)
	row.add_child(_btn("Remove", func() -> void: point_cleared.emit(), "", 29, Vector2(192, 84)))
	_point_box.add_child(row)
	_point_box.hide()
	v.add_child(_point_box)
	_map.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_map.offset_left = 586
	_map.point_picked.connect(func(at: Vector2) -> void:
		click.emit()
		point_picked.emit(at))
	s.add_child(_map)
	for q: Array in [["+", 1.6, 0], ["-", 1.0 / 1.6, 1]]:
		var z := _btn(q[0], func() -> void: _map.zoom_by(q[1]), "", 44, Vector2(78, 78))
		z.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
		z.position = Vector2(-94, 16 + 88 * int(q[2]))
		_map.add_child(z)

## The point set on the map, "" for none.
func set_point(text: String) -> void:
	_point_text.text = text
	_point_box.visible = not text.is_empty()

func _build_results() -> void:
	var p := _page("results")
	_shade(p, Color(UI.INK, 0.95), Color(UI.INK, 0.30), true, Rect2(0, 0, 1, 1))
	var s := _safe(p)
	_results_box = VBoxContainer.new()
	_results_box.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	_results_box.custom_minimum_size.x = 860
	_results_box.add_theme_constant_override("separation", 7)
	s.add_child(_results_box)

func _result_title(text: String, note: String, bright: bool) -> void:
	for c in _results_box.get_children():
		c.queue_free()
	_results_box.add_child(UI.label(text, 68, UI.ACCENT if bright else UI.TEXT, 700))
	_results_box.add_child(UI.label(note, 34, UI.TEXT))

## One line of a table. cells: [text, width], a width of 0 takes what is left. mine: yellow; high: height.
func _line(cells: Array, mine: bool, high: float, color: Color = UI.TEXT, px: int = 30) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.ACCENT if mine else Color(1, 1, 1, 0.075 if px == 30 else 0.0), 10, Vector2(22, 0)))
	p.custom_minimum_size.y = high
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	for i in cells.size():
		var l := UI.label(cells[i][0], px, UI.INK if mine else color, 700 if mine or i == 0 else 600)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = SIZE_FILL
		l.custom_minimum_size.x = cells[i][1]
		if cells[i][1] == 0:
			l.size_flags_horizontal = SIZE_EXPAND_FILL
		elif i > 0:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(l)
	_results_box.add_child(p)

## rows: from game/race.gd. record: the best result was beaten.
func show_race(rows: Array[Dictionary], record: bool) -> void:
	var mine: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r.you)[0]
	_result_title("You won" if mine.place == 1 else "You finished " + UI.place_text(mine.place), "%s  %s" % ["New best result" if record else "Your time", UI.lap_text(mine.time)], mine.place == 1)
	for r in rows:
		_line([[str(r.place), 40], [r.name, 0], [UI.lap_text(r.time), 150], ["+%.1f s" % r.gap if r.place > 1 else "", 130]], r.you, 56.0)
	_result_buttons("Race again")
	open("results")

## rows: [label, value]. record: the best so far.
func show_journey(title: String, rows: Array[Array], record: bool) -> void:
	_result_title("Journey complete", title + ("   Your best so far" if record else ""), true)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_results_box.add_child(grid)
	for r in rows:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UI.box(Color(1, 1, 1, 0.075), 12, Vector2(22, 12)))
		p.size_flags_horizontal = SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		p.add_child(v)
		v.add_child(UI.label(r[1], 50, UI.TEXT, 700))
		v.add_child(UI.label(r[0], 25, Color("c3cdcf"), 500))
		grid.add_child(p)
	_result_buttons("Drive it again")
	open("results")

func _result_buttons(again: String) -> void:
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	_results_box.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(Parts.with_icon(_btn(again, func() -> void: restart_requested.emit(), "Primary", 36, Vector2(330, 100)), "again", 36))
	row.add_child(Parts.with_icon(_btn("Main menu", func() -> void: menu_requested.emit(), "", 30, Vector2(250, 100)), "home", 32))
	_results_box.add_child(row)

func show_results(laps: Array[Dictionary], best: float) -> void:
	var new_best := laps.any(func(l: Dictionary) -> bool: return l.best)
	_result_title("New best lap" if new_best else "Session results", "Best  " + UI.lap_text(best), new_best)
	if laps.is_empty():
		var none := UI.label("No full lap completed. Cross the line twice to set a time.", 28, Color("c3cdcf"), 500)
		_results_box.add_child(none)
	else:
		_line([["", 90], ["Time", 150], ["Sector 1", 100], ["Sector 2", 100], ["Sector 3", 100], [" ", 0], ["", 110]], false, 30.0, Color("c3cdcf"), 23)
	var first := maxi(0, laps.size() - 7)
	for i in range(first, laps.size()):
		var l := laps[i]
		var top: bool = l.valid and is_equal_approx(l.time, best)
		var cells := [["Lap %d" % (i + 1), 90], [UI.lap_text(l.time), 150]]
		for k in 3:
			cells.append(["%.2f" % l.splits[k], 100])
		cells.append([" ", 0])
		cells.append(["Best" if top else "Invalid" if not l.valid else UI.delta_text(l.diff) if l.diff != 0.0 else "", 110])
		_line(cells, top, 46.0, UI.TEXT if l.valid else UI.MUTED)
	_result_buttons("Drive again")
	open("results")
