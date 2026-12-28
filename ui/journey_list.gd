extends ScrollContainer
## The journeys that can be driven in this build, side by side: what they are, how far the player is, and buttons to set off.

const UI := preload("res://ui/apex_ui.gd")
const Parts := preload("res://ui/parts.gd")
const WorldCard := preload("res://ui/world_card.gd")
const Journeys := preload("res://game/journeys.gd")

signal picked(id: String, afresh: bool)
signal click

var _row := HBoxContainer.new()

func _init() -> void:
	vertical_scroll_mode = SCROLL_MODE_DISABLED
	_row.size_flags_horizontal = SIZE_EXPAND_FILL
	_row.size_flags_vertical = SIZE_EXPAND_FILL
	_row.add_theme_constant_override("separation", 16)
	add_child(_row)

## Every time the page opens: worlds, places and progress may have changed.
func refresh(worlds: Array[Dictionary], vehicles: Array[Dictionary]) -> void:
	for c in _row.get_children():
		_row.remove_child(c)
		c.queue_free()
	var all := Journeys.list()
	for j in all:
		_row.add_child(_card(j, worlds, vehicles))
	if all.is_empty():
		_row.add_child(UI.label("No journey can be driven with the worlds of this install.", 28, UI.MUTED))

func _card(j: Dictionary, worlds: Array[Dictionary], vehicles: Array[Dictionary]) -> Control:
	var saved: Dictionary = Settings.journey(j.id)
	var done: Array = saved.get("done", [])
	var reached := 0
	while reached < j.goals.size() and j.goals[reached].key in done:
		reached += 1
	var going: bool = not saved.is_empty() and reached < j.goals.size()
	var next: Dictionary = j.goals[reached] if going else j.start
	var p := PanelContainer.new()
	p.name = str(j.id)
	p.custom_minimum_size.x = 440
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UI.box(UI.SOLID, 14, Vector2(14, 14)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var pic := WorldCard.Picture.new()
	pic.size_flags_vertical = SIZE_EXPAND_FILL
	pic.custom_minimum_size.y = 120
	var art := "res://ui/cards/journey_%s.jpg" % j.id
	if ResourceLoader.exists(art):
		pic.show_file(art)
	else:
		for w in worlds:
			if w.id == next.world:
				pic.show_world(w)
	v.add_child(pic)
	var name_l := UI.label(j.name, 42, UI.TEXT, 700)
	name_l.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	name_l.grow_vertical = GROW_DIRECTION_BEGIN
	name_l.offset_left = 16
	name_l.offset_bottom = -6
	name_l.offset_top = -6
	pic.add_child(name_l)
	v.add_child(_text(j.blurb, 2, Color("c3cdcf")))
	var names := PackedStringArray()
	for id: String in j.through:
		for w in worlds:
			if w.id == id:
				names.append(w.name)
	v.add_child(Parts.line("route", _text(" › ".join(names) if names.size() < 5 else "%d worlds, %s to %s" % [names.size(), names[0], names[-1]], 2, UI.TEXT)))
	var rides := PackedStringArray()
	for id: String in j.vehicles:
		for e in vehicles:
			if e.id == id:
				rides.append(e.name)
	v.add_child(Parts.line("car", _text(" or ".join(rides), 1, UI.TEXT)))
	var best: Dictionary = (Settings.values["journey_best"] as Dictionary).get(j.id, {})
	var state := "%d of %d %s" % [reached, j.goals.size(), {"bus": "stops served", "view": "views seen"}.get(j.kind, "goals reached")] if going else "%d %s" % [j.goals.size(), {"bus": "stops", "view": "viewpoints"}.get(j.kind, "goals")]
	if not going and not best.is_empty():
		state += "   Driven %d time%s" % [best.runs, "" if int(best.runs) == 1 else "s"]
	v.add_child(Parts.line("pin", _text(state, 1, UI.ACCENT)))
	var rail := HBoxContainer.new() # one piece for each goal
	rail.add_theme_constant_override("separation", 4)
	for i: int in j.goals.size():
		var bit := ColorRect.new()
		bit.color = UI.ACCENT if going and i < reached else Color(1, 1, 1, 0.18)
		bit.custom_minimum_size.y = 6
		bit.size_flags_horizontal = SIZE_EXPAND_FILL
		rail.add_child(bit)
	v.add_child(rail)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	row.add_child(_btn("Go", "Continue" if going else "Set off", "Primary", j.id, false))
	if going:
		row.add_child(_btn("Afresh", "Start over", "", j.id, true))
	return p

func _btn(n: String, text: String, variation: String, id: String, afresh: bool) -> Button:
	var b := UI.button(text, func() -> void:
		click.emit()
		picked.emit(id, afresh), variation, 28, Vector2(0, 88))
	b.name = n
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	return b

func _text(text: String, lines: int, c: Color) -> Label:
	var l := UI.label(text, 24, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = lines
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size = Vector2(300, 30.0 * lines)
	return l
