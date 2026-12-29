extends SceneTree
## The recorded sounds in the real game: every loop closes, each world has its own, the road under the wheels is heard. Exit code 1 on failure.
## Runs in real time. HEAVY_MAX=170 tools/heavy.sh godot --headless -s res://tests/sound_test.gd -- worlds=city,snow out=<dir for a recording of each>

var a := {"worlds": "coast,desert,city,snow,island,country,hills,forest,circuit", "out": ""}
var fails := 0
var main: Node

func _initialize() -> void:
	_run.call_deferred()

func ok(cond: bool, what: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + what)
	fails += 0 if cond else 1

func _db(s: AudioStreamWAV) -> float:
	if s == null: return -99.0
	var d := s.data
	var sum := 0.0
	var n := 0
	for i in range(0, d.size() - 1, 14):
		var v := d.decode_s16(i) / 32768.0
		sum += v * v
		n += 1
	return linear_to_db(sqrt(sum / maxi(n, 1)) + 0.00001)

func _rec(bus: String) -> AudioEffectRecord:
	var e := AudioEffectRecord.new()
	e.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), e)
	return e

func _heard() -> Array:
	var o := []
	for n: String in main.audio._loops:
		var p: AudioStreamPlayer = main.audio._loops[n]
		if p.playing and p.volume_db > -40.0: o.append(n)
	return o

func _wait(sec: float) -> void:
	var end := Time.get_ticks_msec() + int(sec * 1000)
	while Time.get_ticks_msec() < end: await process_frame

func _run() -> void:
	for s in OS.get_cmdline_user_args(): a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	var st := root.get_node("Settings")
	st.use_profile("soundtest")
	st.set_values({"quality": 0, "master_vol": 1.0, "prepare": "menu", "world_loading": "", "welcomed": true, "world": (a.worlds as String).get_slice(",", 0), "vehicle": "car", "camera": 0, "traffic": true})
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while main.state != 1: await process_frame
	for n: String in main.audio._loops:
		var s: AudioStreamWAV = main.audio._loops[n].stream
		var f := FileAccess.open("res://audio/wav/%s.wav" % n, FileAccess.READ).get_buffer(44)
		var frames := f.decode_u32(40) / f.decode_u16(32)
		if s.loop_end != frames - 16: ok(false, "%s: loop ends at %d of %d" % [n, s.loop_end, frames])
	var recs := [_rec("World"), _rec("Engine"), _rec("Master")]
	for w in (a.worlds as String).split(","):
		if main.state != 1: main.to_menu()
		if main.world_id != w: await main.switch_world(w)
		await main.start_drive("free")
		while main.state != 3: await process_frame
		main.input.active = false
		main.car.throttle = 0.0
		main.car.handbrake = 1.0
		await _wait(2.0)
		var want: Dictionary = main.audio.OUTSIDE[w][1 if main.world.is_dark() else 0]
		var line := "%-8s" % w
		for part in 2:
			for r: AudioEffectRecord in recs: r.set_recording_active(true)
			if part == 0:
				await _wait(3.0)
			else:
				main.car.handbrake = 0.0
				main.car.throttle = 1.0
				await _wait(4.5)
			var h := _heard()
			if part == 0:
				ok(want.keys().all(func(n: String) -> bool: return n in h) and h.filter(func(n: String) -> bool: return n.begins_with("out_")).size() == want.size(), "%s: outside %s" % [w, h])
			else:
				ok(h.any(func(n: String) -> bool: return n.begins_with("road_")), "%s: at %d km/h %s" % [w, main.car.speed * 3.6, h])
			line += "  %s world %.0f engine %.0f dB" % ["standing" if part == 0 else "driving", _db(recs[0].get_recording()), _db(recs[1].get_recording())]
			if a.out != "" : recs[2].get_recording().save_to_wav("%s/%s_%d.wav" % [a.out, w, part])
			for r: AudioEffectRecord in recs: r.set_recording_active(false)
		print(line, ", voices ", main.audio.voices())
	# a car that comes the other way is heard passing, once
	var t: Node3D = main.traffic
	if t._on:
		t.set_process(false)
		t.set_physics_process(false)
		t._rush.stop(); t._rush_wait.clear(); t._rush_of = null
		main.car.linear_velocity = -main.car.global_basis.z * 15.0
		var r: RefCounted = t.Ride.new()
		r.id = 9999
		r.v = 15.0
		r.from = Transform3D(main.car.global_basis.rotated(Vector3.UP, PI), Vector3.ZERO)
		r.pos = main.car.global_transform * Vector3(-3, 0, -60)
		t._passing([r, null], 0.016)
		ok(not t._rush.playing, "far away: no rush yet")
		r.pos = main.car.global_transform * Vector3(-3, 0, -15)
		t._passing([r, null], 0.016)
		ok(t._rush.playing, "a car goes past: the rush of air")
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
