extends SceneTree
## CPU cost per rendered frame at 60 fps (2 physics ticks), and what each system contributes.
## tools/heavy.sh godot --headless --fixed-fps 60 -s tests/perf_bench.gd
var main: Node

func _initialize() -> void:
	_run.call_deferred()

func _measure(n: int) -> float:
	var t := Time.get_ticks_usec()
	for i in n:
		await process_frame
	return (Time.get_ticks_usec() - t) / 1000.0 / n

func _run() -> void:
	root.get_node("Settings").use_profile("bench")
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	while main.car == null or not main.screens.visible or main.get("state") == null:
		await process_frame
	for i in 120:
		await process_frame
	await main.start_drive("free")
	for i in 300:
		await process_frame
	Input.action_press("throttle") if InputMap.has_action("throttle") else null
	for i in 120:
		await process_frame
	var base: float = await _measure(400)
	print("BASE %.3f ms/frame  v %.0f" % [base, main.car.linear_velocity.length() * 3.6])
	var nodes := {"car": main.car, "visual": main.visual, "hud": main.hud, "touch": main.touch, "effects": main.effects, "ghost": main.ghost,
		"camera": main.camera, "audio": main.audio, "timer": main.timer, "world": main.world, "input": main.input, "quality": main.quality, "main": main}
	for k: String in nodes:
		var n: Variant = nodes[k]
		if not n is Node:
			continue
		var a: bool = n.is_processing()
		var b: bool = n.is_physics_processing()
		n.set_process(false)
		n.set_physics_process(false)
		var m: float = await _measure(200)
		n.set_process(a)
		n.set_physics_process(b)
		var again: float = await _measure(100)
		print("%-8s saves %.3f ms (baseline now %.3f)" % [k, again - m, again])
	main.car.freeze = true
	print("car frozen: %.3f" % await _measure(200))
	quit()
