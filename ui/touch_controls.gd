extends Control
## On-screen controls. Every finger owns one role from touch-down to lift, so any number can work together.
## Everything is cut from one sheet (tools/make_controls.py), and only redrawn when its value visibly changes.

signal shift_pressed(dir: int)
signal camera_pressed
signal look_back_changed(on: bool)
signal reset_pressed
signal pause_pressed
## The small map was tapped.
signal map_pressed
## A finger on an empty part of the screen turns the camera: canvas units moved, and when it lands and lifts.
signal look_moved(by: Vector2)
signal look_held(on: bool)

const UI := preload("res://ui/apex_ui.gd")
enum Role { NONE, WHEEL, STEER_BTN, PEDAL, HAND, UP, DOWN, CAMERA, RESET, PAUSE, NITRO, LOOK, MAP }
const WHEEL_LOCK := 2.1
const SHEET := preload("res://ui/art/controls.png")
## Regions printed by tools/make_controls.py, without the shadow or glow around each part.
const CUT := {
	"wheel": Rect2(36, 36, 504, 504),
	"gas": Rect2(612, 36, 219, 441),
	"gas_glow": Rect2(903, 36, 219, 441),
	"brake": Rect2(36, 612, 294, 291),
	"brake_glow": Rect2(402, 612, 294, 291),
	"hand": Rect2(768, 612, 183, 183),
	"key_tall": Rect2(1023, 612, 204, 249),
	"hand_on": Rect2(36, 975, 183, 183),
	"key_wide": Rect2(291, 975, 216, 144),
	"reset": Rect2(549, 945, 117, 117),
	"camera": Rect2(678, 945, 117, 117),
	"pause": Rect2(807, 945, 117, 117),
	"gas_stud": Rect2(936, 945, 39, 39),
	"brake_stud": Rect2(987, 945, 39, 39),
}
## Rubber studs on each pedal: columns, rows, and the inward slant of its sides (as in make_controls.py).
const STUDS := {"gas": [3, 6, 8.0, Vector2(146, 294)], "brake": [4, 3, 14.0, Vector2(196, 194)]}
## ui/src/make_nitro.py: three faces side by side; sizes in its pixels.
const NITRO := preload("res://ui/art/nitro.png")
const NITRO_FACE := 216.0
const NITRO_BODY := 180.0
const NITRO_RING := 75.5
const SOFT := 36.0
const THIN := 6.0

## -1..1, + right
var steer := 0.0
var throttle := 0.0
var brake := 0.0
var handbrake := 0.0
## Held. The button also shows the level, set each tick by game/drive_input.gd.
var nitro := false
var nitro_level := 1.0
var nitro_burning := false
var manual := false
var mode := "wheel"
## Steering under the right thumb and pedals under the left.
var right_side := true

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
var _nitro_r := Rect2()
var _nitro_on := true
## Where the small map is, set by the HUD.
var map_rect := Rect2()
var _cam_t := -1.0
var _looking := false
var _tilt := 0.0

class Part extends Node2D:
	var painter: Callable
	var value := 0.0
	func put(v: float) -> void:
		if absf(v - value) > 0.012 or (v != value and (v == 0.0 or v == 1.0)):
			value = v
			queue_redraw()
	func _draw() -> void:
		painter.call(self, value)

var _p_wheel := Part.new()
var _p_left := Part.new()
var _p_right := Part.new()
var _p_throttle := Part.new()
var _p_brake := Part.new()
var _p_hand := Part.new()
var _p_up := Part.new()
var _p_down := Part.new()
var _p_top := Part.new()
var _p_nitro := Part.new()
var _p_bottle := Part.new()
var _p_tilt := Part.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_p_wheel.painter = _draw_wheel
	_p_left.painter = func(n: Node2D, v: float) -> void: _draw_arrow(n, _left_r, v, -1.0)
	_p_right.painter = func(n: Node2D, v: float) -> void: _draw_arrow(n, _right_r, v, 1.0)
	_p_throttle.painter = func(n: Node2D, v: float) -> void: _draw_pedal(n, _throttle_r, v, "gas")
	_p_brake.painter = func(n: Node2D, v: float) -> void: _draw_pedal(n, _brake_r, v, "brake")
	_p_hand.painter = _draw_hand
	_p_up.painter = func(n: Node2D, v: float) -> void: _draw_paddle(n, _up_r, v, true)
	_p_down.painter = func(n: Node2D, v: float) -> void: _draw_paddle(n, _down_r, v, false)
	_p_top.painter = _draw_top
	_p_tilt.painter = _draw_tilt
	_p_nitro.painter = _draw_nitro
	_p_bottle.painter = _draw_level
	for p: Part in [_p_wheel, _p_left, _p_right, _p_throttle, _p_brake, _p_hand, _p_up, _p_down, _p_top, _p_tilt, _p_nitro, _p_bottle]:
		p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(p)
	get_tree().root.size_changed.connect(layout)
	visibility_changed.connect(release_all)
	Settings.changed.connect(func(k: String) -> void:
		if k == "steer_side":
			layout())
	layout()

func steer_is_digital() -> bool:
	return mode == "buttons"

## dp: canvas units per dp, or 0 for this screen's own (tests try others).
func layout(dp: float = 0.0) -> void:
	_u = dp if dp > 0.0 else UI.dp(get_tree())
	var s := UI.safe_rect(get_tree())
	mode = Settings.values["control"]
	manual = not Settings.values["auto_gears"]
	right_side = Settings.values["steer_side"] == "right"
	var b := s.end.y
	_wheel_r = minf(88.0 * _u, s.size.y * 0.215)
	_wheel_c = Vector2(s.position.x + _wheel_r + 14.0 * _u, b - _wheel_r - 6.0 * _u)
	# Sizes follow the pictures, so nothing is ever stretched.
	var ph := minf(158.0 * _u, s.size.y * 0.385)
	var pw := ph * 146.0 / 294.0
	_throttle_r = Rect2(s.end.x - pw, b - ph, pw, ph)
	var bp := Vector2(196.0, 194.0) * ph / 294.0
	_brake_r = Rect2(_throttle_r.position.x - bp.x - 18.0 * _u, b - bp.y, bp.x, bp.y)
	var hs := 64.0 * _u
	_hand_r = Rect2(_brake_r.position.x - hs - 12.0 * _u, b - hs, hs, hs)
	var pad := Vector2(78.0, 52.0) * _u # 3:2, like the picture
	_up_r = Rect2(s.end.x - pad.x, _throttle_r.position.y - pad.y - 10.0 * _u, pad.x, pad.y)
	# Above the brake, left of the gear paddle: a short move of the thumb that holds the throttle.
	var ns := 72.0 * _u
	var free := (_up_r.position.x if manual else _throttle_r.position.x) - 14.0 * _u
	_nitro_r = Rect2(minf(free, _brake_r.get_center().x + ns * 0.5) - ns, _brake_r.position.y - ns - 16.0 * _u, ns, ns)
	_p_nitro.visible = _nitro_on
	_p_bottle.visible = _nitro_on
	var bs := Vector2(204.0, 249.0) / 249.0 * 104.0 * _u
	_left_r = Rect2(s.position.x, b - bs.y, bs.x, bs.y)
	_right_r = Rect2(s.position.x + bs.x + 10.0 * _u, b - bs.y, bs.x, bs.y)
	var left_top := _wheel_c.y - _wheel_r if mode == "wheel" else _left_r.position.y if mode == "buttons" else b - 60.0 * _u
	_down_r = Rect2(s.position.x, left_top - pad.y - 12.0 * _u, pad.x, pad.y)
	if right_side:
		if mode == "wheel":
			# The rev ring hangs above the wheel here, so the paddle moves in beside it.
			_down_r.position = Vector2(_wheel_c.x + _wheel_r + 10.0 * _u, _wheel_c.y - _wheel_r)
		_mirror(s)
	_p_nitro.position = _nitro_r.get_center()
	_p_bottle.position = _p_nitro.position
	var t := 50.0 * _u
	# The corner belongs to the rev ring; the buttons sit beside it.
	_pause_r = Rect2(s.end.x - UI.GAUGE.x - t - 4.0 * _u, s.position.y, t, t)
	_cam_r = Rect2(_pause_r.position.x - t - 6.0 * _u, s.position.y, t, t)
	_reset_r = Rect2(_cam_r.position.x - t - 6.0 * _u, s.position.y, t, t)
	_p_wheel.position = _wheel_c
	_p_wheel.visible = mode == "wheel"
	_p_left.visible = mode == "buttons"
	_p_right.visible = mode == "buttons"
	_p_tilt.visible = mode == "tilt"
	_p_up.visible = manual
	_p_down.visible = manual
	for p: Part in [_p_wheel, _p_left, _p_right, _p_throttle, _p_brake, _p_hand, _p_up, _p_down, _p_top, _p_tilt, _p_nitro, _p_bottle]:
		p.queue_redraw()
	release_all()

## Trades sides: everything above was placed for steering on the left.
func _mirror(s: Rect2) -> void:
	var sum := s.position.x + s.end.x
	var flip := func(r: Rect2) -> Rect2: return Rect2(sum - r.end.x, r.position.y, r.size.x, r.size.y)
	_wheel_c.x = sum - _wheel_c.x
	_throttle_r = flip.call(_throttle_r)
	_brake_r = flip.call(_brake_r)
	_hand_r = flip.call(_hand_r)
	_nitro_r = flip.call(_nitro_r)
	_up_r = flip.call(_up_r)
	_down_r = flip.call(_down_r)
	var l := _left_r
	_left_r = flip.call(_right_r)
	_right_r = flip.call(l)

## Time Trial has no nitro, and so no button.
func set_nitro_on(on: bool) -> void:
	_nitro_on = on
	layout()

## Canvas rectangles of every control in use, for tests.
func rects() -> Dictionary:
	var o := {"gas": _throttle_r, "brake": _brake_r, "handbrake": _hand_r, "pause": _pause_r, "camera": _cam_r, "reset": _reset_r}
	if _nitro_on:
		o["nitro"] = _nitro_r
	if manual:
		o["up"] = _up_r
		o["down"] = _down_r
	if mode == "wheel":
		o["wheel"] = Rect2(_wheel_c - Vector2.ONE * _wheel_r, Vector2.ONE * _wheel_r * 2.0)
	elif mode == "buttons":
		o["left"] = _left_r
		o["right"] = _right_r
	return o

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
		"nitro": return _nitro_r.get_center()
		"up": return _up_r.get_center()
		"down": return _down_r.get_center()
		"camera": return _cam_r.get_center()
		"reset": return _reset_r.get_center()
	return _pause_r.get_center()

func release_all() -> void:
	if _looking_around():
		look_held.emit(false)
	_fingers.clear()
	throttle = 0.0
	brake = 0.0
	handbrake = 0.0
	nitro = false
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
		if _near_control(p):
			return
		r = Role.LOOK
		look_held.emit(true)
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
	if _nitro_on and p.distance_to(_nitro_r.get_center()) < _nitro_r.size.x * 0.5 + 6.0 * _u: return Role.NITRO
	if _throttle_r.grow(g).has_point(p) or _brake_r.grow(g).has_point(p): return Role.PEDAL
	if _hand_r.grow(5.0 * _u).has_point(p): return Role.HAND
	if map_rect.has_point(p): return Role.MAP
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
	elif f.role == Role.LOOK:
		look_moved.emit(p - (f.pos as Vector2))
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
	var looked: bool = _fingers[id].role == Role.LOOK
	# When the finger lifts, and after this event is through: its other half must not land on the page that opens.
	if _fingers[id].role == Role.MAP and map_rect.grow(30.0).has_point(_fingers[id].pos):
		(func() -> void: map_pressed.emit()).call_deferred()
	_fingers.erase(id)
	if looked and not _looking_around():
		look_held.emit(false)

func _looking_around() -> bool:
	for id: int in _fingers:
		if _fingers[id].role == Role.LOOK:
			return true
	return false

## A thumb that just misses a pedal or the wheel must not swing the camera.
func _near_control(p: Vector2) -> bool:
	var all := rects()
	for k: String in all:
		if (all[k] as Rect2).grow(22.0 * _u).has_point(p):
			return true
	return false

func _lock() -> float:
	return WHEEL_LOCK / float(Settings.values["steer_sens"])

func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	var gas := 0.0
	var stop := 0.0
	var hand := 0.0
	var gas_plus := false
	var side := 0.0
	var holding := false
	var up := 0.0
	var down := 0.0
	for id: int in _fingers:
		var f: Dictionary = _fingers[id]
		var p: Vector2 = f.pos
		match f.role:
			Role.PEDAL:
				# Sliding across changes pedal; height within the pedal sets how hard it is pressed.
				if absf(p.x - _throttle_r.get_center().x) / _throttle_r.size.x < absf(p.x - _brake_r.get_center().x) / _brake_r.size.x:
					gas = maxf(gas, _pressure(_throttle_r, p))
				else:
					stop = maxf(stop, _pressure(_brake_r, p))
			Role.HAND:
				hand = 1.0
			Role.NITRO:
				gas_plus = true
			Role.STEER_BTN:
				side = -1.0 if p.x < (_left_r.end.x + _right_r.position.x) * 0.5 else 1.0
			Role.WHEEL:
				holding = true
	throttle = gas
	brake = stop
	handbrake = hand
	nitro = gas_plus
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
	_p_nitro.put(1.0 if nitro_burning else 0.5 if nitro else 0.0)
	_p_bottle.put(nitro_level)
	for id: int in _fingers:
		if _fingers[id].role == Role.UP: up = 1.0
		elif _fingers[id].role == Role.DOWN: down = 1.0
	_p_up.put(up)
	_p_down.put(down)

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

## Draws a part of the sheet so that its body fills `r`; shadow and glow spill over the edge.
func _cut(n: Node2D, what: String, r: Rect2, edge: float = SOFT, tint: Color = Color.WHITE) -> void:
	var c: Rect2 = CUT[what]
	n.draw_texture_rect_region(SHEET, r.grow(edge * r.size.x / c.size.x), c.grow(edge), tint)

func _draw_wheel(n: Node2D, _v: float) -> void:
	_cut(n, "wheel", Rect2(-_wheel_r, -_wheel_r, _wheel_r * 2.0, _wheel_r * 2.0))

func _draw_pedal(n: Node2D, box: Rect2, v: float, what: String) -> void:
	# Travels a little under the foot.
	var r := Rect2(box.position + Vector2(0, 5.0 * _u * v), box.size)
	_cut(n, what, r)
	if v <= 0.0:
		return
	_cut(n, what + "_glow", r, SOFT, Color(1, 1, 1, 0.45 + 0.55 * v))
	var cols: int = STUDS[what][0]
	var rows: int = STUDS[what][1]
	var art: Vector2 = STUDS[what][3]
	var k := r.size.x / art.x
	for i in rows:
		# The row being reached fades in, so light pressure still shows.
		var lit := clampf(v * rows - (rows - 1 - i), 0.0, 1.0)
		if lit <= 0.0:
			continue
		var y := 36.0 + (art.y - 98.0) * i / (rows - 1.0)
		var span := (art.x - 2.0 * float(STUDS[what][2]) * y / art.y - 56.0) / (cols - 1.0)
		for j in cols:
			var c := r.position + Vector2(art.x * 0.5 + (j - (cols - 1) * 0.5) * span, y) * k
			_cut(n, what + "_stud", Rect2(c - Vector2.ONE * 13.0 * k, Vector2.ONE * 26.0 * k), 0.0, Color(1, 1, 1, lit))

func _draw_key(n: Node2D, r: Rect2, v: float, what: String) -> Color:
	_cut(n, what, r)
	if v > 0.0:
		var s := UI.box(Color(UI.ACCENT, 0.16), int(11.0 * _u))
		s.set_border_width_all(int(2.0 * _u))
		s.border_color = UI.ACCENT
		n.draw_style_box(s, r)
	return UI.ACCENT if v > 0.0 else UI.TEXT

func _draw_arrow(n: Node2D, r: Rect2, v: float, dir: float) -> void:
	var col := _draw_key(n, r, v, "key_tall")
	var c := r.get_center()
	var s := 17.0 * _u
	n.draw_polyline(PackedVector2Array([c + Vector2(-dir * s * 0.5, -s), c + Vector2(dir * s * 0.5, 0), c + Vector2(-dir * s * 0.5, s)]), col, 6.0 * _u, true)

func _draw_paddle(n: Node2D, r: Rect2, v: float, up: bool) -> void:
	var col := _draw_key(n, r, v, "key_wide")
	var c := r.get_center()
	n.draw_line(c - Vector2(11.0 * _u, 0), c + Vector2(11.0 * _u, 0), col, 4.5 * _u)
	if up:
		n.draw_line(c - Vector2(0, 11.0 * _u), c + Vector2(0, 11.0 * _u), col, 4.5 * _u)

func _draw_hand(n: Node2D, v: float) -> void:
	_cut(n, "hand_on" if v > 0.5 else "hand", _hand_r)

## The face: 0 ready, 0.5 pressed with nothing to burn, 1 burning.
func _draw_nitro(n: Node2D, v: float) -> void:
	var k := _nitro_r.size.x / NITRO_BODY
	var i := 2.0 if v > 0.75 else 1.0 if v > 0.25 else 0.0
	n.draw_texture_rect_region(NITRO, Rect2(Vector2.ONE * NITRO_FACE * -0.5 * k, Vector2.ONE * NITRO_FACE * k), Rect2(NITRO_FACE * i, 0.0, NITRO_FACE, NITRO_FACE))

## What is left, as a ring round the face. Amber while there is too little to light it.
func _draw_level(n: Node2D, v: float) -> void:
	var k := _nitro_r.size.x / NITRO_BODY
	if v > 0.005:
		n.draw_arc(Vector2.ZERO, NITRO_RING * k, -PI * 0.5, -PI * 0.5 + TAU * v, maxi(4, int(48.0 * v)), Color("4db8ff") if v > 0.10 else UI.ACCENT, 9.0 * k, true)

func _draw_top(n: Node2D, _v: float) -> void:
	_cut(n, "pause", _pause_r, THIN)
	_cut(n, "camera", _cam_r, THIN)
	_cut(n, "reset", _reset_r, THIN)

func _draw_tilt(n: Node2D, v: float) -> void:
	var s := UI.safe_rect(get_tree())
	var w := 190.0 * _u
	var r := Rect2(s.end.x - w if right_side else s.position.x, s.end.y - 30.0 * _u, w, 26.0 * _u)
	var plate := UI.box(Color(UI.INK, 0.72), int(13.0 * _u))
	plate.set_border_width_all(2)
	plate.border_color = Color(UI.TEXT, 0.45)
	n.draw_style_box(plate, r)
	var c := r.get_center()
	var x := c.x + (v - 0.5) * (r.size.x - 26.0 * _u)
	n.draw_line(c, Vector2(x, c.y), UI.ACCENT, 6.0 * _u)
	n.draw_line(c - Vector2(0, 8.0 * _u), c + Vector2(0, 8.0 * _u), Color(UI.TEXT, 0.7), 2.0 * _u)
	_cut(n, "gas_stud", Rect2(x - 10.0 * _u, c.y - 10.0 * _u, 20.0 * _u, 20.0 * _u), 0.0)
