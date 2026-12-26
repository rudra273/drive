extends SceneTree
## Records the real mix of a scripted rev sweep to a WAV for analysis:
## godot --headless -s tests/game_audio.gd -- out=/tmp/x.wav [vehicle=bus]
class Fake extends RigidBody3D:
	signal gear_changed(g: int)
	signal impact(s: float, at: Vector3)
	signal nitro_changed(on: bool)
	var rpm := 900.0
	var engine_load := 0.0
	var on_limiter := false
	var throttle := 0.0
	var speed := 0.0
	var wheels: Array = []
	var nitro_active := false
	var nitro_level := 1.0
	var brake := 0.0
	var handbrake := 0.0
	var gear := 2

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "user://sweep.wav"
	var who := "car"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("vehicle="):
			who = a.substr(8)
	root.get_node("Settings").use_profile("audio")
	var car := Fake.new()
	car.freeze = true
	for i in 4:
		var w: RefCounted = (load("res://vehicle/wheel_state.gd") as GDScript).new()
		w.grounded = true
		w.load = 3600.0
		car.wheels.append(w)
	root.add_child(car)
	var au: Node = (load("res://audio/car_audio.gd") as GDScript).new()
	root.add_child(au)
	var cfg: Dictionary = (load("res://vehicle/registry.gd") as GDScript).call("find", who).sound
	au.setup(car, null, cfg)
	var low: float = cfg.bands[0]
	var top: float = float(cfg.bands[-1]) * 0.96
	var cap := AudioEffectRecord.new()
	cap.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, cap)
	cap.set_recording_active(true)
	au.start_engine()
	var t := 0.0
	var last := Time.get_ticks_usec()
	var shifted := false
	while t < 17.0:
		await process_frame
		var now := Time.get_ticks_usec()
		t += (now - last) / 1e6
		last = now
		if t < 2.0: # idle
			car.rpm = low * 0.85
		elif t < 8.0: # full-load sweep
			car.throttle = 1.0
			car.engine_load = 1.0
			car.rpm = lerpf(low, top, (t - 2.0) / 6.0)
			car.speed = (t - 2.0) * 5.0
		elif t < 9.0:
			car.on_limiter = true
		elif t < 12.0: # overrun
			if not shifted:
				shifted = true
				car.gear_changed.emit(3)
			car.on_limiter = false
			car.throttle = 0.0
			car.engine_load = 0.0
			car.rpm = lerpf(top * 0.97, top * 0.4, (t - 9.0) / 3.0)
			car.brake = 0.8 if t < 11.0 else 0.0
		elif t < 14.0: # slide
			for w: RefCounted in car.wheels:
				w.slip_intensity = 0.7
		elif t < 15.5: # gravel at speed
			for w: RefCounted in car.wheels:
				w.slip_intensity = 0.1
				w.surface = 2
		else:
			for w: RefCounted in car.wheels:
				w.surface = 1
			if t < 15.55:
				car.impact.emit(12.0, Vector3.ZERO)
	cap.set_recording_active(false)
	cap.get_recording().save_to_wav(out)
	print("wrote ", out, " voices ", au.voices())
	quit()
