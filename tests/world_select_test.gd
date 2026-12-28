extends SceneTree
## Taps every land and name of the world picker at several screen shapes: godot --headless -s tests/world_select_test.gd
## With a window and -- out=/dir it also saves pictures; the real mouse over the window can then disturb the taps.

const Worlds := preload("res://game/worlds.gd")
const UI := preload("res://ui/apex_ui.gd")
var failed := 0
var got := ""

func _initialize() -> void:
	_run.call_deferred()

func ok(good: bool, what: String) -> void:
	failed += int(not good)
	if not good:
		print("  FAIL ", what)

## A finger, the way the phone sends it: the engine makes the mouse events from it.
func _tap(p: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = down
		e.position = root.get_final_transform() * p
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
		await process_frame

func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.trim_prefix("out=")
	var list: Array[Dictionary] = []
	list.assign(Worlds.list())
	var s: Control = (load("res://ui/world_select.gd") as GDScript).new()
	s.theme = UI.theme()
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(s)
	s.hide()
	s.build(list)
	s.set_here("coast")
	s.picked.connect(func(id: String) -> void: got = id)
	for shape: Vector2i in [Vector2i(1560, 720), Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1024, 768)]:
		root.size = shape
		await process_frame
		await process_frame
		s.fit(root.get_visible_rect().grow_individual(-44, -28, -44, -28))
		s.show()
		for i in 4:
			await process_frame
		ok(s.chosen == "coast", "%s: opens on the current world" % shape)
		for i in list.size():
			var id: String = list[i].id
			var other: String = "desert" if id != "desert" else "snow"
			for where: String in ["land", "name"]:
				s.choose(other)
				got = ""
				var p: Vector2 = s._on_page(s._spots[id].at) if where == "land" else s.tags[i].get_global_rect().get_center()
				await _tap(p)
				ok(s.chosen == id and got == "", "%s: tap on the %s of %s chose %s" % [shape, where, id, s.chosen])
				await _tap(p)
				ok(got == "", "%s: double tap on the %s of %s only chooses" % [shape, where, id])
				s._since -= 1000
				await _tap(p)
				ok(got == id, "%s: second tap on the %s of %s starts it" % [shape, where, id])
			var r: Rect2 = s.tags[i].get_global_rect()
			ok(root.get_visible_rect().encloses(r), "%s: name of %s on the page" % [shape, id])
			ok(not r.intersects(s._panel.get_global_rect()), "%s: panel covers the name of %s" % [shape, id])
			for j in i:
				ok(not r.intersects(s.tags[j].get_global_rect()), "%s: names of %s and %s overlap" % [shape, id, list[j].id])
		s.choose("city")
		got = ""
		await _tap(s._go.get_global_rect().get_center())
		ok(got == "city", "%s: Drive here" % shape)
		s.choose("city")
		await _tap(s._on_page(Vector2(0.02, 0.02)))
		ok(s.chosen == "city", "%s: the sea is no world" % shape)
		if out != "" and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/sel_%dx%d.png" % [out, shape.x, shape.y])
		s.hide()
		await process_frame
		ok(s._border == null, "pictures are let go")
	print("world select: %s, %d failed" % ["PASS" if failed == 0 else "FAIL", failed])
	quit(int(failed > 0))
