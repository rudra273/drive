extends Node
## Gets the shaders of all other worlds ready, so that no crossing has to: behind the first loading screen, or, if the player chose that,
## quietly while they are in the menu (Settings "prepare").
## Compiling one stops the picture for up to a tenth of a second, and it cannot be done beside the drawing. So they are taken one at a
## time, with a pause after each slow one, never just after a touch, and the showroom camera stands still meanwhile.
## The phone keeps what was compiled: from the second start on all of this is over in a moment.

const Warmup := preload("res://game/shader_warmup.gd")
const Worlds := preload("res://game/worlds.gd")
const GAP_MS := 120 ## rest after a slow one
const SLOW_MS := 30
const TOUCH_MS := 700 ## hands off after a touch
const AT_ONCE := 3 ## behind the loading screen

enum Rush { NONE, NEAR, ALL }

## Behind a loading screen, as fast as possible: only what the exits of the present world need, or everything.
var rush := Rush.NONE

## Shaders of the vehicles, from game/garage_stock.gd.
var vehicles: Array[String] = []

var _m: Node
var _near: Array[String] = []
var _rest: Array[String] = []
var _tier := 0
var _lamp := SpotLight3D.new()
var _lit := false
var _batch: Array[String] = [] ## being drawn, first without and then with the lamp
var _shown: Array[Node] = []
var _age := 0
var _at := 0
var _wait_until := 0
var _t0 := 0
var _worst := 0
var _n := 0

func setup(main: Node) -> void:
	_m = main
	process_mode = PROCESS_MODE_ALWAYS
	_lamp.spot_range = 60.0
	_lamp.spot_angle = 60.0
	_lamp.light_energy = 0.001
	_lamp.visible = false
	add_child(_lamp)

## What is still missing, seen from this world: those behind its exits first.
func plan(world: Node3D, tier: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_drop()
	_tier = tier
	_near.clear()
	_rest.clear()
	if world.has_method("exits"):
		for e: Dictionary in world.exits():
			if e.available:
				_add(_near, str(e.to))
	_take(_rest, vehicles)
	for w: Dictionary in Worlds.list():
		_add(_rest, str(w.id))
	_t0 = Time.get_ticks_msec()
	_worst = 0
	_n = 0

func _add(to: Array[String], id: String) -> void:
	_take(to, Array(Warmup.listed(id, _tier)))

func _take(to: Array[String], keys: Array) -> void:
	for k: String in keys:
		if not Warmup.is_done(_tier, k) and not k in _near and not k in to:
			to.append(k)

func left(what: Rush) -> int:
	return _near.size() + (_rest.size() if what == Rush.ALL else 0)

## The showroom camera waits for this.
func busy() -> bool:
	return not (_near.is_empty() and _rest.is_empty())

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton:
		_wait_until = Time.get_ticks_msec() + TOUCH_MS

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	if not _shown.is_empty():
		_age += 1
		if _age == 1: # the frame with the new shader in it has just been drawn
			_worst = maxi(_worst, now - _at)
			if now - _at > SLOW_MS:
				_wait_until = maxi(_wait_until, now + GAP_MS)
			return
		_clear()
		if _lit:
			_finish_batch()
		else:
			_lit = true
		return
	if not busy() or Warmup.running > 0:
		return
	if rush != Rush.NONE:
		if left(rush) == 0:
			return
	elif _m.state != _m.State.MENU or now < _wait_until:
		return
	if _batch.is_empty():
		var from := _rest if _near.is_empty() else _near
		_batch.assign(from.slice(0, AT_ONCE if rush != Rush.NONE else 1))
		_lit = false
	_draw()

func _draw() -> void:
	var cam: Camera3D = _m.camera
	_lamp.global_transform = cam.global_transform
	_lamp.visible = _lit
	for k in _batch:
		var n := Warmup.stand_in(k)
		if n:
			add_child(n)
			n.global_transform = cam.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.3 * _shown.size() - 0.3, 0.0, 3.0)) # behind the camera
			_shown.append(n)
	_age = 0
	_at = Time.get_ticks_msec()
	if _shown.is_empty(): # not in this install
		_finish_batch()

func _clear() -> void:
	for n in _shown:
		n.free()
	_shown.clear()
	_lamp.visible = false

func _finish_batch() -> void:
	_n += _batch.size()
	var near := not _near.is_empty()
	for k in _batch:
		Warmup.mark_done(_tier, k)
		_near.erase(k)
		_rest.erase(k)
	_batch.clear()
	_lamp.visible = false
	if OS.is_debug_build() and ((near and _near.is_empty()) or not busy()):
		print("PREP %s: %d shaders in %d ms, longest %d ms" % ["neighbours" if busy() else "all", _n, Time.get_ticks_msec() - _t0, _worst])

func _drop() -> void:
	_clear()
	_batch.clear()
	_lit = false
