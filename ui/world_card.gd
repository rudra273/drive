extends RefCounted
## The picture of a world.

const UI := preload("res://ui/apex_ui.gd")

## Hue of the drawn landscape; any other world gets one from its id.
const HUES := {"coast": 0.56, "desert": 0.05, "city": 0.70, "snow": 0.60, "island": 0.47, "country": 0.27}

## The world's photo, cropped to fill. Without one: a drawn landscape in colours of its own.
class Picture extends Control:
	var _tex: Texture2D
	var _seed := 0
	var _hue := 0.0
	var radius := 10.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		clip_contents = true
		resized.connect(queue_redraw)

	func show_world(w: Dictionary) -> void:
		_seed = str(w.id).hash()
		_hue = HUES.get(w.id, fposmod(_seed * 0.618034, 1.0))
		_tex = load(w.preview) as Texture2D if not str(w.preview).is_empty() else null
		queue_redraw()

	func show_file(path: String) -> void:
		_tex = load(path)
		queue_redraw()

	func _draw() -> void:
		if _tex:
			var t := _tex.get_size()
			var k := maxf(size.x / t.x, size.y / t.y)
			var part := size / k
			UI.rounded(self, Rect2(Vector2.ZERO, size), radius, _tex, Rect2((t - part) * Vector2(0.5, 0.2), part)) # keep the horizon
			return
		var sky := Color.from_hsv(_hue, 0.34, 0.52)
		var land := Color.from_hsv(fposmod(_hue + 0.05, 1.0), 0.42, 0.16)
		var w := size.x
		var h := size.y
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), size, Vector2(0, h)]), PackedColorArray([sky.darkened(0.45), sky.darkened(0.45), sky.lightened(0.25), sky.lightened(0.25)]))
		for layer in 3:
			var pts := PackedVector2Array()
			var base := h * (0.50 + 0.13 * layer)
			for i in 25:
				var x := i / 24.0
				var a := x * (5.0 + layer * 2.3) + float((_seed >> (layer * 5)) % 100)
				pts.append(Vector2(x * w, base - h * (0.17 - 0.045 * layer) * (sin(a) + 0.45 * sin(a * 2.7))))
			pts.append(size)
			pts.append(Vector2(0, h))
			draw_colored_polygon(pts, sky.lerp(land, 0.45 + 0.25 * layer))
		var far := Vector2(w * 0.56, h * 0.76)
		draw_colored_polygon(PackedVector2Array([far + Vector2(-1.5, 0), far + Vector2(1.5, 0), Vector2(w * 0.60, h), Vector2(w * 0.32, h)]), UI.INK)
		draw_colored_polygon(PackedVector2Array([far, far + Vector2(0.6, 0), Vector2(w * 0.467, h), Vector2(w * 0.453, h)]), UI.ACCENT)
