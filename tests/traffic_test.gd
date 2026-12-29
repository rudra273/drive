extends SceneTree
## Other cars on the road, in the real game. Exit code 1 on failure.
## HEAVY_MAX=150 tools/heavy.sh godot --headless --fixed-fps 60 -s res://tests/traffic_test.gd -- worlds=city,country
## parts: flow (they drive for `secs` around places and never run into each other), hit (the player drives into some), block (the player stands in the way)
## With a window, out=<dir> also takes pictures.

var a := {"worlds": "city,country,hills,desert,snow,island,forest", "parts": "flow,block,hit", "out": "", "secs": "40", "quality": "1", "time": "0", "seed": "5"}
var fails := 0
var main: Node
var t: Node3D
var eye: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func ok(cond: bool, what: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + what)
	if not cond:
		fails += 1

func _run() -> void:
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	seed(int(a.seed))
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 1
	var st := root.get_node("Settings")
	st.use_profile("traffictest")
	st.set_values({"quality": int(a.quality), "master_vol": 0.0, "prepare": "menu", "world_loading": "", "world": (a.worlds as String).get_slice(",", 0), "vehicle": "car", "camera": 0, "traffic": true})
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	while main.state != 1:
		await process_frame
	t = main.traffic
	for w in (a.worlds as String).split(","):
		if main.state != 1:
			main.to_menu()
		if main.world_id != w:
			await main.switch_world(w)
		main._set_time(int(a.time))
		await main.start_drive("free")
		while main.state != 3:
			await process_frame
		main.input.active = false
		print("--- %s: %d roads of %d in use, %d junctions, %d with lights" % [w, Array(t._net.use).count(1), t._net.edges.size(), t._net.exits_of.size(), t._net.lights.size()])
		for p in (a.parts as String).split(","):
			await call("_t_" + p, w)
	main.to_menu()
	ok(t.rides.is_empty(), "nobody in the menu")
	main.queue_free()
	await process_frame
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

func _shot(n: String, from: Vector3, to: Vector3) -> void:
	if (a.out as String).is_empty():
		return
	if eye == null:
		eye = Camera3D.new()
		eye.fov = 55.0
		eye.far = 4000.0
		root.add_child(eye)
	var was: Camera3D = t._camera
	eye.look_at_from_position(from, to)
	eye.make_current()
	t._camera = eye
	main.hud.visible = false
	main.touch.visible = false
	for i in 3:
		await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("%s/%s.png" % [a.out, n])
	t._camera = was
	was.make_current()

## Overlap of two boxes on the ground, by the axes of both.
func _meet(p: Object, q: Object) -> bool:
	if absf(p.pos.y - q.pos.y) > 3.0:
		return false
	for f: Array in [[p, q], [q, p]]:
		var l: Vector3 = f[0].from.affine_inverse() * f[1].from.origin
		var b: Basis = f[0].from.basis.inverse() * f[1].from.basis
		var ex: float = absf(b.x.x) * f[1].half.y + absf(b.z.x) * f[1].half.x
		var ez: float = absf(b.x.z) * f[1].half.y + absf(b.z.z) * f[1].half.x
		if absf(l.x) > ex + f[0].half.y - 0.05 or absf(l.z) > ez + f[0].half.x - 0.05:
			return false
	return true

func _t_flow(w: String) -> void:
	var spots: Array = main._places
	var each := float(a.secs) / 2.0
	var least := 99
	var met := {}
	var moving := 0
	var seen := 0
	var turns := {}
	var cost := 0
	var ticks := 0
	var red := 0
	var high := 0.0
	var ahead := 0
	var looks := 0
	for s in 2:
		var at: Transform3D = spots[(s * 3 + 1) % spots.size()].transform
		main._put_car(main.world.road_transform(at.origin, -at.basis.z))
		# aside, so that only the others matter
		main.car.global_position += main.car.global_basis.x * 9.0 + Vector3.UP * 0.5
		main.car.freeze = true
		t.cost = 0
		for k in int(each * 60.0):
			await physics_frame
			ticks += 1
			if k < 5:
				continue
			least = mini(least, t.rides.size())
			for i in t.rides.size():
				var r: Object = t.rides[i]
				seen += 1
				moving += 1 if r.v > 1.0 else 0
				if r.turning:
					turns[r.id] = true
					if r.d < r.v / 60.0 and t._net.lights.has(r.node) and t._green(r) == 0:
						red += 1
				if k % 6:
					continue
				r.from = t._pose(r, 0.0)
				r.pos = r.from.origin
				if r.pos.distance_to(main.car.global_position) < 200.0:
					var g: float = main.world.nearest_road(r.pos).pos.y
					high = maxf(high, absf(r.pos.y - g))
				for j in i:
					if _meet(r, t.rides[j]):
						met["%d-%d %s" % [r.id, t.rides[j].id, r.pos.snappedf(0.1)]] = true
			if k % 60 == 30:
				looks += 1
				for r in t.rides:
					var l: Vector3 = main.car.global_transform.affine_inverse() * r.pos
					ahead += 1 if l.z < 0.0 and l.z > -160.0 and absf(l.x) < 25.0 else 0
		cost += t.cost
		if s == 0 and not t.rides.is_empty():
			var c: Vector3 = main.car.global_position
			await _shot("%s_a" % w, c + Vector3(0, 14, 0) - main.car.global_basis.z * -24.0, c - main.car.global_basis.z * 20.0)
			var best: Object = t.rides[0]
			for r in t.rides:
				if r.pos.distance_to(c) < best.pos.distance_to(c):
					best = r
			var x: Transform3D = t._pose(best, 0.0)
			await _shot("%s_b" % w, x * Vector3(-5.5, 2.4, -9.0), x * Vector3(0, 0.6, 0))
		main.car.freeze = false
	ok(least >= mini(t.most_in(w), 3), "never fewer than %d of %d on the road" % [least, t.most_in(w)])
	ok(met.size() == 0, "nobody runs into anybody: %s" % [met.keys().slice(0, 6)])
	ok(float(moving) / maxf(seen, 1.0) > 0.45, "%d%% of the time on the move, %d turned off, %d ran a red light, up to %.1f m above the road's middle" % [moving * 100 / maxi(seen, 1), turns.size(), red, high])
	ok(red == 0, "red lights are kept")
	print("        cost %.0f us per tick, %.1f on the 160 m ahead" % [float(cost) / ticks, float(ahead) / looks])

## Puts a ride `far` metres in front of the player in the player's lane or against it.
func _put(far: float, against: bool, kind: int) -> Object:
	for i in 400:
		var id: String = t._id
		t._id = "" # anywhere, not only on the player's street
		t._begin(randi() % t._net.starts.size(), Vector3(9e5, 0, 0), 0.0, true)
		t._id = id
		if t.rides.is_empty():
			continue
		var r: Object = t.rides[-1]
		if (kind > 1 and not t._net.wide[r.edge]) or t._net.end(r.edge, r.dir) - r.d < 90.0 or r.d - t._net.begin(r.edge, r.dir) < 60.0:
			t._remove(r)
			continue
		var m: Dictionary = t._models[kind]
		r.kind = kind
		r.half = Vector2(m.half[0], m.half[1])
		r.axle = (float(m.axles[0]) + float(m.axles[1])) * 0.5
		r.mass = m.mass
		r.radius = m.radius
		var x: Transform3D = t._pose(r, 0.0)
		var p: Vector3 = t.at(r, far if against else -far, 0.0) + Vector3.UP * 0.3
		x.origin = p
		if against:
			x.basis = x.basis.rotated(Vector3.UP, PI)
		main._put_car(x)
		t._last = p
		return r
	return null

func _t_block(_w: String) -> void:
	t.clear()
	t._tier = 1
	var r := _put(45.0, false, 0)
	# in front of it instead: it must stop, wait, and go round
	var x: Transform3D = t._pose(r, 0.0)
	x.origin = t.at(r, 40.0, 0.0) + Vector3.UP * 0.3
	main._put_car(x)
	main.car.freeze = true
	t._last = x.origin
	var id: int = r.id
	var closest := INF
	var past := false
	var stopped := false
	for k in 60 * 25:
		await physics_frame
		if not is_instance_valid(r) or not r in t.rides:
			break
		if r.id == id:
			var l: Vector3 = main.car.global_transform.affine_inverse() * t._pose(r, 0.0).origin
			stopped = stopped or (r.v < 0.3 and l.z > 0.0 and l.z < 14.0)
			if absf(l.x) < 1.7:
				closest = minf(closest, absf(l.z) - r.half.x - t._full.x)
			if l.z < -8.0:
				past = true
				break
	ok(stopped and closest > 0.3, "stops behind the player, %.1f m left" % closest)
	ok(past, "then goes round")
	ok(r.state == 0, "without a knock")
	main.car.freeze = false

func _t_hit(_w: String) -> void:
	for q: Array in [[0, false, 24.0], [3, false, 20.0], [1, true, 16.0], [5, false, 20.0]]:
		t.clear()
		var r := _put(24.0, q[1], q[0])
		var v: float = q[2]
		main.car.linear_velocity = -main.car.global_basis.z * v
		var hit := false
		var slowest := v
		var kick := 0.0
		var up := 0.0
		var level := 1.0
		var gap := INF
		var since := 0
		var last: Vector3 = main.car.linear_velocity
		for k in 60 * 6:
			var l: Vector3 = main.car.global_transform.affine_inverse() * r.pos
			main.car.steer = clampf(atan2(l.x, -l.z), -0.4, 0.4) if not hit else 0.0
			main.car.throttle = 0.6 if not hit else 0.0
			main.car.brake = 0.0 if not hit else 0.6
			await physics_frame
			kick = maxf(kick, (main.car.linear_velocity - last).length())
			last = main.car.linear_velocity
			hit = hit or r.state == 2
			gap = minf(gap, main.car.global_position.distance_to(r.pos))
			if hit:
				slowest = minf(slowest, main.car.linear_velocity.length())
				since += 1
				if since < 60: # the second after the knock, not where the road or the slope leads later
					up = maxf(up, main.car.linear_velocity.y)
					level = minf(level, main.car.global_basis.y.y)
			if hit and k % 60 == 30:
				await _shot("hit%d" % q[0], main.car.global_transform * Vector3(-7, 4, 6), r.pos)
		var fine: bool = level > 0.6 and up < 5.0
		ok(hit and fine, "%s %s at %.0f m/s: knock %.1f m/s, it moved off at %.1f, upright %.2f; player up %.1f m/s, level %.2f, centres %.1f m apart at best" % [t._models[q[0]].name, "head on" if q[1] else "from behind", v, kick, r.v, r.from.basis.y.y, up, level, gap])
		# and back on the road afterwards, or away
		if q[0] == 0:
			main._put_car(main.world.road_transform(r.pos + Vector3(25, 0, 25), Vector3.FORWARD))
			t._last = main.car.global_position
			for k in 60 * 12:
				await physics_frame
				if r.state == 0 or not r in t.rides:
					break
			print("        after 12 s: ", "driving again" if r.state == 0 else "gone" if not r in t.rides else "still standing there")

## What the others add to a picture: drawn and not drawn, at the places and on the roads between, per level.
func _t_budget(_w: String) -> void:
	for q in 3:
		main._on_tier(q)
		var worst := Vector2.ZERO
		var all := Vector2.ZERO
		for s in 10:
			var i: int = randi() % int(t._net.starts.size())
			main._put_car(main.world.road_transform(t._net.starts[i], t._net.heading(t._net.start_edge[i], 1, t._net.start_d[i])))
			for k in 40:
				await process_frame
			var o: Array[Vector2] = []
			for on: bool in [true, false]:
				if not on:
					t.set_process(false)
					for n in t._near + [t._far, t._blob]:
						n.visible = false
				await process_frame
				await process_frame
				RenderingServer.force_draw(false)
				o.append(Vector2(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
			t.set_process(true)
			worst = worst.max(o[0] - o[1])
			all = all.max(o[0])
			if q == 1 and s < 6:
				await _shot("%s_s%d" % [_w, s], main.car.global_transform * Vector3(0, 3.2, 8), main.car.global_transform * Vector3(0, 1.0, -12))
		ok(worst.x <= [12.0, 30.0, 45.0][q] and worst.y <= [8, 16, 16][q], "level %d: traffic adds up to %dk triangles and %d draws; the whole game up to %dk and %d" % [q, worst.x, worst.y, all.x, all.y])
