extends Control
## Driving display. Split into small layers; each redraws only when what it shows has changed.

const UI := preload("res://ui/apex_ui.gd")
const RoadMap := preload("res://ui/road_map.gd")
const ARC_R := 620.0
const ARC_HALF := 0.375
const SEGS := 40
## Open-world map: canvas units per metre standing still and at speed.
const ZOOM_NEAR := 0.46
const ZOOM_FAR := 0.27

var car: RigidBody3D
var timer: RefCounted
var timing := false
var right_limit := 1200.0

class Layer extends Node2D:
	var painter: Callable
	func _draw() -> void:
		painter.call(self)

var _tacho := Layer.new()
var _speed := Layer.new()
var _bars := Layer.new()
var _lamps := Layer.new()
var _lap := Layer.new()
var _delta := Layer.new()
var _map := Layer.new()
var _me := Layer.new()
var _rival := Layer.new()
var _msg := Label.new()
var _fps := Label.new()
var _lit := -1
var _flash := false
var _gear := -99
var _kmh := -1
var _rpm := 0.0
var _bar_vals := Vector3(-9, -9, -9)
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
var _red_from := SEGS
## Open worlds: one ready-made road mesh inside a clipping frame. Driving only moves, turns and scales it.
var _open := false
var _frame := Control.new()
var _net := MeshInstance2D.new()
var _route := MeshInstance2D.new()
var _open_me := Layer.new()
var _open_rival := Layer.new()
var _zoom := ZOOM_NEAR
var _view := Transform2D()
var _t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_tacho.painter = _draw_tacho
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
	for l: Layer in [_tacho, _speed, _bars, _lamps, _lap, _delta, _map]:
		add_child(l)
	_map.add_child(_rival)
	_map.add_child(_me)
	_frame.clip_contents = true
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_frame.draw.connect(func() -> void: _frame.draw_style_box(UI.box(Color(UI.PLATE, 0.62), 4), Rect2(Vector2.ZERO, _frame.size)))
	_frame.hide()
	add_child(_frame)
	var m := RoadMap.material(8.0, 5.0, 17.0)
	for n: Node2D in [_net, _route, _open_rival, _open_me]:
		if n is MeshInstance2D:
			n.material = m
		_frame.add_child(n)
	_open_me.scale = Vector2.ONE * 1.3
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

func setup(c: RigidBody3D, t: RefCounted) -> void:
	car = c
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

func layout() -> void:
	var s := UI.safe_rect(get_tree())
	var mid := roundf(get_tree().root.get_visible_rect().size.x * 0.5)
	for l: Layer in [_tacho, _speed, _bars, _lamps, _delta]:
		l.position = Vector2(mid, s.position.y)
	_lap.position = s.position
	_fps.position = Vector2(s.position.x, s.position.y + 172)
	if _open:
		# Free Roam has no lap panel, so the map takes its place and can be bigger.
		_frame.size = Vector2(200, 160) if timing else Vector2(286, 206)
		_frame.position = s.position
		if timing:
			_frame.position = Vector2(minf(right_limit, s.end.x) - _frame.size.x - 22, s.position.y)
			if _frame.position.x < mid + 270.0:
				_frame.position = Vector2(s.end.x - _frame.size.x, s.position.y + 112)
		else:
			_fps.position.y = s.position.y + 216
		_open_me.position = _frame.size * 0.5
		_frame.queue_redraw()
	elif _map_pts.size() > 2:
		var box := Rect2(_map_pts[0], Vector2.ZERO)
		for p in _map_pts:
			box = box.expand(p)
		var room := Vector2(196, 150)
		_map_scale = minf(room.x / maxf(box.size.x, 1.0), room.y / maxf(box.size.y, 1.0))
		_map_off = -box.get_center() * _map_scale + room * 0.5
		_map.position = Vector2(minf(right_limit, s.end.x) - room.x - 26, s.position.y + 8)
		if _map.position.x < mid + 270.0: # narrow screens: under the button row instead
			_map.position = Vector2(s.end.x - room.x - 8, s.position.y + 112)
	for l: Node in get_children():
		if l is Layer:
			(l as Layer).queue_redraw()

func message(text: String, seconds: float = 2.0, color: Color = UI.TEXT) -> void:
	if _msg.text != text or not _msg.visible:
		_msg.text = text
		_msg.add_theme_color_override("font_color", color)
		_msg.reset_size()
		_msg.position = Vector2((size.x - _msg.get_combined_minimum_size().x) * 0.5, 238)
		_msg.show()
	_msg_t = seconds

func _process(dt: float) -> void:
	if car == null or not is_visible_in_tree():
		return
	_t += dt
	# rev arc
	_rpm = lerpf(_rpm, car.rpm, 1.0 - exp(-dt * 22.0))
	var red: float = maxf(car.redline, 1000.0)
	_red_from = int(SEGS * 0.90)
	var lit := clampi(int(_rpm / (red * 1.02) * SEGS), 0, SEGS)
	var flash: bool = _rpm > red * 0.955 and fmod(_t, 0.12) < 0.06 and car.gear > 0
	if lit != _lit or flash != _flash:
		_lit = lit
		_flash = flash
		_tacho.queue_redraw()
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
	# Assist lamps blink while working; steady dim ring when switched off.
	var on := fmod(_t, 0.2) < 0.13
	var bits := (1 if car.abs_active and on else 0) | (2 if car.tc_active and on else 0) | (4 if car.esc_active and on else 0) \
		| (8 if car.abs_on else 0) | (16 if car.tc_on else 0) | (32 if car.esc_on else 0)
	if bits != _lamp_bits:
		_lamp_bits = bits
		_lamps.queue_redraw()
	if timing:
		_lap_tick += dt
		if _lap_tick > 0.05:
			_lap_tick = 0.0
			_lap.queue_redraw()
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
		_view = Transform2D(-heading, Vector2(_zoom, _zoom), 0.0, Vector2.ZERO)
		_view.origin = _frame.size * 0.5 - _view.basis_xform(Vector2(xf.origin.x, xf.origin.z))
		_net.transform = _view
		if _route.visible:
			_route.transform = _view
	else:
		_me.position = Vector2(xf.origin.x, xf.origin.z) * _map_scale + _map_off
		_me.rotation = heading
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

func _arc_pt(a: float, r: float) -> Vector2:
	return Vector2(sin(a) * r, ARC_R + 14.0 - cos(a) * r)

## The whole arc is one triangle array, so it costs a single draw call.
func _draw_tacho(n: Node2D) -> void:
	_tri_i.clear()
	_tri_p.clear()
	_tri_c.clear()
	for i in 20:
		var a := lerpf(-ARC_HALF - 0.012, ARC_HALF + 0.012, i / 20.0)
		_cell(a, a + (ARC_HALF + 0.012) * 0.1, ARC_R - 28.0, ARC_R + 7.0, UI.PLATE)
	var w := ARC_HALF * 2.0 / SEGS
	for i in SEGS:
		var a := -ARC_HALF + w * i
		var c := Color(1, 1, 1, 0.17)
		if i >= _red_from:
			c = Color(UI.BAD, 0.40)
		if _flash:
			c = UI.BAD
		elif i < _lit:
			c = UI.BAD if i >= _red_from else UI.ACCENT if i >= int(SEGS * 0.76) else UI.TEXT
		_cell(a + w * 0.12, a + w * 0.88, ARC_R - 20.0, ARC_R, c)
	RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), _tri_i, _tri_p, _tri_c)

var _tri_i := PackedInt32Array()
var _tri_p := PackedVector2Array()
var _tri_c := PackedColorArray()

func _cell(a0: float, a1: float, r0: float, r1: float, c: Color) -> void:
	var o := _tri_p.size()
	for p: Vector2 in [_arc_pt(a0, r0), _arc_pt(a1, r0), _arc_pt(a1, r1), _arc_pt(a0, r1)]:
		_tri_p.append(p)
		_tri_c.append(c)
	for k: int in [0, 1, 2, 0, 2, 3]:
		_tri_i.append(o + k)

func _draw_speed(n: Node2D) -> void:
	# Trapezoid plate hanging under the arc: gear on the left, speed in the middle.
	var plate := PackedVector2Array([Vector2(150, 142), Vector2(-150, 142)])
	for i in 9:
		plate.append(_arc_pt(lerpf(-0.285, 0.285, i / 8.0), ARC_R - 26.5))
	n.draw_colored_polygon(plate, UI.PLATE)
	var g := "R" if _gear < 0 else "N" if _gear == 0 else str(_gear)
	n.draw_string(UI.font(700), Vector2(-142, 116), g, HORIZONTAL_ALIGNMENT_CENTER, 74, 82, UI.ACCENT)
	n.draw_line(Vector2(-58, 54), Vector2(-58, 126), UI.LINE, 2.0)
	var f := UI.font(700)
	var txt := str(maxi(_kmh, 0))
	var w := UI.mono_width(f, txt, 82)
	UI.draw_mono(n, f, Vector2(84 - w, 116), txt, 82, UI.TEXT)
	n.draw_string(UI.font(600), Vector2(90, 116), "km/h" if Settings.values["units_kmh"] else "mph", HORIZONTAL_ALIGNMENT_LEFT, 60, 24, UI.MUTED)

func _draw_bars(n: Node2D) -> void:
	var y := 150.0
	var w := 144.0
	n.draw_rect(Rect2(-w - 2, y, w, 8), Color(UI.INK, 0.75))
	n.draw_rect(Rect2(2, y, w, 8), Color(UI.INK, 0.75))
	n.draw_rect(Rect2(-2.0 - w * _bar_vals.y, y, w * _bar_vals.y, 8), UI.BAD)
	n.draw_rect(Rect2(2, y, w * _bar_vals.x, 8), UI.GOOD)
	n.draw_rect(Rect2(-w - 2, y + 11, w * 2 + 4, 6), Color(UI.INK, 0.75))
	n.draw_rect(Rect2(clampf(_bar_vals.z, -1, 1) * (w - 10) - 10, y + 9, 20, 10), UI.TEXT)

func _draw_lamps(n: Node2D) -> void:
	var names := ["ABS", "TC", "ESC"]
	var xs := [-282.0, -218.0, 218.0]
	for i in 3:
		var active := bool(_lamp_bits & (1 << i))
		var enabled := bool(_lamp_bits & (8 << i))
		var r := Rect2(xs[i] - 28.0, 86, 56, 34)
		n.draw_style_box(UI.box(UI.ACCENT if active else UI.PLATE, 4), r)
		n.draw_string(UI.font(700), Vector2(r.position.x, r.position.y + 25), names[i], HORIZONTAL_ALIGNMENT_CENTER, 56, 22, UI.INK if active else UI.MUTED if enabled else Color(UI.MUTED, 0.45))
		if not enabled:
			n.draw_line(r.position + Vector2(8, 26), r.position + Vector2(48, 8), Color(UI.MUTED, 0.8), 2.0)

func _draw_lap(n: Node2D) -> void:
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

func _draw_me(n: Node2D) -> void:
	n.draw_circle(Vector2.ZERO, 11.0, UI.INK, true, -1.0, true)
	n.draw_colored_polygon(PackedVector2Array([Vector2(0, -11), Vector2(7.5, 8), Vector2(0, 4), Vector2(-7.5, 8)]), UI.ACCENT)

func _draw_rival(n: Node2D) -> void:
	n.draw_circle(Vector2.ZERO, 6.0, Color(0.7, 0.92, 1.0), true, -1.0, true)

func _draw_map(n: Node2D) -> void:
	if _map_pts.size() < 3:
		return
	var pts := PackedVector2Array()
	for p in _map_pts:
		pts.append(p * _map_scale + _map_off)
	if pts[0].distance_to(pts[pts.size() - 1]) > 0.5:
		pts.append(pts[0])
	n.draw_polyline(pts, Color(UI.INK, 0.80), 11.0, true)
	n.draw_polyline(pts, UI.TEXT, 4.5, true)
	var d := (pts[1] - pts[0]).normalized().orthogonal()
	n.draw_line(pts[0] - d * 9.0, pts[0] + d * 9.0, UI.ACCENT, 4.0, true)
