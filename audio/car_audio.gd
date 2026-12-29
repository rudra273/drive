extends Node
## All game sound. The engine is two players, on and off load. In each, AudioStreamSynchronized keeps five rpm
## loops sample-locked; all are authored at one reference rpm, so one pitch drives them and rpm crossfades never comb-filter.
## Load changes go through player volume, which the mixer ramps, so throttle stabs do not tick.
## Voices: 2 engine, squeal, road, loose ground, wind, kerb, nitro, water, the world outside (silent ones stop), shift, impact, pops or air brakes, UI.
## The roads and the world outside are real recordings: audio/SOURCES.md, audio/src/real.py.
## Which engine it is comes from the "sound" entry of vehicle/registry.gd; the last one is let go when another is chosen.

const DIR := "res://audio/wav/"
const SILENT := -60.0
## Frames repeated after each loop's end by audio/src/synth.py.
const GUARD := 16
## What is heard outside: loop -> gain, by day and in the dark.
const OUTSIDE := {
	"coast": [{"out_sea": 0.8}, {"out_sea": 0.8}],
	"desert": [{"out_desert": 0.8}, {"out_desert": 0.7, "out_cicadas": 0.2}],
	"city": [{"out_city": 1.0}, {"out_city": 1.0}],
	"snow": [{"out_snow": 1.0}, {"out_snow": 1.0}],
	"island": [{"out_jungle": 0.7, "out_sea": 0.6}, {"out_sea": 0.7, "out_cicadas": 0.4}],
	"country": [{"out_forest": 0.9}, {"out_cicadas": 0.4}],
	"hills": [{"out_forest": 0.5, "out_cicadas": 0.4}, {"out_cicadas": 0.5}],
	"forest": [{"out_forest": 1.0}, {"out_cicadas": 0.4}],
	"circuit": [{"out_crowd": 1.3}, {"out_crowd": 1.3}],
}
const OUTSIDE_FADE := 0.4 ## per second, from one world or time of day to another
const CROWD_REACH := Vector2(120.0, 700.0) ## m from the start line: all of it, and only a murmur

var car: RigidBody3D
var effects: Node
## Set by the game (game/water.gd).
var water: RefCounted
var _plunges := 0
## 0 outside, 1 inside the cabin.
var inside := 0.0
## 0 in the open, 1 in a tunnel.
var echo := 0.0
var running := false

var _engine := AudioStreamPlayer.new()
var _engine_off := AudioStreamPlayer.new()
var _sync := AudioStreamSynchronized.new()
var _sync_off := AudioStreamSynchronized.new()
var _bands := PackedFloat32Array()
var _ref := 4000.0
var _loud := Vector2(900.0, 7000.0)
var _pop_rpm := 4200.0 ## 0 = no pops
var _air: AudioStream ## air brakes, or null
var _air_held := 0.0
var _tyre_load := 3500.0
var _shift_pitch := 1.0
var _db := PackedFloat32Array()
var _loops := {}
var _outside := {} ## loop -> gain now
var _outside_to := {}
var _stands := Vector3.ZERO
var _snowy := 0.0 ## 1 = the roads have snow on them
var _damp := 0.0 ## 1 = they are wet
var _shift := AudioStreamPlayer.new()
var _impact := AudioStreamPlayer.new()
var _pop := AudioStreamPlayer.new()
var _ui := AudioStreamPlayer.new()
var _pops: Array[AudioStream] = []
var _ui_sounds := {}
var _hit_sounds := {}
var _rpm := 900.0
var _load := 0.0
var _on := 0.0
var _off := 0.72
var _pop_t := 0.0
var _limit_phase := 0.0
var _was_throttle := 0.0
var _overrun := 0.0
var _low: AudioEffectLowPassFilter
var _hall: AudioEffectReverb
var _hall_bus := 0
var _wet := -1.0
var _fade := 0.0
var _buzz_t := 0.0
var _roar := 0.0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_make_buses()
	_add(_engine, _sync, "Engine", SILENT)
	_add(_engine_off, _sync_off, "Engine", SILENT)
	for n: String in ["squeal", "road_asphalt", "road_wet", "road_snow", "road_gravel", "road_dirt", "wind", "kerb", "nitro", "splash",
			"out_city", "out_forest", "out_sea", "out_jungle", "out_desert", "out_snow", "out_cicadas", "out_crowd"]:
		var p := AudioStreamPlayer.new()
		_add(p, _looped(n), "World", SILENT)
		_loops[n] = p
	_add(_shift, load(DIR + "shift.wav"), "Engine", -9.0)
	for n: String in ["impact", "scrape", "plunge"]:
		_hit_sounds[n] = load(DIR + n + ".wav")
	_add(_impact, _hit_sounds["impact"], "World", 0.0)
	_impact.max_polyphony = 2
	for i in 3:
		_pops.append(load(DIR + "pop%d.wav" % i))
	_add(_pop, _pops[0], "Engine", -10.0)
	_pop.max_polyphony = 3
	for n: String in ["ui_tick", "ui_ok", "light", "go"]:
		_ui_sounds[n] = load(DIR + n + ".wav")
	_add(_ui, _ui_sounds["ui_tick"], "Master", -10.0)
	Settings.changed.connect(func(_k: String) -> void: _volumes())
	_volumes()

func _make_buses() -> void:
	for n: String in ["Hall", "Engine", "World"]: # a bus can only send to one before it
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, n)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master" if n == "Hall" else "Hall")
	_hall_bus = AudioServer.get_bus_index("Hall")
	if AudioServer.get_bus_effect_count(_hall_bus) == 0:
		var r := AudioEffectReverb.new()
		r.room_size = 0.72
		r.damping = 0.45
		r.hipass = 0.12
		r.predelay_msec = 28.0
		r.spread = 0.8
		AudioServer.add_bus_effect(_hall_bus, r)
	_hall = AudioServer.get_bus_effect(_hall_bus, 0) as AudioEffectReverb
	AudioServer.set_bus_effect_enabled(_hall_bus, 0, false)
	var e := AudioServer.get_bus_index("Engine")
	if AudioServer.get_bus_effect_count(e) == 0:
		AudioServer.add_bus_effect(e, AudioEffectLowPassFilter.new())
	_low = AudioServer.get_bus_effect(e, 0) as AudioEffectLowPassFilter
	_low.cutoff_hz = 18000.0
	_low.resonance = 0.5
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.8
		AudioServer.add_bus_effect(0, lim)

func _volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(Settings.values["master_vol"], 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Engine"), linear_to_db(maxf(Settings.values["engine_vol"], 0.0001)))

func _looped(n: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load(DIR + n + ".wav")
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(round(s.get_length() * s.mix_rate)) - GUARD
	return s

## One steady engine loop for the rivals of a race, authored at 3000 rpm (or 8000 rpm for Formula GP).
func loop(n: String) -> AudioStream:
	return _looped(n)

func rival_loop(formula: bool = false) -> AudioStream:
	return _looped("formula_8000_on" if formula else "buggy_3000_on")

## A car going past, closest RUSH_AT seconds after the start.
func rushes() -> Array[AudioStream]:
	return [load(DIR + "whoosh0.wav"), load(DIR + "whoosh1.wav"), load(DIR + "whoosh2.wav")]

## The world the car is in and its light. start: the start line, where the stands of the circuit are.
func set_place(id: String, dark: bool, start: Vector3) -> void:
	_outside_to = (OUTSIDE.get(id, [{}, {}]) as Array)[1 if dark else 0]
	for n: String in _outside_to:
		_outside.get_or_add(n, 0.0)
	_stands = start
	_snowy = 1.0 if id == "snow" else 0.0
	_damp = 1.0 if id == "city" and dark else 0.0

func _add(p: AudioStreamPlayer, s: AudioStream, bus: String, db: float) -> void:
	p.stream = s
	p.bus = bus
	p.volume_db = db
	add_child(p)

## Called again for every vehicle that is chosen.
func setup(c: RigidBody3D, fx: Node, cfg: Dictionary) -> void:
	car = c
	effects = fx
	_engine.stop()
	_engine_off.stop()
	_pop.stop()
	_bands = PackedFloat32Array(cfg.bands)
	_ref = cfg.ref
	_loud = Vector2(cfg.loud[0], cfg.loud[1])
	_pop_rpm = cfg.pops
	_tyre_load = cfg.tyre_load
	_shift_pitch = cfg.shift
	_air = load(DIR + "air_brake.wav") if cfg.air else null
	_air_held = 0.0
	_rpm = car.rpm
	_load = 0.0
	_overrun = 0.0
	_db.resize(_bands.size())
	_db.fill(SILENT)
	for q: AudioStreamSynchronized in [_sync, _sync_off]:
		q.stream_count = _bands.size()
		for b in _bands.size():
			q.set_sync_stream(b, _looped("%s_%d_%s" % [cfg.engine, int(_bands[b]), "on" if q == _sync else "off"]))
			q.set_sync_stream_volume(b, SILENT)
	car.connect("gear_changed", _on_gear)
	car.connect("impact", _on_impact)
	car.connect("nitro_changed", _on_nitro)

func start_engine() -> void:
	running = true

func stop_engine() -> void:
	running = false

func ui(n: String) -> void:
	_ui.stream = _ui_sounds[n]
	_ui.play()

## The door of the bus: a sigh of its air.
func door() -> void:
	if _air == null:
		return
	_pop.stream = _air
	_pop.pitch_scale = randf_range(1.15, 1.25)
	_pop.volume_db = -9.0 - inside * 2.0
	_pop.play()

func voices() -> int:
	var n := 0
	for c in get_children():
		if c is AudioStreamPlayer and (c as AudioStreamPlayer).playing:
			n += 1
	return n

func _on_gear(_g: int) -> void:
	if running:
		_shift.pitch_scale = randf_range(0.93, 1.06) * _shift_pitch
		_shift.play()
		if _pop_rpm > 0.0 and _load > 0.6 and _rpm > _pop_rpm * 1.07:
			_bang(-7.0)

func _bang(db: float) -> void:
	_pop.stream = _pops[randi() % 3]
	_pop.pitch_scale = randf_range(0.85, 1.2)
	_pop.volume_db = db + randf_range(-5.0, 0.0)
	_pop.play()

func _on_impact(strength: float, _at: Vector3) -> void:
	if not running or strength < 0.7:
		return
	_impact.stream = _hit_sounds["scrape" if strength < 2.5 else "impact"]
	_impact.pitch_scale = randf_range(0.9, 1.1)
	_impact.volume_db = clampf(linear_to_db(strength / 12.0), -20.0, 0.0)
	_impact.play()
	buzz(int(clampf(strength * 14.0, 25.0, 180.0)), clampf(strength / 10.0, 0.2, 1.0))

func _process(dt: float) -> void:
	if car == null:
		return
	var quiet := not running or get_tree().paused
	_fade = move_toward(_fade, 0.0 if quiet else 1.0, dt * (6.0 if quiet else 2.5))
	if _fade <= 0.0:
		if _engine.playing:
			_engine.stop()
			_engine_off.stop()
			for p: AudioStreamPlayer in _loops.values():
				p.stop()
		return
	if not _engine.playing:
		_engine.play()
		_engine_off.play()
	_engine_mix(dt)
	_world_mix()
	_outside_mix(dt)
	if water != null:
		_water_mix()
	_nitro_mix(dt)
	if _air:
		_air_brakes(dt)
	_kerb_buzz(dt)
	_echo_mix()

## Tunnel echo. Switched off in the open, where it costs nothing.
func _echo_mix() -> void:
	var wet := echo * 0.20 * (1.0 - inside * 0.4)
	if absf(wet - _wet) < 0.004:
		return
	if (wet > 0.0) != (_wet > 0.0):
		AudioServer.set_bus_effect_enabled(_hall_bus, 0, wet > 0.0)
	_wet = wet
	_hall.wet = wet
	_hall.dry = 1.0 - wet * 0.35

func _engine_mix(dt: float) -> void:
	_rpm = lerpf(_rpm, maxf(car.rpm, 500.0), 1.0 - exp(-dt * 30.0))
	_load = lerpf(_load, clampf(car.engine_load, 0.0, 1.0), 1.0 - exp(-dt * 18.0))
	var cut := 1.0
	if car.on_limiter:
		_limit_phase = fmod(_limit_phase + dt * 15.0, 1.0)
		cut = 0.35 if _limit_phase < 0.5 else 1.0
	_engine.pitch_scale = clampf(_rpm / _ref, 0.1, 3.0)
	_engine_off.pitch_scale = _engine.pitch_scale
	var top := _bands.size() - 1
	var b := 0
	while b < top - 1 and _rpm > _bands[b + 1]:
		b += 1
	var k := smoothstep(0.0, 1.0, clampf(inverse_lerp(_bands[b], _bands[b + 1], _rpm), 0.0, 1.0))
	_on = move_toward(_on, sqrt(clampf(_load * 1.15, 0.0, 1.0)) * cut, dt * 14.0)
	_off = move_toward(_off, sqrt(1.0 - _load) * 0.72, dt * 14.0)
	for i in _bands.size():
		# Bands are phase-locked, so linear weights (not equal-power) keep the level constant.
		var w := (1.0 - k) if i == b else k if i == b + 1 else 0.0
		_voice(i, w)
	var loud := lerpf(-5.5, -1.0, smoothstep(_loud.x, _loud.y, _rpm)) + lerpf(-3.0, 0.0, _load)
	loud += linear_to_db(maxf(_fade, 0.001)) + 1.5
	_engine.volume_db = loud + linear_to_db(maxf(_on, 0.001))
	_engine_off.volume_db = loud + linear_to_db(maxf(_off, 0.001))
	_low.cutoff_hz = lerpf(18000.0, 2600.0 + 2200.0 * _load, inside)
	# Unburnt fuel after lifting off at high rpm: a short irregular run of soft pops.
	if _pop_rpm <= 0.0:
		return
	var pedal: float = car.throttle
	if _was_throttle > 0.6 and pedal < 0.1 and _rpm > _pop_rpm:
		_overrun = randf_range(0.5, 1.1)
		_was_throttle = 0.0
	_was_throttle = lerpf(_was_throttle, pedal, 1.0 - exp(-dt * 9.0)) if pedal < _was_throttle else pedal
	_overrun = maxf(0.0, _overrun - dt)
	_pop_t -= dt
	if _overrun > 0.0 and _pop_t <= 0.0 and _rpm > _pop_rpm * 0.71:
		_pop_t = randf_range(0.05, 0.19)
		_bang(-13.0)

func _voice(i: int, gain: float) -> void:
	var db := linear_to_db(gain) if gain > 0.001 else SILENT
	if absf(db - _db[i]) > 0.15 or (db == SILENT and _db[i] != SILENT):
		_db[i] = db
		_sync.set_sync_stream_volume(i, db)
		_sync_off.set_sync_stream_volume(i, db)

func _world_mix() -> void:
	var v: float = car.speed
	var squeal := 0.0
	var hard := 0.0
	var loose := 0.0
	var gravel := 0.0
	var kerb := 0.0
	var n: int = car.wheels.size()
	var each := 1.0 / n
	for i in n:
		var w: RefCounted = car.wheels[i]
		if not w.grounded:
			continue
		if w.surface <= 1:
			hard += each
			squeal = maxf(squeal, smoothstep(0.13, 0.95, w.slip_intensity) * clampf(float(w.load) / _tyre_load, 0.25, 1.0))
			if w.surface == 1:
				kerb = 1.0
		elif w.surface < 5:
			loose += each
			if w.surface == 2:
				gravel += each
	var rush := clampf(v / 60.0, 0.0, 1.2)
	var cab := 1.0 - inside * 0.45
	_level("squeal", squeal * 0.62 * cab, 0.88 + 0.16 * squeal + 0.10 * rush)
	var roll := hard * pow(rush, 0.9) * 0.46 * cab
	_level("road_asphalt", roll * (1.0 - 0.45 * _snowy - 0.35 * _damp), 0.78 + 0.45 * rush)
	_level("road_wet", roll * _damp * 0.6, 0.85 + 0.3 * rush)
	var dig := smoothstep(0.5, 14.0, v) * 0.68 * cab
	_level("road_snow", (roll * 0.7 + loose * dig) * _snowy, 0.8 + 0.35 * rush)
	_level("road_gravel", gravel * dig * (1.0 - _snowy), 0.75 + 0.45 * rush)
	_level("road_dirt", (loose - gravel) * dig * (1.0 - _snowy), 0.78 + 0.45 * rush)
	_level("wind", pow(rush, 1.9) * 0.62 * cab, 0.75 + 0.55 * rush)
	# Rib spacing 0.6 m, 8 ribs per second at pitch 1.
	_level("kerb", kerb * smoothstep(1.0, 9.0, v) * 0.75, clampf(v / 0.6 / 8.0, 0.4, 3.2))

## Birds, sea, wind, streets. Clear at a standstill, under the engine and the wind at speed, faint in a cabin and in a tunnel.
func _outside_mix(dt: float) -> void:
	var clear := (1.0 - 0.6 * clampf(car.speed / 45.0, 0.0, 1.0)) * (1.0 - inside * 0.5) * (1.0 - echo * 0.85)
	for n: String in _outside:
		var g := move_toward(float(_outside[n]), float(_outside_to.get(n, 0.0)), dt * OUTSIDE_FADE)
		_outside[n] = g
		if n == "out_crowd":
			g *= lerpf(1.0, 0.12, smoothstep(CROWD_REACH.x, CROWD_REACH.y, car.global_position.distance_to(_stands)))
		_level(n, g * clear, 1.0)

## Water rushing round the tyres, and the slap of driving into it.
func _water_mix() -> void:
	var v := clampf(absf(car.speed) / 16.0, 0.0, 1.2)
	_level("splash", sqrt(water.share) * smoothstep(0.02, 0.9, v) * 0.85 * (1.0 - inside * 0.4), 0.80 + 0.30 * v)
	if water.plunges != _plunges:
		_plunges = water.plunges
		_impact.stream = _hit_sounds["plunge"]
		_impact.pitch_scale = randf_range(0.9, 1.1) * lerpf(1.15, 0.9, water.plunge)
		_impact.volume_db = lerpf(-16.0, -3.0, water.plunge) - inside * 4.0
		_impact.play()
		buzz(int(20.0 + 50.0 * water.plunge), 0.2 + 0.4 * water.plunge)

## A jet of burning gas over the engine. It leaps in with a bang and dies away.
func _nitro_mix(dt: float) -> void:
	_roar = move_toward(_roar, 1.0 if car.nitro_active else 0.0, dt * (9.0 if car.nitro_active else 4.0))
	_level("nitro", _roar * 0.75 * (1.0 - inside * 0.35), 0.90 + 0.14 * _roar + 0.10 * clampf(car.speed / 60.0, 0.0, 1.0))

## Air brakes let their pressure go when the pedal comes up: louder the longer and harder it was held.
func _air_brakes(dt: float) -> void:
	var pedal: float = maxf(car.brake, car.handbrake) if car.gear >= 0 else 0.0
	if pedal > 0.12:
		_air_held = minf(_air_held + dt * (0.6 + pedal), 1.5)
	elif _air_held > 0.0:
		if _air_held > 0.2:
			_pop.stream = _air
			_pop.pitch_scale = randf_range(0.94, 1.05)
			_pop.volume_db = lerpf(-20.0, -7.0, _air_held / 1.5) - inside * 3.0
			_pop.play()
		_air_held = 0.0

func _on_nitro(on: bool) -> void:
	if running and on:
		_bang(-5.0)
		buzz(45, 0.5)

func _level(n: String, gain: float, pitch: float) -> void:
	var p: AudioStreamPlayer = _loops[n]
	if gain < 0.003 and p.volume_db < -48.0:
		if p.playing:
			p.stop()
		return
	if not p.playing:
		p.volume_db = SILENT
		p.play(randf() * 1.5)
	var now := db_to_linear(p.volume_db)
	p.volume_db = linear_to_db(maxf(lerpf(now, gain * _fade, 0.25), 0.0005))
	p.pitch_scale = pitch

func _kerb_buzz(dt: float) -> void:
	_buzz_t -= dt
	if effects and effects.on_kerb and _buzz_t <= 0.0 and car.speed > 5.0 and not get_tree().paused:
		_buzz_t = 0.09
		buzz(16, 0.35)

static func buzz(ms: int, strength: float) -> void:
	if not Settings.values["haptics"]:
		return
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, clampf(strength, 0.05, 1.0))
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, strength * 0.6, strength, ms / 1000.0)
