extends SceneTree
## The loading page: the pictures of the world that gets ready come first, and a new one every two seconds. Exit code 1 on failure.
## HEAVY_MAX=100 tools/heavy.sh godot --headless -s res://tests/loading_test.gd   (with a window, out=<dir> also saves each page)
var fails := 0
func ok(c: bool, t: String) -> void:
	print("  ok    " if c else "  FAIL  ", t)
	fails += 0 if c else 1
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var out := ""
	for s in OS.get_cmdline_user_args(): out = s.trim_prefix("out=")
	var st := root.get_node("Settings"); st.use_profile("loadingtest")
	st.set_values({"quality": 1, "master_vol": 0.0, "prepare": "menu", "world_loading": "", "welcomed": true, "world": "snow"})
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main); current_scene = main
	await process_frame
	var sc: Control = main.screens
	ok(sc.PHOTO_WORLDS[sc._photo_order[0]] == "snow", "starts with the world it opens")
	while main.state != 1: await process_frame
	while (sc._pages["loading"] as Control).visible: await process_frame
	for w: String in ["snow", "city", "city", "desert", "desert", "island", "circuit", "forest", "hills", "country"]:
		sc.loading_for(w); sc.set_progress(0.6, "Loading"); sc.open("loading")
		var o: Array = sc._photo_order
		var sorted := o.duplicate(); sorted.sort()
		ok(sorted == range(sc.PHOTO_WORLDS.size()) and (w == "island" or sc.PHOTO_WORLDS[o[0]] == w), "%s: %s" % [w, o])
		var shown: Texture2D = null
		for r: TextureRect in (sc._pages["loading"] as Control).find_children("*", "TextureRect", true, false):
			if r.texture and r.texture.resource_path.begins_with("res://ui/loading/"): shown = r.texture
		ok(shown != null and shown.resource_path == sc.PHOTOS % (o[0] + 1), "  on screen: %s" % (shown.resource_path if shown else "nothing"))
		if out != "":
			for i in 5: await process_frame
			RenderingServer.force_draw(); root.get_texture().get_image().save_png("%s/%d.png" % [out, o[0]])
		sc.open("menu"); await process_frame
	sc.loading_for("city"); sc.open("loading")
	var last: int = sc._photo_i; var t0 := Time.get_ticks_msec(); var worst := 0
	var n := 0
	while n < 4 and Time.get_ticks_msec() - t0 < 4000:
		OS.delay_msec(100) # frames as slow as while loading
		await process_frame
		if sc._photo_i != last:
			last = sc._photo_i; n += 1
			worst = maxi(worst, absi(Time.get_ticks_msec() - t0 - 2000)); t0 = Time.get_ticks_msec()
	ok(n == 4 and worst < 400, "%d changes, at most %d ms off two seconds" % [n, worst])
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
