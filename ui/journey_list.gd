extends ScrollContainer
## The journeys that can be driven in this build, side by side: what they are, how far the player is, and buttons to set off.

const UI := preload("res://ui/apex_ui.gd")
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
	p.add_theme_stylebox_override("panel", UI.box(UI.SOLID, 4, Vector2(20, 16)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var pic := WorldCard.Picture.new()
	pic.size_flags_vertical = SIZE_EXPAND_FILL
	pic.custom_minimum_size.y = 80
	for w in worlds:
		if w.id == next.world:
			pic.show_world(w)
	v.add_child(pic)
	v.add_child(UI.label(j.name, 36, UI.TEXT, 700))
	v.add_child(_text(j.blurb, 3, UI.MUTED))
	var names := PackedStringArray()
	for id: String in j.through:
		for w in worlds:
			if w.id == id:
				names.append(w.name)
	v.add_child(_text(" › ".join(names) if names.size() < 5 else "%d worlds, %s to %s" % [names.size(), names[0], names[-1]], 2, UI.TEXT))
	var rides := PackedStringArray()
	for id: String in j.vehicles:
		for e in vehicles:
			if e.id == id:
				rides.append(e.name)
	v.add_child(_text(" or ".join(rides), 1, UI.MUTED))
	var best: Dictionary = (Settings.values["journey_best"] as Dictionary).get(j.id, {})
	var state := "%d of %d %s" % [reached, j.goals.size(), {"bus": "stops served", "view": "views seen"}.get(j.kind, "goals reached")] if going else "%d %s" % [j.goals.size(), {"bus": "stops", "view": "viewpoints"}.get(j.kind, "goals")]
	if not going and not best.is_empty():
		state += "   Driven %d time%s" % [best.runs, "" if int(best.runs) == 1 else "s"]
	v.add_child(_text(state, 1, UI.ACCENT))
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
	var l := UI.label(text, 23, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = lines
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size = Vector2(300, 31.0 * lines)
	return l
