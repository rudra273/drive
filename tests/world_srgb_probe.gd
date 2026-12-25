extends SceneTree
## Colour pipeline probe (Compatibility renderer): what does a known value read back as?
func _initialize() -> void: _run()
func _run() -> void:
	root.size = Vector2i(320, 200)
	print("PROBE hdr2d ", root.use_hdr_2d, " win ", DisplayServer.window_get_size())
	var im := Image.create_empty(64, 64, true, Image.FORMAT_RGBA8); im.fill(Color(0.5, 0.5, 0.5)); im.generate_mipmaps()
	var t := ImageTexture.create_from_image(im)
	var cam := Camera3D.new(); cam.position = Vector3(0, 0, 2); root.add_child(cam)
	var q := MeshInstance3D.new(); q.mesh = QuadMesh.new(); q.mesh.size = Vector2(4, 4); root.add_child(q)
	var we := WorldEnvironment.new(); root.add_child(we)
	for mode: String in ["none", "linear", "agx", "agx+glow"]:
		if mode != "none":
			var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.tonemap_mode = Environment.TONE_MAPPER_LINEAR if mode == "linear" else Environment.TONE_MAPPER_AGX; e.glow_enabled = mode.ends_with("glow"); we.environment = e
		for e: String in ["vec3(0.214)", "vec3(0.18)", "vec3(0.8)", "texture(t, UV).rgb", "texture(r, UV).rgb", "c"]:
			var s := Shader.new(); s.code = "shader_type spatial;\nrender_mode unshaded;\nuniform sampler2D t : source_color;\nuniform sampler2D r;\nuniform vec3 c : source_color;\nvoid fragment() { ALBEDO = %s; }" % e
			var m := ShaderMaterial.new(); m.shader = s; m.set_shader_parameter("t", t); m.set_shader_parameter("r", t); m.set_shader_parameter("c", Color(0.5, 0.5, 0.5)); q.material_override = m
			for i in 4: await process_frame
			print("PROBE %-9s %-22s -> %.3f" % [mode, e, root.get_texture().get_image().get_pixel(160, 100).r])
		var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color(0.5, 0.5, 0.5); q.material_override = sm
		for i in 4: await process_frame
		print("PROBE %-9s StandardMaterial .5     -> %.3f" % [mode, root.get_texture().get_image().get_pixel(160, 100).r])
	quit()
