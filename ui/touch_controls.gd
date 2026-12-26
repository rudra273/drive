extends Control
## On-screen controls. Every finger owns one role from touch-down to lift, so any number can work together.
## All parts are drawn once and only redrawn when their value visibly changes.

signal shift_pressed(dir: int)
signal camera_pressed
signal look_back_changed(on: bool)
signal reset_pressed
signal pause_pressed

const UI := preload("res://ui/apex_ui.gd")
enum Role { NONE, WHEEL, STEER_BTN, PEDAL, HAND, UP, DOWN, CAMERA, RESET, PAUSE }
const WHEEL_LOCK := 2.1

## -1..1, + right
var steer := 0.0
var throttle := 0.0
var brake := 0.0
var handbrake := 0.0
var manual := false
var mode := "wheel"

var _u := 1.75
var _fingers := {}
var _wheel_c := Vector2.ZERO
var _wheel_r := 130.0
var _wheel_angle := 0.0
var _wheel_last := 0.0
var _throttle_r := Rect2()
var _brake_r := Rect2()
var _hand_r := Rect2()
var _up_r := Rect2()
var _down_r := Rect2()
var _left_r := Rect2()
var _right_r := Rect2()
var _cam_r := Rect2()
var _reset_r := Rect2()
var _pause_r := Rect2()
var _cam_t := -1.0
var _looking := false
var _tilt := 0.0

## A control at rest is a picture from one shared bake (all of them batch into a single draw call); it is
## only drawn live, from vectors, while pressed.
class Part extends Node2D:
	var painter: Callable
	var value := 0.0
	var image := Sprite2D.new()
	var baked := false
	func put(v: float) -> void:
		if absf(v - value) > 0.012 or (v != value and (v == 0.0 or v == 1.0)):
			value = v
			image.visible = baked and value <= 0.0
			queue_redraw()
	func _draw() -> void:
		if not (baked and value <= 0.0):
			painter.call(self, value)

class Stencil extends Node2D:
	var painter: Callable
	func _draw() -> void:
		painter.call(self, 0.0)

var _bake: SubViewport
var _premult := CanvasItemMaterial.new()

var _p_wheel := Part.new()
var _p_left := Part.new()
var _p_right := Part.new()
var _p_throttle := Part.new()
var _p_brake := Part.new()
var _p_hand := Part.new()
var _p_up := Part.new()
var _p_down := Part.new()
var _p_top := Part.new()
var _p_tilt := Part.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_p_wheel.painter = _draw_wheel
	_p_left.painter = func(n: Node2D, v: float) -> void: _draw_arrow(n, _left_r, v, -1.0)
	_p_right.painter = func(n: Node2D, v: float) -> void: _draw_arrow(n, _right_r, v, 1.0)
	_p_throttle.painter = func(n: Node2D, v: float) -> void: _draw_pedal(n, _throttle_r, v, UI.GOOD, "GAS")
	_p_brake.painter = func(n: Node2D, v: float) -> void: _draw_pedal(n, _brake_r, v, UI.BAD, "BRAKE")
	_p_hand.painter = _draw_hand
	_p_up.painter = func(n: Node2D, v: float) -> void: _draw_paddle(n, _up_r, v, true)
	_p_down.painter = func(n: Node2D, v: float) -> void: _draw_paddle(n, _down_r, v, false)
	_p_top.painter = _draw_top
	_p_tilt.painter = _draw_tilt
	_premult.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_bake = SubViewport.new()
	_bake.transparent_bg = true
	_bake.disable_3d = true
	_bake.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_bake)
	for p: Part in [_p_wheel, _p_left, _p_right, _p_throttle, _p_brake, _p_hand, _p_up, _p_down, _p_top, _p_tilt]:
		add_child(p)
		if p != _p_tilt:
			var st := Stencil.new()
			st.painter = p.painter
			_bake.add_child(st)
			p.set_meta("stencil", st)
			p.image.material = _premult
			p.image.region_enabled = true
		p.add_child(p.image) # the tilt bar has no picture, but the node must still be freed with it
	get_tree().root.size_changed.connect(layout)
	visibility_changed.connect(release_all)
	layout()

func steer_is_digital() -> bool:
	return mode == "buttons"

func layout() -> void:
	_u = UI.dp(get_tree())
	var s := UI.safe_rect(get_tree())
	mode = Settings.values["control"]
	manual = not Settings.values["auto_gears"]
	var b := s.end.y
	_wheel_r = minf(76.0 * _u, s.size.y * 0.21)
	_wheel_c = Vector2(s.position.x + _wheel_r + 14.0 * _u, b - _wheel_r - 6.0 * _u)
	var pw := 78.0 * _u
	var ph := minf(138.0 * _u, s.size.y * 0.37)
	_throttle_r = Rect2(s.end.x - pw, b - ph, pw, ph)
	_brake_r = Rect2(s.end.x - pw * 2.0 - 12.0 * _u, b - ph * 0.80, pw, ph * 0.80)
	var hs := 58.0 * _u
	_hand_r = Rect2(_brake_r.position.x - hs - 14.0 * _u, b - hs, hs, hs)
	var pad := Vector2(78.0, 52.0) * _u
	_up_r = Rect2(s.end.x - pad.x, _throttle_r.position.y - pad.y - 10.0 * _u, pad.x, pad.y)
	var bs := Vector2(82.0, 100.0) * _u
	_left_r = Rect2(s.position.x, b - bs.y, bs.x, bs.y)
	_right_r = Rect2(s.position.x + bs.x + 10.0 * _u, b - bs.y, bs.x, bs.y)
	var left_top := _wheel_c.y - _wheel_r if mode == "wheel" else _left_r.position.y if mode == "buttons" else b - 60.0 * _u
	_down_r = Rect2(s.position.x, left_top - pad.y - 12.0 * _u, pad.x, pad.y)
	var t := 50.0 * _u
	_pause_r = Rect2(s.end.x - t, s.position.y, t, t)
	_cam_r = Rect2(_pause_r.position.x - t - 6.0 * _u, s.position.y, t, t)
	_reset_r = Rect2(_cam_r.position.x - t - 6.0 * _u, s.position.y, t, t)
	_p_wheel.position = _wheel_c
	_p_wheel.visible = mode == "wheel"
	_p_left.visible = mode == "buttons"
	_p_right.visible = mode == "buttons"
	_p_tilt.visible = mode == "tilt"
	_p_up.visible = manual
	_p_down.visible = manual
	_rebake()
	release_all()

func _rebake() -> void:
	var view := get_tree().root.get_visible_rect().size
	var k := clampf(float(get_tree().root.size.y) / view.y, 0.5, 1.6)
	_bake.size = Vector2i(view * k)
	_bake.canvas_transform = Transform2D.IDENTITY.scaled(Vector2(k, k))
	var tops := _reset_r.merge(_pause_r)
	var boxes := {_p_wheel: Rect2(_wheel_c - Vector2.ONE * _wheel_r, Vector2.ONE * _wheel_r * 2.0), _p_left: _left_r, _p_right: _right_r,
		_p_throttle: _throttle_r, _p_brake: _brake_r, _p_hand: _hand_r, _p_up: _up_r, _p_down: _down_r, _p_top: tops}
	for p: Part in boxes:
		var st := p.get_meta("stencil") as Stencil
		st.visible = p.visible
		st.position = _wheel_c if p == _p_wheel else Vector2.ZERO
		st.queue_redraw()
		var box: Rect2 = (boxes[p] as Rect2).grow(3.0)
		p.image.texture = _bake.get_texture()
		p.image.region_rect = Rect2(box.position * k, box.size * k)
		p.image.scale = Vector2.ONE / k
		p.image.position = box.get_center() - (_wheel_c if p == _p_wheel else Vector2.ZERO)
		p.baked = true
		p.value = 0.0
		p.image.visible = true
		p.queue_redraw()
	_p_tilt.queue_redraw()
	_bake.render_target_update_mode = SubViewport.UPDATE_ONCE

## Canvas point of a named control: used by tests to touch what the player sees.
func point_of(what: String) -> Vector2:
	match what:
		"wheel": return _wheel_c + Vector2(0, -_wheel_r * 0.8)
		"wheel_centre": return _wheel_c
		"throttle": return _throttle_r.position + Vector2(_throttle_r.size.x * 0.5, 0)
		"throttle_base": return _throttle_r.position + Vector2(_throttle_r.size.x * 0.5, _throttle_r.size.y)
		"brake": return _brake_r.position + Vector2(_brake_r.size.x * 0.5, 4)
		"left": return _left_r.get_center()
		"right": return _right_r.get_center()
		"handbrake": return _hand_r.get_center()
		"up": return _up_r.get_center()
		"down": return _down_r.get_center()
		"camera": return _cam_r.get_center()
		"reset": return _reset_r.get_center()
	return _pause_r.get_center()

## Left edge of the top button row, so the HUD can sit beside it.
func top_row_left() -> float:
	return _reset_r.position.x

func release_all() -> void:
	_fingers.clear()
	throttle = 0.0
	brake = 0.0
	handbrake = 0.0
	if mode != "tilt":
		steer = 0.0
	if _looking:
		_looking = false
		look_back_changed.emit(false)
	_cam_t = -1.0

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and not t.canceled:
			_press(t.index, t.position)
		else:
			_lift(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _fingers.has(d.index):
			_move(d.index, d.position)

func _press(id: int, p: Vector2) -> void:
	var r := _role_at(p)
	if r == Role.NONE:
		return
	_fingers[id] = {"role": r, "pos": p}
	match r:
		Role.WHEEL:
			_wheel_last = (p - _wheel_c).angle()
		Role.UP:
			shift_pressed.emit(1)
		Role.DOWN:
			shift_pressed.emit(-1)
		Role.CAMERA:
			_cam_t = 0.0
		Role.RESET:
			reset_pressed.emit()
		Role.PAUSE:
			pause_pressed.emit()

func _role_at(p: Vector2) -> Role:
	var g := 8.0 * _u
	if _pause_r.grow(4.0 * _u).has_point(p): return Role.PAUSE
	if _cam_r.grow(3.0 * _u).has_point(p): return Role.CAMERA
	if _reset_r.grow(3.0 * _u).has_point(p): return Role.RESET
	if manual and _up_r.grow(5.0 * _u).has_point(p): return Role.UP
	if manual and _down_r.grow(5.0 * _u).has_point(p): return Role.DOWN
	if _throttle_r.grow(g).has_point(p) or _brake_r.grow(g).has_point(p): return Role.PEDAL
	if _hand_r.grow(5.0 * _u).has_point(p): return Role.HAND
	if mode == "wheel" and p.distance_to(_wheel_c) < _wheel_r * 1.4: return Role.WHEEL
	if mode == "buttons" and _left_r.merge(_right_r).grow(g).has_point(p): return Role.STEER_BTN
	return Role.NONE

func _move(id: int, p: Vector2) -> void:
	var f: Dictionary = _fingers[id]
	if f.role == Role.WHEEL:
		var v := p - _wheel_c
		var a := v.angle()
		var d := wrapf(a - _wheel_last, -PI, PI)
		# Near the hub the angle is meaningless: scale it down there instead of jumping.
		_wheel_angle = clampf(_wheel_angle + d * clampf(v.length() / (_wheel_r * 0.4), 0.0, 1.0), -_lock(), _lock())
		_wheel_last = a
	f.pos = p

func _lift(id: int) -> void:
	if not _fingers.has(id):
		return
	if _fingers[id].role == Role.CAMERA:
		if _looking:
			_looking = false
			look_back_changed.emit(false)
		elif _cam_t >= 0.0:
			camera_pressed.emit()
		_cam_t = -1.0
	_fingers.erase(id)

func _lock() -> float:
	return WHEEL_LOCK / float(Settings.values["steer_sens"])

func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	var gas := 0.0
	var stop := 0.0
	var hand := 0.0
	var side := 0.0
	var holding := false
	for id: int in _fingers:
		var f: Dictionary = _fingers[id]
		var p: Vector2 = f.pos
		match f.role:
			Role.PEDAL:
				# Sliding across changes pedal; height within the pedal sets how hard it is pressed.
				if p.x > (_throttle_r.position.x + _brake_r.end.x) * 0.5:
					gas = maxf(gas, _pressure(_throttle_r, p))
				else:
					stop = maxf(stop, _pressure(_brake_r, p))
			Role.HAND:
				hand = 1.0
			Role.STEER_BTN:
				side = -1.0 if p.x < (_left_r.end.x + _right_r.position.x) * 0.5 else 1.0
			Role.WHEEL:
				holding = true
	throttle = gas
	brake = stop
	handbrake = hand
	if _cam_t >= 0.0 and not _looking:
		_cam_t += dt
		if _cam_t > 0.35:
			_looking = true
			look_back_changed.emit(true)
	match mode:
		"wheel":
			if not holding:
				_wheel_angle *= exp(-dt * 10.0)
				if absf(_wheel_angle) < 0.004:
					_wheel_angle = 0.0
			steer = _curve(_wheel_angle / _lock())
			_p_wheel.rotation = _wheel_angle
		"buttons":
			steer = side
			_p_left.put(1.0 if side < 0.0 else 0.0)
			_p_right.put(1.0 if side > 0.0 else 0.0)
		"tilt":
			_tilt = lerpf(_tilt, tilt_angle() - float(Settings.values["tilt_zero"]), 1.0 - exp(-dt * 16.0))
			var x := _tilt / deg_to_rad(32.0) * float(Settings.values["steer_sens"])
			x = signf(x) * maxf(0.0, absf(x) - 0.03)
			steer = _curve(clampf(x, -1.0, 1.0))
			_p_tilt.put(steer * 0.5 + 0.5)
	_p_throttle.put(throttle)
	_p_brake.put(brake)
	_p_hand.put(handbrake)

## Roll of the phone about its screen normal; + when the right side is lower.
static func tilt_angle() -> float:
	var g := Input.get_gravity()
	if g.length_squared() < 1.0:
		g = Input.get_accelerometer()
	if g.length_squared() < 1.0:
		return 0.0
	var a := atan2(g.x, Vector2(g.y, g.z).length())
	return -a if Settings.values["tilt_invert"] else a

func _curve(x: float) -> float:
	return signf(x) * pow(absf(x), 1.35)

func _pressure(r: Rect2, p: Vector2) -> float:
	var h := (r.end.y - p.y) / r.size.y
	return clampf(remap(h, 0.05, 0.72, 0.18, 1.0), 0.18, 1.0)

# --- drawing ---------------------------------------------------------------------------------------------

func _plate(n: Node2D, r: Rect2, lit: float, edge: Color = UI.TEXT) -> void:
	var s := UI.box(UI.PLATE.lerp(Color(0.16, 0.2, 0.22, 0.9), lit), int(7.0 * _u))
	s.set_border_width_all(2)
	s.border_color = Color(edge, 0.38 + 0.62 * lit)
	s.anti_aliasing = true
	n.draw_style_box(s, r)

func _draw_wheel(n: Node2D, _v: float) -> void:
	var r := _wheel_r
	n.draw_circle(Vector2.ZERO, r, Color(UI.INK, 0.42), true, -1.0, true)
	n.draw_arc(Vector2.ZERO, r - 9.0 * _u, 0, TAU, 72, Color(UI.INK, 0.85), 17.0 * _u, true)
	n.draw_arc(Vector2.ZERO, r - 1.0, 0, TAU, 72, Color(UI.TEXT, 0.55), 2.5, true)
	n.draw_arc(Vector2.ZERO, r - 17.5 * _u, 0, TAU, 72, Color(UI.TEXT, 0.30), 2.0, true)
	var hub := 21.0 * _u
	var rim := r - 17.0 * _u
	for a: float in [0.12, PI - 0.12, PI * 0.5]:
		var d := Vector2.from_angle(a)
		n.draw_line(d * hub * 0.8, d * rim, Color(UI.INK, 0.9), 13.0 * _u, true)
		n.draw_line(d * hub * 1.15, d * (rim - 4.0), Color(UI.TEXT, 0.26), 2.0, true)
	n.draw_circle(Vector2.ZERO, hub, Color(UI.INK, 0.95), true, -1.0, true)
	n.draw_arc(Vector2.ZERO, hub, 0, TAU, 40, Color(UI.TEXT, 0.4), 2.0, true)
	n.draw_arc(Vector2.ZERO, r - 9.0 * _u, -PI * 0.5 - 0.07, -PI * 0.5 + 0.07, 6, UI.ACCENT, 17.0 * _u, true)

func _draw_pedal(n: Node2D, r: Rect2, v: float, c: Color, text: String) -> void:
	_plate(n, r, v * 0.5, c if v > 0.0 else UI.TEXT)
	var pad := 6.0 * _u
	var inner := r.grow(-pad)
	if v > 0.0:
		var h := inner.size.y * v
		n.draw_style_box(UI.box(Color(c, 0.80), int(4.0 * _u)), Rect2(inner.position.x, inner.end.y - h, inner.size.x, h))
	var ribs := 5
	for i in ribs:
		var y := inner.position.y + inner.size.y * (0.16 + 0.56 * i / (ribs - 1.0))
		n.draw_rect(Rect2(inner.position.x + 9.0 * _u, y - 1.5 * _u, inner.size.x - 18.0 * _u, 3.0 * _u), Color(UI.TEXT, 0.42))
	var f := UI.font(700)
	n.draw_string(f, Vector2(r.position.x, r.end.y - 11.0 * _u), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(13.0 * _u), UI.INK if v > 0.2 else UI.TEXT)

func _draw_arrow(n: Node2D, r: Rect2, v: float, dir: float) -> void:
	_plate(n, r, v, UI.ACCENT if v > 0.0 else UI.TEXT)
	var c := r.get_center()
	var s := 15.0 * _u
	n.draw_polyline(PackedVector2Array([c + Vector2(-dir * s * 0.5, -s), c + Vector2(dir * s * 0.5, 0), c + Vector2(-dir * s * 0.5, s)]), UI.ACCENT if v > 0.0 else UI.TEXT, 5.0 * _u, true)

func _draw_paddle(n: Node2D, r: Rect2, v: float, up: bool) -> void:
	_plate(n, r, v)
	var c := r.get_center()
	n.draw_line(c - Vector2(11.0 * _u, 0), c + Vector2(11.0 * _u, 0), UI.TEXT, 4.0 * _u)
	if up:
		n.draw_line(c - Vector2(0, 11.0 * _u), c + Vector2(0, 11.0 * _u), UI.TEXT, 4.0 * _u)

func _draw_hand(n: Node2D, v: float) -> void:
	var c := _hand_r.get_center()
	var r := _hand_r.size.x * 0.5
	n.draw_circle(c, r, UI.PLATE.lerp(UI.BAD, v * 0.7), true, -1.0, true)
	n.draw_arc(c, r, 0, TAU, 48, Color(UI.TEXT, 0.4 + 0.5 * v), 2.0, true)
	var ir := r * 0.46
	n.draw_arc(c, ir, 0, TAU, 32, UI.TEXT, 2.2 * _u, true)
	n.draw_arc(c, ir * 1.5, -0.75, 0.75, 12, UI.TEXT, 2.2 * _u, true)
	n.draw_arc(c, ir * 1.5, PI - 0.75, PI + 0.75, 12, UI.TEXT, 2.2 * _u, true)
	n.draw_string(UI.font(700), c + Vector2(-ir, 5.5 * _u), "P", HORIZONTAL_ALIGNMENT_CENTER, ir * 2.0, int(15.0 * _u), UI.TEXT)

func _draw_top(n: Node2D, _v: float) -> void:
	for r: Rect2 in [_pause_r, _cam_r, _reset_r]:
		_plate(n, r, 0.0)
	var c := _pause_r.get_center()
	var k := _u
	for x: float in [-5.0, 5.0]:
		n.draw_rect(Rect2(c + Vector2(x - 2.0, -9) * k, Vector2(4, 18) * k), UI.TEXT)
	c = _cam_r.get_center()
	n.draw_rect(Rect2(c + Vector2(-13, -7) * k, Vector2(26, 17) * k), UI.TEXT, false, 2.4 * k)
	n.draw_rect(Rect2(c + Vector2(-5, -11) * k, Vector2(10, 4) * k), UI.TEXT)
	n.draw_arc(c + Vector2(0, 1.5) * k, 5.0 * k, 0, TAU, 24, UI.TEXT, 2.2 * k, true)
	c = _reset_r.get_center()
	n.draw_arc(c, 10.0 * k, -PI * 0.35, PI * 1.2, 28, UI.TEXT, 2.6 * k, true)
	var tip := c + Vector2.from_angle(-PI * 0.35) * 10.0 * k
	n.draw_colored_polygon(PackedVector2Array([tip + Vector2(-8, -5) * k, tip + Vector2(3, -5) * k, tip + Vector2(1, 6) * k]), UI.TEXT)

func _draw_tilt(n: Node2D, v: float) -> void:
	var s := UI.safe_rect(get_tree())
	var w := 170.0 * _u
	var y := s.end.y - 16.0 * _u
	n.draw_line(Vector2(s.position.x, y), Vector2(s.position.x + w, y), Color(UI.INK, 0.75), 12.0 * _u)
	n.draw_line(Vector2(s.position.x + w * 0.5, y - 9.0 * _u), Vector2(s.position.x + w * 0.5, y + 9.0 * _u), UI.TEXT, 2.0 * _u)
	n.draw_line(Vector2(s.position.x + w * 0.5, y), Vector2(s.position.x + w * v, y), UI.ACCENT, 6.0 * _u)
