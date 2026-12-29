extends Control
## Driving display. Split into small layers; each redraws only when what it shows has changed.

const UI := preload("res://ui/apex_ui.gd")
const RoadMap := preload("res://ui/road_map.gd")
const RING := preload("res://ui/rev_ring.gdshader")
const RING_R := 122.0
const RING_REACH := 132.0
## Open-world map: canvas units per metre standing still and at speed.
const ZOOM_NEAR := 0.46
const ZOOM_FAR := 0.27
## Closer in a race, to tell the cars of a pack apart.
const RACE_ZOOM := 1.8

## The small map has another place or size.
signal map_moved(r: Rect2)

var car: RigidBody3D
var timer: RefCounted
var timing := false
## The race going on (game/race.gd), or null.
var race: Node3D
## The journey going on (game/journey.gd), or null.
var journey: RefCounted
## Without touch controls there are no pedals to look at, so small bars show the inputs instead.
var touch := false

class Layer extends Node2D:
	var painter: Callable
	func _draw() -> void:
		painter.call(self)

var _ring := ColorRect.new()
var _ring_mat := ShaderMaterial.new()
var _dial := Layer.new()
var _speed := Layer.new()
var _bars := Layer.new()
var _lamps := Layer.new()
var _lap := Layer.new()
var _delta := Layer.new()
var _map := Layer.new()
var _me := Layer.new()
var _rival := Layer.new()
## One dot per rival of a race on each of the two maps.
var _dots: Array[Layer] = []
var _open_dots: Array[Layer] = []
var _msg := Label.new()
var _fps := Label.new()
var _flash := false
var _gear := -99
var _kmh := -1
var _rpm := 0.0
var _bar_vals := Vector3(-9, -9, -9)
var _nitro := 1.0
var _nitro_on := true
var _lamp_bits := -1
var _lap_tick := 0.0
var _slow := 0.0
var _msg_t := 0.0
var _split_text := ""
var _split_good := true
var _split_t := 0.0
var _map_pts := PackedVector2Array()
var _map_scale := 1.0
var _map_off := Vector2.ZERO
var _top_rpm := 8000.0
var _rpm_step := 1000.0
## Open worlds: one ready-made road mesh inside a clipping frame. Driving only moves, turns and scales it.
var _open := false
var _frame := Control.new()
var _net := MeshInstance2D.new()
var _route := MeshInstance2D.new()
var _open_me := Layer.new()
var _open_rival := Layer.new()
var _guide := MeshInstance2D.new()
var _spot := Layer.new()
var _goal := Layer.new()
var _arrow := Layer.new()
var _aboard := Layer.new()
var _goal_w := 600.0
var _goal_seen := -1
var _goal_dist := ""
var _goal_hold := -1.0
var _aboard_text := ""
var _goal_tick := 0.0
var _zoom := ZOOM_NEAR
var _view := Transform2D()
var _t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_dial.painter = _draw_dial
	_ring_mat.shader = RING
	_ring.material = _ring_mat
	_ring.mouse_filter = MOUSE_FILTER_IGNORE
	_ring.size = Vector2.ONE * 316.0
	add_child(_ring)
	_speed.painter = _draw_speed
	_bars.painter = _draw_bars
	_lamps.painter = _draw_lamps
	_lap.painter = _draw_lap
	_delta.painter = _draw_delta
	_map.painter = _draw_map
	_me.painter = _draw_me
	_open_me.painter = _draw_me
	_rival.painter = _draw_rival
	_open_rival.painter = _draw_rival
	_goal.painter = _draw_goal
	_arrow.painter = _draw_arrow
	_aboard.painter = _draw_aboard
	_spot.painter = _draw_spot
	for l: Layer in [_dial, _speed, _bars, _lamps, _lap, _delta, _map, _goal, _aboard]:
		add_child(l)
	_goal.add_child(_arrow)
	_goal.hide()
	_aboard.hide()
	_spot.hide()
	for i in 5:
		for into: Array in [[_dots, _map], [_open_dots, _frame]]:
			var dot := Layer.new()
			dot.painter = _draw_dot
			dot.hide()
			(into[0] as Array[Layer]).append(dot)
			(into[1] as Node).add_child(dot)
	_map.add_child(_rival)
	_map.add_child(_me)
	_frame.clip_contents = true
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_frame.draw.connect(func() -> void: _frame.draw_style_box(_glass(), Rect2(Vector2.ZERO, _frame.size)))
	_frame.hide()
	add_child(_frame)
	var m := RoadMap.material(8.0, 5.0, 17.0)
	for n: Node2D in [_net, _route, _guide, _spot, _open_rival, _open_me]:
		if n is MeshInstance2D:
			n.material = m
		_frame.add_child(n)
	for dot in _open_dots:
		_frame.move_child(dot, -1) # over the roads
	_frame.move_child(_open_me, -1) # and the player over everybody
	_open_me.scale = Vector2.ONE * 1.3
	var bigger := Layer.new()
	bigger.painter = func(n: Node2D) -> void: _draw_bigger(n, _frame.size)
	_frame.add_child(bigger)
	_frame.resized.connect(bigger.queue_redraw)
	for l: Label in [_msg, _fps]:
		l.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(l)
	_msg.add_theme_font_override("font", UI.font(700))
	_msg.add_theme_font_size_override("font_size", 38)
	_msg.add_theme_stylebox_override("normal", UI.box(UI.PLATE, 4, Vector2(28, 8)))
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.hide()
	_fps.add_theme_font_override("font", UI.font(600))
	_fps.add_theme_font_size_override("font_size", 22)
	_fps.add_theme_stylebox_override("normal", UI.box(UI.PLATE, 3, Vector2(10, 3)))
	get_tree().root.size_changed.connect(layout)
	layout()

## The vehicle to show, and again whenever another one is chosen.
func set_car(c: RigidBody3D) -> void:
	car = c
	# The scale ends on the first whole step past the limiter: thousands, or five hundreds for a diesel.
	_rpm_step = 1000.0 if car.redline > 4000.0 else 500.0
	_top_rpm = ceilf(maxf(car.redline, 1000.0) * 1.02 / _rpm_step) * _rpm_step
	_ring_mat.set_shader_parameter("red_from", car.redline * 0.945 / _top_rpm)
	_rpm = car.rpm
	_gear = -99
	_dial.queue_redraw()

func setup(t: RefCounted) -> void:
	timer = t
	timer.sector_done.connect(func(i: int, time: float, diff: float) -> void:
		_split_text = "S%d  %.2f" % [i + 1, time] + ("  " + UI.delta_text(diff) if diff != 0.0 else "")
		_split_good = diff <= 0.0
		_split_t = 3.5
		_delta.queue_redraw())
	timer.invalidated.connect(func(why: String) -> void:
		if timing:
			message(why + ": lap will not count", 2.5, UI.BAD))
	layout()

## A closed circuit shows its whole outline. An open world passes its road mesh and shows the part around the car.
func set_world(points: PackedVector2Array, net: ArrayMesh = null, route: ArrayMesh = null) -> void:
	_open = net != null
	_map_pts = points
	_net.mesh = net
	_route.mesh = route
	_map.visible = not _open
	_frame.visible = _open
	_msg.hide()
	layout()

func set_timing(on: bool) -> void:
	timing = on
	_route.visible = on
	_lap.visible = on
	_delta.visible = on
	_split_t = 0.0
	layout()

## Place, laps and rivals instead of lap times. null puts the display back.
func set_race(r: Node3D) -> void:
	race = r
	_route.visible = timing or race != null
	_lap.visible = timing or race != null
	_open_me.scale = Vector2.ONE * (1.0 if race != null else 1.3)
	for i in _dots.size():
		_dots[i].visible = race != null and i < race.rivals.size()
		_open_dots[i].visible = _dots[i].visible
	layout()

## Next goal, way and distance. null puts the display back.
func set_journey(j: RefCounted) -> void:
	journey = j
	_goal_seen = -1
	_goal_hold = -1.0
	_aboard_text = ""
	_goal_dist = ""
	_guide.mesh = null
	for n: CanvasItem in [_goal, _guide, _spot]:
		n.visible = j != null
	_aboard.visible = j != null and not str(j.status()).is_empty()
	layout()

## Without touch controls the level is a bar under the pedals; with them it is on the button itself.
func set_nitro_on(on: bool) -> void:
	_nitro_on = on
	_bars.queue_redraw()

func layout() -> void:
	var s := UI.safe_rect(get_tree())
	var mid := roundf(get_tree().root.get_visible_rect().size.x * 0.5)
	var hub := Vector2(s.end.x - UI.GAUGE.x * 0.5, s.position.y + RING_R + 10.0)
	_ring.position = hub - _ring.size * 0.5
	for l: Layer in [_dial, _speed, _bars, _lamps]:
		l.position = hub
	_bars.visible = not touch
	# Under the row of buttons, the map and the message, whose places depend on the width of the screen.
	_delta.position = Vector2(mid, s.position.y - 10.0)
	_lap.position = s.position
	var panel := timing or race != null
	# Free Roam has no lap panel, so the map takes its corner and can be bigger.
	var corner := s.position + Vector2(300.0 if panel else 0.0, 0.0)
	_fps.position = Vector2(s.position.x, s.position.y + 172)
	if _open:
		_frame.size = Vector2(200, 160) if panel else Vector2(286, 206)
		_frame.position = corner
		if not panel:
			_fps.position.y = s.position.y + 216
		_open_me.position = _frame.size * 0.5
		_frame.queue_redraw()
		if journey != null and not panel:
			# Between the map and the row of buttons, above the messages.
			_goal.position = s.position + Vector2(_frame.size.x + 12.0, 0.0)
			_goal_w = clampf(s.end.x - UI.GAUGE.x - (50.0 * 3.0 + 16.0) * UI.dp(get_tree()) - 10.0 - _goal.position.x, 380.0, 640.0)
			_aboard.position = s.position + Vector2(0.0, _frame.size.y + 5.0)
			_fps.position.y = _aboard.position.y + 34
	elif _map_pts.size() > 2:
		var box := Rect2(_map_pts[0], Vector2.ZERO)
		for p in _map_pts:
			box = box.expand(p)
		var room := Vector2(196, 150)
		_map_scale = minf(room.x / maxf(box.size.x, 1.0), room.y / maxf(box.size.y, 1.0))
		_map_off = -box.get_center() * _map_scale + room * 0.5
		_map.position = corner + Vector2(12, 8)
	if journey != null and (panel or not _open):
		# The lap panel takes that room: under it and the map.
		_goal.position = s.position + Vector2(0.0, 172.0)
		_goal_w = 520.0
		_fps.position.y = _goal.position.y + 68
	_arrow.position = Vector2(34, 31)
	map_moved.emit(map_rect())
	for l: Node in get_children():
		if l is Layer:
			(l as Layer).queue_redraw()

func map_rect() -> Rect2:
	return _frame.get_rect() if _open else Rect2(_map.position + Vector2(-12, -8), Vector2(220, 166))

## Canvas rectangles of what stands along the top, for tests. The message is as wide as `text` makes it.
func rects(text: String = "Wrong way") -> Dictionary:
	var panel := timing or race != null
	var o := {"map": map_rect()}
	if panel:
		o["panel"] = Rect2(_lap.position, Vector2(286, 160))
	if timing:
		o["delta"] = Rect2(_delta.position + Vector2(-62, 178), Vector2(360, 42))
	if journey != null:
		o["goal"] = Rect2(_goal.position, Vector2(_goal_w, 62))
		if _aboard.visible:
			o["aboard"] = Rect2(_aboard.position, Vector2(286, 30))
	message(text, 0.1)
	o["message"] = Rect2(_msg.position, _msg.get_combined_minimum_size())
	return o

func message(text: String, seconds: float = 2.0, color: Color = UI.TEXT) -> void:
	if _msg.text != text or not _msg.visible:
		_msg.text = text
		_msg.add_theme_color_override("font_color", color)
		_msg.reset_size()
		var wide := _msg.get_combined_minimum_size().x
		# Under the plate of a journey, whose messages are longer; else in the middle.
		_msg.position = Vector2(_goal.position.x + (_goal_w - wide) * 0.5 if journey != null and _open and not (timing or race != null) else (size.x - wide) * 0.5, 84)
		_msg.show()
	_msg_t = seconds

func _process(dt: float) -> void:
	if car == null or not is_visible_in_tree():
		return
	_t += dt
	_rpm = lerpf(_rpm, car.rpm, 1.0 - exp(-dt * 22.0))
	var flash: bool = _rpm > car.redline * 0.955 and fmod(_t, 0.12) < 0.06 and car.gear > 0
	_ring_mat.set_shader_parameter("rev", clampf(_rpm / _top_rpm, 0.0, 1.0))
	if flash != _flash:
		_flash = flash
		_ring_mat.set_shader_parameter("flash", 1.0 if flash else 0.0)
	var k := 3.6 if Settings.values["units_kmh"] else 2.23694
	var kmh := int(roundf(absf(car.speed) * k))
	if kmh != _kmh or car.gear != _gear:
		_kmh = kmh
		_gear = car.gear
		_speed.queue_redraw()
	var b := Vector3(car.throttle, car.brake, car.steer)
	if (b - _bar_vals).abs().x > 0.02 or absf(b.y - _bar_vals.y) > 0.02 or absf(b.z - _bar_vals.z) > 0.02:
		_bar_vals = b
		_bars.queue_redraw()
	if absf(car.nitro_level - _nitro) > 0.01 or (car.nitro_level != _nitro and (car.nitro_level == 0.0 or car.nitro_level == 1.0)):
		_nitro = car.nitro_level
		if not touch:
			_bars.queue_redraw()
	# Assist lamps blink while working; steady dim ring when switched off.
	var on := fmod(_t, 0.2) < 0.13
	var bits := (1 if car.abs_active and on else 0) | (2 if car.tc_active and on else 0) | (4 if car.esc_active and on else 0) \
		| (8 if car.abs_on else 0) | (16 if car.tc_on else 0) | (32 if car.esc_on else 0)
	if bits != _lamp_bits:
		_lamp_bits = bits
		_lamps.queue_redraw()
	if timing or race != null:
		_lap_tick += dt
		if _lap_tick > 0.05:
			_lap_tick = 0.0
			_lap.queue_redraw()
			if timing:
				_delta.queue_redraw()
	_split_t = maxf(0.0, _split_t - dt)
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0:
			_msg.hide()
	var xf := car.get_global_transform_interpolated()
	var heading := atan2(-xf.basis.z.x, xf.basis.z.z)
	if _open:
		_zoom = lerpf(_zoom, lerpf(ZOOM_NEAR, ZOOM_FAR, smoothstep(8.0, 45.0, car.speed)), 1.0 - exp(-dt * 1.5))
		var k_map := _zoom * (RACE_ZOOM if race != null else 1.0)
		_view = Transform2D(-heading, Vector2(k_map, k_map), 0.0, Vector2.ZERO)
		_view.origin = _frame.size * 0.5 - _view.basis_xform(Vector2(xf.origin.x, xf.origin.z))
		_net.transform = _view
		if _route.visible:
			_route.transform = _view
		if journey != null:
			_guide.transform = _view
	else:
		_me.position = Vector2(xf.origin.x, xf.origin.z) * _map_scale + _map_off
		_me.rotation = heading
	if journey != null:
		_show_goal(xf, dt)
	if race != null:
		_move_dots()
	_slow += dt
	if _slow > 0.5:
		_slow = 0.0
		_fps.visible = Settings.values["show_fps"]
		if _fps.visible:
			_fps.text = "%d fps  %d%%" % [Engine.get_frames_per_second(), roundi(get_viewport().scaling_3d_scale * 100.0)]
			_fps.reset_size()

func set_rival(p: Vector3, on: bool) -> void:
	_rival.visible = on
	_open_rival.visible = on
	if on and _open:
		_open_rival.position = _view * Vector2(p.x, p.z)
	elif on:
		_rival.position = Vector2(p.x, p.z) * _map_scale + _map_off

func _move_dots() -> void:
	for i in race.rivals.size():
		var p: Vector3 = race.rivals[i].body.global_position
		if _open:
			var at := _view * Vector2(p.x, p.z)
			_open_dots[i].position = at
			_open_dots[i].visible = Rect2(Vector2.ZERO, _frame.size).grow(9.0).has_point(at)
		else:
			_dots[i].position = Vector2(p.x, p.z) * _map_scale + _map_off

func _show_goal(xf: Transform3D, dt: float) -> void:
	var j := journey
	if j.changed != _goal_seen:
		_goal_seen = j.changed
		_guide.mesh = j.way
		_goal.queue_redraw()
		_map.queue_redraw()
	_spot.visible = j.spot_on and _open
	if _spot.visible:
		# On the edge of the map while it is further away.
		var room := Rect2(Vector2.ZERO, _frame.size).grow(-15.0)
		var c := _frame.size * 0.5
		var to := _view * (j.spot as Vector2) - c
		var k := minf(1.0, minf(room.size.x * 0.5 / maxf(absf(to.x), 0.01), room.size.y * 0.5 / maxf(absf(to.y), 0.01)))
		_spot.position = c + to * k
	_arrow.visible = j.aim_on
	if j.aim_on:
		var l: Vector3 = xf.affine_inverse() * (j.aim as Vector3)
		_arrow.rotation = lerp_angle(_arrow.rotation, atan2(l.x, -l.z), 1.0 - exp(-dt * 9.0))
	if absf(j.hold - _goal_hold) > 0.02 or (j.hold == 0.0 and _goal_hold != 0.0):
		_goal_hold = j.hold
		_goal.queue_redraw()
	_goal_tick -= dt
	if _goal_tick > 0.0:
		return
	_goal_tick = 0.2
	var d := _far(j.distance)
	if d != _goal_dist:
		_goal_dist = d
		_goal.queue_redraw()
	if _aboard.visible and j.status() != _aboard_text:
		_aboard_text = j.status()
		_aboard.queue_redraw()

## "850 m", "2.4 km", or the same in feet and miles. "" when not known.
static func _far(m: float) -> String:
	if m < 0.0:
		return ""
	if Settings.values["units_kmh"]:
		return "%d m" % (int(m / 10.0) * 10) if m < 1000.0 else "%.1f km" % (m / 1000.0)
	var ft := m * 3.28084
	return "%d ft" % (int(ft / 50.0) * 50) if ft < 1000.0 else "%.1f mi" % (m / 1609.34)

static func _glass() -> StyleBoxFlat:
	var b := UI.box(Color(UI.PLATE, 0.62), 12)
	b.set_border_width_all(2)
	b.border_color = Color(UI.TEXT, 0.35)
	return b

## Thousands (or hundreds) of rpm around the inside of the ring. Drawn once.
func _draw_dial(n: Node2D) -> void:
	var f := UI.font(700)
	var last := int(_top_rpm / _rpm_step)
	var red: float = (car.redline if car != null else 7400.0) * 0.945 / _rpm_step
	for i in last + 1:
		var a := deg_to_rad(-RING_REACH + 2.0 * RING_REACH * i / last)
		var c := Vector2(sin(a), -cos(a)) * (RING_R - 25.0)
		n.draw_string(f, c + Vector2(-20, 6), str(i if _rpm_step == 1000.0 else i * 5), HORIZONTAL_ALIGNMENT_CENTER, 40, 17, Color("ff8a80") if i >= red else UI.TEXT)
	if _rpm_step < 1000.0:
		n.draw_string(UI.font(600), Vector2(-40, -58), "x100 rpm", HORIZONTAL_ALIGNMENT_CENTER, 80, 16, UI.MUTED)

func _draw_speed(n: Node2D) -> void:
	var f := UI.font(700)
	var txt := str(maxi(_kmh, 0))
	UI.draw_mono(n, f, Vector2(-UI.mono_width(f, txt, 88) * 0.5, 28), txt, 88, UI.TEXT)
	n.draw_string(UI.font(600), Vector2(-40, 50), "km/h" if Settings.values["units_kmh"] else "mph", HORIZONTAL_ALIGNMENT_CENTER, 80, 19, UI.MUTED)
	n.draw_style_box(UI.box(UI.ACCENT, 9), Rect2(-25, 60, 50, 54))
	var g := "R" if _gear < 0 else "N" if _gear == 0 else str(_gear)
	n.draw_string(f, Vector2(-25, 103), g, HORIZONTAL_ALIGNMENT_CENTER, 50, 46, UI.INK)

func _draw_bars(n: Node2D) -> void:
	var y := 156.0
	var w := 100.0
	n.draw_rect(Rect2(-w - 2, y, w, 8), Color(UI.INK, 0.75))
	n.draw_rect(Rect2(2, y, w, 8), Color(UI.INK, 0.75))
	n.draw_rect(Rect2(-2.0 - w * _bar_vals.y, y, w * _bar_vals.y, 8), UI.BAD)
	n.draw_rect(Rect2(2, y, w * _bar_vals.x, 8), UI.GOOD)
	n.draw_rect(Rect2(-w - 2, y + 11, w * 2 + 4, 6), Color(UI.INK, 0.75))
	n.draw_rect(Rect2(clampf(_bar_vals.z, -1, 1) * (w - 10) - 10, y + 9, 20, 10), UI.TEXT)
	if _nitro_on:
		n.draw_rect(Rect2(-w - 2, y + 23, w * 2 + 4, 9), Color(UI.INK, 0.75))
		n.draw_rect(Rect2(-w - 2, y + 23, (w * 2 + 4) * _nitro, 9), Color("4db8ff") if _nitro > 0.10 else UI.ACCENT)

func _draw_lamps(n: Node2D) -> void:
	var names := ["ABS", "TC", "ESC"]
	for i in 3:
		var active := bool(_lamp_bits & (1 << i))
		var enabled := bool(_lamp_bits & (8 << i))
		var r := Rect2((i - 1) * 50.0 - 22.0, 122, 44, 25)
		n.draw_style_box(UI.box(UI.ACCENT if active else UI.PLATE, 7), r)
		n.draw_string(UI.font(700), Vector2(r.position.x, r.position.y + 19), names[i], HORIZONTAL_ALIGNMENT_CENTER, 44, 17, UI.INK if active else UI.MUTED if enabled else Color(UI.MUTED, 0.45))
		if not enabled:
			n.draw_line(r.position + Vector2(6, 20), r.position + Vector2(38, 5), Color(UI.MUTED, 0.8), 2.0)

func _draw_lap(n: Node2D) -> void:
	if race != null:
		_draw_race(n)
		return
	if timer == null:
		return
	n.draw_style_box(UI.box(UI.PLATE, 4), Rect2(0, 0, 286, 160))
	n.draw_rect(Rect2(0, 0, 6, 160), UI.ACCENT if timer.valid else UI.BAD)
	var f := UI.font(700)
	var s := UI.font(600)
	n.draw_string(s, Vector2(22, 32), "LAP %d" % (timer.laps.size() + 1) if timer.running else "OUT LAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UI.MUTED)
	if not timer.valid:
		n.draw_string(s, Vector2(130, 32), "INVALID", HORIZONTAL_ALIGNMENT_RIGHT, 142, 24, UI.BAD)
	UI.draw_mono(n, f, Vector2(20, 80), UI.lap_text(maxf(timer.lap_time, 0.0001)) if timer.running else "0:00.000", 52, UI.TEXT if timer.valid and timer.running else UI.MUTED)
	n.draw_string(s, Vector2(22, 114), "BEST", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UI.MUTED)
	if timer.best_time > 0.0:
		UI.draw_mono(n, s, Vector2(100, 114), UI.lap_text(timer.best_time), 28, UI.TEXT)
	else:
		n.draw_string(s, Vector2(100, 114), "none yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UI.MUTED)
	for i in 3:
		var r := Rect2(22 + i * 84, 132, 78, 10)
		var c := UI.LINE
		if timer.running and (i < timer.sector):
			c = UI.TEXT
			if timer.best_time > 0.0:
				c = UI.GOOD if timer.splits[i] <= timer.best_splits[i] else UI.BAD
		elif timer.running and i == timer.sector:
			c = Color(UI.ACCENT, 0.75)
		n.draw_rect(r, c)

## Place out of all, lap, time, and how far the next ones are.
func _draw_race(n: Node2D) -> void:
	var f := UI.font(700)
	var s := UI.font(600)
	var all: int = race.rivals.size() + 1
	n.draw_style_box(UI.box(UI.PLATE, 4), Rect2(0, 0, 286, 160))
	n.draw_rect(Rect2(0, 0, 6, 160), UI.ACCENT)
	var x := UI.draw_mono(n, f, Vector2(20, 78), str(race.place), 84, UI.ACCENT if race.place == 1 else UI.TEXT)
	n.draw_string(f, Vector2(x + 4, 78), "/%d" % all, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, UI.MUTED)
	n.draw_string(s, Vector2(140, 36), "LAP %d/%d" % [race.lap(), race.laps], HORIZONTAL_ALIGNMENT_RIGHT, 130, 26, UI.TEXT)
	var t := UI.lap_text(maxf(race.me.time if race.me.finished else race.clock, 0.0001)) if race.clock > 0.0 else "0:00.000"
	t = t.left(t.length() - 2)
	UI.draw_mono(n, s, Vector2(270 - UI.mono_width(s, t, 30), 76), t, 30, UI.TEXT)
	for i in 2:
		var gap: float = race.ahead if i == 0 else race.behind
		var y := 114.0 + 32.0 * i
		n.draw_string(s, Vector2(22, y), "AHEAD" if i == 0 else "BEHIND", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UI.MUTED)
		if gap < 0.0 or race.clock <= 0.0:
			n.draw_string(s, Vector2(140, y), "-", HORIZONTAL_ALIGNMENT_RIGHT, 130, 26, UI.MUTED)
		else:
			n.draw_string(s, Vector2(140, y), "%.1f s" % gap, HORIZONTAL_ALIGNMENT_RIGHT, 130, 26, UI.TEXT)

func _draw_delta(n: Node2D) -> void:
	if timer == null:
		return
	if timer.running and timer.has_delta:
		var good: bool = timer.delta <= 0.0
		n.draw_style_box(UI.box(UI.GOOD if good else UI.BAD, 4), Rect2(-62, 178, 124, 42))
		var t := UI.delta_text(clampf(timer.delta, -99.0, 99.0))
		UI.draw_mono(n, UI.font(700), Vector2(-UI.mono_width(UI.font(700), t, 34) * 0.5, 211), t, 34, UI.INK)
	if _split_t > 0.0:
		n.draw_style_box(UI.box(UI.PLATE, 4), Rect2(72, 178, 226, 42))
		n.draw_string(UI.font(600), Vector2(84, 208), _split_text, HORIZONTAL_ALIGNMENT_LEFT, 210, 27, UI.GOOD if _split_good else UI.BAD)

func _draw_goal(n: Node2D) -> void:
	if journey == null:
		return
	n.draw_style_box(UI.box(UI.PLATE, 4), Rect2(0, 0, _goal_w, 62))
	var f := UI.font(700)
	var far_w := 128.0 if not _goal_dist.is_empty() else 0.0
	var room := _goal_w - 78.0 - far_w
	n.draw_string(f, Vector2(68, 30), _cut(f, journey.title, 29, room), HORIZONTAL_ALIGNMENT_LEFT, room, 29, UI.TEXT)
	n.draw_string(UI.font(600), Vector2(68, 53), _cut(UI.font(600), journey.line, 20, room), HORIZONTAL_ALIGNMENT_LEFT, room, 20, UI.MUTED)
	n.draw_string(f, Vector2(_goal_w - 140.0, 42), _goal_dist, HORIZONTAL_ALIGNMENT_RIGHT, 126, 33, UI.ACCENT)
	if not journey.aim_on:
		n.draw_circle(Vector2(34, 31), 9.0, UI.ACCENT, true, -1.0, true)
	if journey.hold > 0.0:
		n.draw_rect(Rect2(0, 57, _goal_w, 5), Color(UI.INK, 0.8))
		n.draw_rect(Rect2(0, 57, _goal_w * float(journey.hold), 5), UI.GOOD)

static func _cut(f: Font, text: String, fs: int, room: float) -> String:
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= room:
		return text
	while text.length() > 3 and f.get_string_size(text + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		text = text.left(-1)
	return text + "..."

func _draw_arrow(n: Node2D) -> void:
	n.draw_colored_polygon(PackedVector2Array([Vector2(0, -23), Vector2(17, 16), Vector2(0, 8), Vector2(-17, 16)]), UI.ACCENT)

func _draw_aboard(n: Node2D) -> void:
	n.draw_style_box(UI.box(UI.PLATE, 4), Rect2(0, 0, 286, 30))
	n.draw_string(UI.font(700), Vector2(0, 22), _aboard_text, HORIZONTAL_ALIGNMENT_CENTER, 286, 21, UI.TEXT)

func _draw_spot(n: Node2D) -> void:
	n.draw_circle(Vector2.ZERO, 13.0, UI.INK, true, -1.0, true)
	n.draw_circle(Vector2.ZERO, 10.0, UI.ACCENT, true, -1.0, true)
	n.draw_circle(Vector2.ZERO, 4.0, UI.INK, true, -1.0, true)

func _draw_me(n: Node2D) -> void:
	n.draw_circle(Vector2.ZERO, 11.0, UI.INK, true, -1.0, true)
	n.draw_colored_polygon(PackedVector2Array([Vector2(0, -11), Vector2(7.5, 8), Vector2(0, 4), Vector2(-7.5, 8)]), UI.ACCENT)

func _draw_rival(n: Node2D) -> void:
	n.draw_circle(Vector2.ZERO, 6.0, UI.RIVAL, true, -1.0, true)

func _draw_dot(n: Node2D) -> void:
	n.draw_circle(Vector2.ZERO, 8.5, UI.INK, true, -1.0, true)
	_draw_rival(n)

func _draw_map(n: Node2D) -> void:
	if _map_pts.size() < 3:
		return
	n.draw_style_box(_glass(), Rect2(-12, -8, 220, 166))
	var pts := PackedVector2Array()
	for p in _map_pts:
		pts.append(p * _map_scale + _map_off)
	if pts[0].distance_to(pts[pts.size() - 1]) > 0.5:
		pts.append(pts[0])
	n.draw_polyline(pts, Color(UI.INK, 0.80), 11.0, true)
	n.draw_polyline(pts, UI.TEXT, 4.5, true)
	var d := (pts[1] - pts[0]).normalized().orthogonal()
	n.draw_line(pts[0] - d * 9.0, pts[0] + d * 9.0, UI.ACCENT, 4.0, true)
	if journey != null and journey.spot_on:
		var at: Vector2 = (journey.spot as Vector2) * _map_scale + _map_off
		n.draw_circle(at, 9.0, UI.INK, true, -1.0, true)
		n.draw_circle(at, 6.5, UI.ACCENT, true, -1.0, true)
	_draw_bigger(n, Vector2(208, 158))

## Two corners: this can be made bigger with a tap.
func _draw_bigger(n: CanvasItem, end: Vector2) -> void:
	for q: Array in [[end - Vector2(12, 12), -1.0], [end - Vector2(28, 28), 1.0]]:
		var p: Vector2 = q[0]
		n.draw_polyline(PackedVector2Array([p + Vector2(9.0 * q[1], 0), p, p + Vector2(0, 9.0 * q[1])]), Color(UI.INK, 0.8), 6.0, true)
		n.draw_polyline(PackedVector2Array([p + Vector2(9.0 * q[1], 0), p, p + Vector2(0, 9.0 * q[1])]), UI.TEXT, 3.0, true)
