extends Control
## All worlds as places joined by their roads. Nothing here knows a world by name: the tiles come from the world list, the roads from
## game/atlas.gd. Worlds that are joined stand next to each other, in rows that run to and fro like a road.
## Tap a tile to read about the world; the button in the panel starts there.

signal start_requested(id: String)
signal click

const UI := preload("res://ui/apex_ui.gd")
const Atlas := preload("res://game/atlas.gd")
const WorldCard := preload("res://ui/world_card.gd")
const PANEL := 400.0
const GAP := 24.0
const NAME_H := 46.0
const ROAD := Color("8d999d")

var _worlds: Array[Dictionary] = []
var _order: Array[String] = []
var _tiles := {} ## id -> Button
var _roads: Array[Dictionary] = []
var _here := ""
var _picked := ""
var _goal := ""
var _busy := false
var _pic: WorldCard.Picture
var _name: Label
var _blurb: Label
var _links: Label
var _way: Label
var _vehicle: Label
var _start: Button
var _panel: PanelContainer

func build(worlds: Array[Dictionary]) -> void:
	_worlds = worlds
	mouse_filter = MOUSE_FILTER_IGNORE
	for w in worlds:
		var b := _tile(w)
		_tiles[w.id] = b
		add_child(b)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UI.box(UI.SOLID, 14, Vector2(20, 18)))
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	_pic = WorldCard.Picture.new()
	_pic.size_flags_vertical = SIZE_EXPAND_FILL
	_pic.custom_minimum_size.y = 90
	v.add_child(_pic)
	_name = UI.label("", 38, UI.TEXT, 700)
	_blurb = _text(2)
	_links = _text(2)
	_way = _text(1)
	_vehicle = _text(1)
	_way.add_theme_color_override("font_color", UI.TEXT)
	for l: Label in [_name, _blurb, _links, _way, _vehicle]:
		v.add_child(l)
	_start = UI.button("Start here", func() -> void:
		click.emit()
		start_requested.emit(_picked), "Primary", 32, Vector2(0, 92))
	v.add_child(_start)
	resized.connect(_place)

func _text(lines: int) -> Label:
	var l := UI.label("", 23, UI.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = lines
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size = Vector2(PANEL - 40.0, 31.0 * lines)
	return l

func _tile(w: Dictionary) -> Button:
	var b := Button.new()
	b.clip_contents = true
	for st: String in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, UI.box(UI.RAISED.lightened(0.16)))
	var pic := WorldCard.Picture.new()
	pic.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pic.offset_left = 6
	pic.offset_top = 6
	pic.offset_right = -6
	pic.offset_bottom = -NAME_H
	pic.show_world(w)
	b.add_child(pic)
	var n := UI.label(w.name, 25, UI.TEXT, 700)
	n.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	n.offset_top = -NAME_H
	n.offset_left = 8
	n.offset_right = -8
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_child(n)
	for t: Array in [["Here", "You are here", UI.ACCENT, UI.INK], ["Goal", "Next goal", UI.INK, UI.ACCENT]]:
		var tag := UI.label(t[1], 21, t[3], 700)
		tag.name = t[0]
		tag.add_theme_stylebox_override("normal", UI.box(t[2], 7, Vector2(10, 2)))
		tag.position = Vector2(12, 12)
		b.add_child(tag)
	var edge := Panel.new()
	edge.name = "Edge"
	edge.mouse_filter = MOUSE_FILTER_IGNORE
	edge.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	b.add_child(edge)
	b.pressed.connect(func() -> void:
		click.emit()
		pick(w.id))
	return b

## Every time the page opens. busy: from the pause menu, where the present drive can go on. goal: world of a journey's next goal, or "".
func show_at(here: String, vehicle: String, busy: bool, goal: String) -> void:
	_here = here
	_goal = goal if goal != here else ""
	_busy = busy
	_vehicle.text = "You drive the " + vehicle
	var ids: Array = _tiles.keys()
	_roads = Atlas.roads(ids)
	_order = order(ids, _roads)
	_place()
	pick(here if _tiles.has(here) else str(ids[0]))

func pick(id: String) -> void:
	_picked = id
	var w: Dictionary = _worlds.filter(func(e: Dictionary) -> bool: return e.id == id)[0]
	_pic.show_world(w)
	_name.text = w.name
	_blurb.text = w.blurb
	var to := PackedStringArray()
	var shut := 0
	for r in _roads:
		if r.a == id or r.b == id:
			if r.open:
				to.append(_name_of(r.b if r.a == id else r.a))
			else:
				shut += 1
	_links.text = "Roads to " + " and ".join(to) if not to.is_empty() else "No road leads out of here yet." if shut > 0 else "A place of its own, without roads to the others."
	if shut > 0 and not to.is_empty():
		_links.text += ". One more is still closed." if shut == 1 else ". %d more are still closed." % shut
	var way := Atlas.way(_here, id, _tiles.keys())
	_way.text = "You are here" if id == _here else "Not to be reached by road" if way.is_empty() else "Next door by road" if way.size() == 2 else "%d tunnels away by road" % (way.size() - 1)
	_start.text = "Keep driving" if _busy and id == _here else "Start here"
	for k: String in _tiles:
		var b: Button = _tiles[k]
		(b.get_node("Here") as Control).visible = k == _here
		(b.get_node("Goal") as Control).visible = k == _goal
		var s := UI.box(Color.TRANSPARENT)
		s.draw_center = false
		s.set_border_width_all(4 if k == id else 2)
		s.border_color = UI.ACCENT if k == id else UI.TEXT if k == _here else UI.LINE
		(b.get_node("Edge") as Panel).add_theme_stylebox_override("panel", s)
	queue_redraw()

func focus_start() -> void:
	_start.grab_focus.call_deferred()

func _name_of(id: String) -> String:
	for w in _worlds:
		if w.id == id:
			return w.name
	return id

## Joined worlds one after the other: the longest road first, with whatever branches off it behind the place where it does.
static func order(ids: Array, roads: Array[Dictionary]) -> Array[String]:
	var next := {}
	for id: String in ids:
		next[id] = []
	for r in roads:
		if r.open:
			next[r.a].append(r.b)
			next[r.b].append(r.a)
	var groups: Array[Array] = []
	var seen := {}
	for id: String in ids:
		if seen.has(id):
			continue
		var far := _spread(id, next)
		var line := _spread(far[-1], next)
		var before: Dictionary = _spread_from(line[0], next)
		var spine: Array[String] = []
		var at: String = line[-1]
		while not at.is_empty():
			spine.append(at)
			at = before[at]
		if ids.find(spine[0]) > ids.find(spine[-1]):
			spine.reverse()
		var group: Array[String] = []
		for k in spine:
			_add(k, spine, next, group)
		for k in group:
			seen[k] = true
		groups.append(group)
	# The biggest group first; the others keep the order of the list.
	var out: Array[String] = []
	while not groups.is_empty():
		var big := 0
		for i in groups.size():
			if groups[i].size() > groups[big].size():
				big = i
		out.append_array(groups.pop_at(big))
	return out

static func _add(id: String, spine: Array[String], next: Dictionary, into: Array[String]) -> void:
	if id in into:
		return
	into.append(id)
	for k: String in next[id]:
		if not k in spine:
			_add(k, spine, next, into)

## Everything that can be reached, nearest first.
static func _spread(from: String, next: Dictionary) -> Array:
	return _spread_from(from, next).keys()

static func _spread_from(from: String, next: Dictionary) -> Dictionary:
	var before := {from: ""}
	var todo: Array[String] = [from]
	while not todo.is_empty():
		var at: String = todo.pop_front()
		for k: String in next[at]:
			if not before.has(k):
				before[k] = at
				todo.append(k)
	return before

func _place() -> void:
	if _order.is_empty() or size.x < 1.0:
		return
	_panel.position = Vector2(size.x - PANEL, 0)
	_panel.size = Vector2(PANEL, size.y)
	var n := _order.size()
	var rows := 1 if n <= 3 else 2 if n <= 10 else 3
	var cols := ceili(n / float(rows))
	var room := Vector2(size.x - PANEL - GAP, size.y)
	var cell := Vector2(room.x / cols, room.y / rows)
	var tile := Vector2(minf(cell.x - 52.0, 300.0), minf(cell.y - 58.0, 260.0)).floor()
	for i in n:
		var row := i / cols
		var col := i % cols if row % 2 == 0 else cols - 1 - i % cols
		# Up and down a little, so that it reads as a map and not as a table.
		var sway := 13.0 * (1.0 if (col + row) % 2 == 0 else -1.0)
		var c := Vector2((col + 0.5) * cell.x, (row + 0.5) * cell.y + sway)
		var b: Button = _tiles[_order[i]]
		b.position = (c - tile * 0.5).floor()
		b.size = tile
	queue_redraw()

## Canvas rectangles for tests: every tile, the panel and its button.
func rects() -> Dictionary:
	var o := {}
	for k: String in _tiles:
		o[k] = (_tiles[k] as Control).get_global_rect()
	o["panel"] = _panel.get_global_rect()
	return o

func _draw() -> void:
	var room := Vector2(size.x - PANEL - GAP, size.y)
	draw_style_box(UI.box(UI.SOLID, 14), Rect2(Vector2.ZERO, room))
	var step := 90.0
	for i in range(1, int(room.x / step) + 1):
		draw_line(Vector2(i * step, 0), Vector2(i * step, room.y), Color(1, 1, 1, 0.04), 1.0)
	for i in range(1, int(room.y / step) + 1):
		draw_line(Vector2(0, i * step), Vector2(room.x, i * step), Color(1, 1, 1, 0.04), 1.0)
	if _order.is_empty():
		return
	var way := Atlas.way(_here, _picked, _tiles.keys())
	var stubs := {}
	for r in _roads:
		var from := (_tiles[r.a] as Control).get_rect()
		if r.open:
			var i := way.find(r.a)
			var j := way.find(r.b)
			_road(from.get_center(), (_tiles[r.b] as Control).get_rect().get_center(), i >= 0 and j >= 0 and absi(i - j) == 1)
			continue
		# A road to nowhere yet: a short dashed end with a cross, on the side where there is room.
		var k: int = stubs.get(r.a, 0)
		stubs[r.a] = k + 1
		var down := from.get_center().y < room.y * 0.5
		var x := from.get_center().x + from.size.x * (0.30 if k % 2 == 0 else -0.30)
		var a := Vector2(x, from.end.y if down else from.position.y)
		var b := a + Vector2(0, 26.0 if down else -26.0)
		draw_dashed_line(a, b, UI.MUTED, 6.0, 7.0)
		draw_line(b + Vector2(-8, -8), b + Vector2(8, 8), UI.BAD, 5.0, true)
		draw_line(b + Vector2(8, -8), b + Vector2(-8, 8), UI.BAD, 5.0, true)

func _road(a: Vector2, b: Vector2, lit: bool) -> void:
	var pts := PackedVector2Array()
	var bend := (b - a).orthogonal().normalized() * 16.0
	for i in 25:
		var t := i / 24.0
		pts.append(a.lerp(b, t) + bend * sin(t * TAU))
	draw_polyline(pts, UI.INK, 22.0, true)
	draw_polyline(pts, UI.ACCENT if lit else ROAD, 14.0, true)
	for i in range(0, 24, 2):
		draw_line(pts[i], pts[i + 1], UI.INK if lit else UI.TEXT, 2.0, true)
