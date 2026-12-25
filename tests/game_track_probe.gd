extends SceneTree
## Finds colliders that block or are missing on the road: tools/heavy.sh godot --headless -s tests/game_track_probe.gd
func _initialize() -> void: _r.call_deferred()
func _r() -> void:
	var w = load("res://world/world.tscn").instantiate()
	root.add_child(w)
	await w.build()
	for i in 3: await physics_frame
	var sp = root.get_world_3d().direct_space_state
	var last := ""
	for s in range(0, int(w.track_length), 4):
		for lat in [-3.0, 0.0, 3.0]:
			var a: Transform3D = w.respawn_transform(s)
			var b: Transform3D = w.respawn_transform(s + 4)
			var q := PhysicsRayQueryParameters3D.create(a * Vector3(lat, 0.9, 0), b * Vector3(lat, 0.9, 0), 1)
			q.hit_back_faces = true
			var h = sp.intersect_ray(q)
			if h: print("= wall s=%d lat=%.0f surf=%s %s" % [s, lat, h.collider.get_meta("surface", -1), h.position])
			q.from = a * Vector3(lat, 4.0, 0); q.to = a * Vector3(lat, -3.0, 0)
			h = sp.intersect_ray(q)
			var hh: float = (a.affine_inverse() * h.position).y if h else -99.0
			if absf(hh + 0.05) > 0.25: print("= ground s=%d lat=%.0f height %.2f surf %s" % [s, lat, hh, h.collider.get_meta("surface", -1) if h else -1])
	quit()
