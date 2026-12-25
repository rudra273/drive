extends RefCounted
## Rolling lap timing from track distance `s`. Pure logic: no scene access, so it can be tested directly.

signal lap_started
signal lap_finished(lap: Dictionary)
signal sector_done(index: int, time: float, diff: float)
signal invalidated(reason: String)

const STEP := 10.0

var length := 1000.0
var running := false
var valid := true
var lap_time := 0.0
var sector := 0
var splits := PackedFloat32Array([0, 0, 0])
var best_time := 0.0
var best_splits := PackedFloat32Array([0, 0, 0])
var best_trace := PackedFloat32Array()
var trace := PackedFloat32Array()
var laps: Array[Dictionary] = []
var delta := 0.0
var has_delta := false
var wrong_way := false
var _prev := -1.0
var _progress := 0.0
var _back := 0.0

func setup(track_length: float) -> void:
	length = maxf(track_length, 100.0)
	restart()

func restart() -> void:
	running = false
	valid = true
	lap_time = 0.0
	sector = 0
	laps.clear()
	wrong_way = false
	has_delta = false
	_prev = -1.0
	_back = 0.0

func set_best(time: float, sp: PackedFloat32Array, tr: PackedFloat32Array) -> void:
	best_time = time
	best_splits = sp
	best_trace = tr

## Standing start at distance s: times at once when the car is just past the line, else waits for the line.
func go(s: float) -> void:
	_prev = s
	if s < length * 0.5:
		_start(0.0, s)

func invalidate(reason: String) -> void:
	if running and valid:
		valid = false
		invalidated.emit(reason)

## After a teleport: continue from the new place without counting the jump as driving.
func teleported(s: float) -> void:
	_prev = s
	invalidate("Reset to road")
	if running:
		_progress = minf(_progress, s) if s < length * 0.9 or _progress > length * 0.5 else _progress

func step(s: float, speed: float, off_track: bool, dt: float) -> void:
	if _prev < 0.0:
		_prev = s
		return
	var ds := wrapf(s - _prev, -length * 0.5, length * 0.5)
	if running:
		lap_time += dt
	if off_track:
		invalidate("Track limits")
	if absf(ds) > maxf(10.0, speed * dt * 5.0 + 6.0):
		invalidate("Track cut")
		_progress += ds
		_prev = s
		return
	_back = clampf(_back + (dt if ds < -1.5 * dt else -3.0 * dt), 0.0, 1.5)
	wrong_way = _back > (0.3 if wrong_way else 1.0)
	_progress += ds
	var crossed := ds > 0.0 and _prev > length * 0.5 and s < length * 0.5
	if crossed:
		var after := dt * s / maxf(ds, 0.0001)
		if running and sector == 2 and _progress > length * 0.95:
			_finish(lap_time - after)
		elif running:
			invalidate("Track cut")
		_start(after, s)
	elif ds < 0.0 and s > length * 0.5 and _prev < length * 0.5:
		invalidate("Wrong way")
		running = false
	_prev = s
	if running:
		_advance()

func _start(t: float, s: float) -> void:
	running = true
	valid = true
	lap_time = t
	sector = 0
	splits = PackedFloat32Array([0, 0, 0])
	trace = PackedFloat32Array([0.0])
	_progress = s
	delta = 0.0
	has_delta = false
	lap_started.emit()

func _advance() -> void:
	while trace.size() * STEP <= _progress and trace.size() * STEP <= length:
		trace.append(lap_time)
	if sector < 2 and _progress >= length * (sector + 1) / 3.0:
		_close_sector(lap_time)
	has_delta = best_time > 0.0 and best_trace.size() > 2 and _progress > 20.0
	if has_delta:
		var x := clampf(_progress / STEP, 0.0, best_trace.size() - 1.001)
		var i := int(x)
		delta = lap_time - lerpf(best_trace[i], best_trace[i + 1], x - i)

func _close_sector(at: float) -> void:
	var before := 0.0
	for i in sector:
		before += splits[i]
	splits[sector] = at - before
	var ref := best_splits[sector] if best_time > 0.0 else 0.0
	sector_done.emit(sector, splits[sector], splits[sector] - ref if ref > 0.0 else 0.0)
	if sector < 2:
		sector += 1

func _finish(time: float) -> void:
	_close_sector(time)
	trace.append(time)
	var lap := {"time": time, "valid": valid, "splits": splits.duplicate(), "best": false, "diff": time - best_time if best_time > 0.0 else 0.0}
	if valid and (best_time <= 0.0 or time < best_time):
		lap["best"] = true
		set_best(time, splits.duplicate(), trace.duplicate())
	laps.append(lap)
	lap_finished.emit(lap)
